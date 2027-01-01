-- What gear disenchants into, and which auctions are the cheapest way to get a material.
-- Prices come from ForeverForge Auction while you play: this file reads its price book in
-- memory every time it is asked, so nothing is copied or saved here.
local _, ns = ...

local D = {}
ns.Disenchant = D

local WEAPON, ARMOR = 2, 4
local AH_CUT = 0.05
local DAY = 86400
D.NEXUS = 20725

-- Disenchant tables of the 1.12 game data (CMaNGOS Classic-DB disenchant_loot_template,
-- the same bands as warcraft.wiki.gg/wiki/Disenchanting_tables), by highest item level.
-- Uncommon: dust, essence, shard, each { item, min, max }, and the armor chances. Weapons
-- swap the dust and essence chances.
local UNCOMMON = {
  { 15, { 10940, 1, 2 }, { 10938, 1, 2 }, nil, 80, 20, 0 },
  { 20, { 10940, 2, 3 }, { 10939, 1, 2 }, { 10978, 1, 1 }, 75, 20, 5 },
  { 25, { 10940, 4, 6 }, { 10998, 1, 2 }, { 10978, 1, 1 }, 75, 15, 10 },
  { 30, { 11083, 1, 2 }, { 11082, 1, 2 }, { 11084, 1, 1 }, 75, 20, 5 },
  { 35, { 11083, 2, 5 }, { 11134, 1, 2 }, { 11138, 1, 1 }, 75, 20, 5 },
  { 40, { 11137, 1, 2 }, { 11135, 1, 2 }, { 11139, 1, 1 }, 75, 20, 5 },
  { 45, { 11137, 2, 5 }, { 11174, 1, 2 }, { 11177, 1, 1 }, 75, 20, 5 },
  { 50, { 11176, 1, 2 }, { 11175, 1, 2 }, { 11178, 1, 1 }, 75, 20, 5 },
  { 55, { 11176, 2, 5 }, { 16202, 1, 2 }, { 14343, 1, 1 }, 75, 20, 5 },
  { 60, { 16204, 1, 2 }, { 16203, 1, 2 }, { 14344, 1, 1 }, 75, 20, 5 },
  { 999, { 16204, 2, 5 }, { 16203, 2, 3 }, { 14344, 1, 1 }, 75, 20, 5 },
}
-- Uncommon weapons of item level 21 to 30 give Greater Magic Essence, not an astral one.
local WEAPON_ESSENCE = { [25] = { 10939, 1, 2 }, [30] = { 10939, 1, 2 } }
local RARE = {
  { 25, 10978 }, { 30, 11084 }, { 35, 11138 }, { 40, 11139 }, { 45, 11177 }, { 50, 11178 },
  { 55, 14343 }, { 999, 14344, D.NEXUS },
}
local RARE_CRYSTAL = 0.5 -- percent
local EPIC = {
  { 45, 11177, 2, 4 }, { 50, 11178, 2, 4 }, { 55, 14343, 2, 4 },
  { 60, D.NEXUS, 1, 1 }, { 999, D.NEXUS, 1, 2 },
}

D.MATERIALS = {
  { text = "Crystals", ids = { D.NEXUS } },
  { text = "Shards", ids = { 14344, 14343, 11178, 11177, 11139, 11138, 11084, 10978 } },
  { text = "Essences", ids = { 16203, 16202, 11175, 11174, 11135, 11134, 11082, 10998, 10939, 10938 } },
  { text = "Dust", ids = { 16204, 11176, 11137, 11083, 10940 } },
}

local function band(rows, ilvl)
  for _, row in ipairs(rows) do if ilvl <= row[1] then return row end end
end

local cache = {}
--- What an item of this quality, class and item level gives:
--- { { id=, chance= (0 to 1), min=, max=, avg= (per disenchant, chance included) }, ... } or nil.
function D.Results(quality, classId, ilvl)
  if (classId ~= WEAPON and classId ~= ARMOR) or not ilvl then return nil end
  if quality ~= 2 and quality ~= 3 and quality ~= 4 then return nil end
  local key = quality * 10000 + classId * 1000 + math.min(ilvl, 999)
  if cache[key] then return cache[key] end
  local out = {}
  local function add(chance, id, lo, hi)
    if id and chance > 0 then
      out[#out + 1] = { id = id, chance = chance / 100, min = lo, max = hi, avg = chance / 100 * (lo + hi) / 2 }
    end
  end
  if quality == 2 then
    local r = band(UNCOMMON, ilvl)
    local dust, essence, ess = r[5], r[6], r[3]
    if classId == WEAPON then dust, essence, ess = essence, dust, WEAPON_ESSENCE[r[1]] or ess end
    add(dust, unpack(r[2]))
    add(essence, unpack(ess))
    if r[4] then add(r[7], unpack(r[4])) end
  elseif quality == 3 then
    local r = band(RARE, ilvl)
    add(r[3] and 100 - RARE_CRYSTAL or 100, r[2], 1, 1)
    if r[3] then add(RARE_CRYSTAL, r[3], 1, 1) end
  else
    local r = band(EPIC, ilvl)
    add(100, r[2], r[3], r[4])
  end
  table.sort(out, function(a, b) return a.chance > b.chance end)
  cache[key] = out
  return out
end

-------------------------------------------------------------------------------
-- ForeverForge Auction
-------------------------------------------------------------------------------
local function FF()
  local A = rawget(_G, "ForeverForgeAuction")
  return type(A) == "table" and type(A.Market) == "table" and type(A.Market.Book) == "function" and A or nil
end

--- Its price book: { items = { ["id" or "id:suffix"] = { low=, qty=, t= } }, latestFull= }.
--- nil and "missing" (not installed or not enabled), or nil and "changed" (a version we can't read).
function D.Book()
  if not FF() then return nil, "missing" end
  local ok, book = pcall(FF().Market.Book)
  if not ok or type(book) ~= "table" or type(book.items) ~= "table" then return nil, "changed" end
  return book
end

--- When the last full scan of the auction house was, or nil.
function D.LastScan(book)
  local t = tonumber(book.latestFull)
  if t then return t end
  local A = FF()
  local ok, db = pcall(function() return A.DB() end)
  return ok and type(db) == "table" and tonumber(db.lastFullScan) or nil
end

--- Is ForeverForge's auction window open? It searches for any item link you shift-click.
function D.AuctionOpen()
  local A = FF()
  if not A then return false end
  local ok, open = pcall(function() return A.IsOpen() and A.Window.frame:IsShown() end)
  return ok and open and true or false
end

--- Call fn() whenever ForeverForge has new prices. Safe to call again, and before it is loaded
--- (returns false).
local listeners, listening = {}, false
local function pricesChanged()
  for fn in pairs(listeners) do fn() end
end
function D.OnPrices(fn)
  listeners[fn] = true
  if listening then return true end
  local A = FF()
  if not A or type(A.On) ~= "function" then return false end
  for _, name in ipairs({ "MARKET_UPDATED", "MARKET_SHARED", "BROWSE_UPDATED", "BROWSE_SEEN", "PURCHASE_DONE" }) do
    pcall(A.On, A, name, pricesChanged)
  end
  listening = true
  return true
end

local function blocked(id)
  local F = rawget(_G, "ForeverForge")
  if type(F) ~= "table" or type(F.NoDisenchant) ~= "function" then return false end
  local ok, no = pcall(F.NoDisenchant, id)
  return ok and no and true or false
end

-------------------------------------------------------------------------------
-- deals
-------------------------------------------------------------------------------
local MAX_ASKS = 50 -- unknown items requested from the client per search

--- Gear data: ours, else the client's (which loads an unknown item, so it is there next time).
local function gear(id, asks)
  local item = ns.GetItem(id)
  if item then return item end
  local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  local info = C_Item and C_Item.GetItemInfo or GetItemInfo
  if not (instant and info) or asks.n >= MAX_ASKS then return nil end
  local class = select(6, instant(id))
  if class ~= WEAPON and class ~= ARMOR then return nil end
  local name, _, q, il, rl, _, _, _, loc, _, _, c, sc = info(id)
  if not name then asks.n = asks.n + 1; return nil end
  return { n = name, q = q, il = il, rl = rl, c = c, sc = sc, sl = loc and loc:gsub("^INVTYPE_", "") or nil }
end

--- Lowest price of a material in the book, or nil.
function D.MaterialPrice(book, id)
  local e = book.items[tostring(id)]
  local low = type(e) == "table" and tonumber(e.low)
  return low and low > 0 and low or nil
end

local idOf = {} -- price key -> item id
local function keyId(key)
  local id = idOf[key]
  if id == nil then
    id = tonumber(string.match(tostring(key), "^%d+")) or false
    idOf[key] = id
  end
  return id
end

--- opts: { material= item id or nil (anything), minChance= 0..1, quality= 2|3|4|nil, kind= 2|4|nil (weapon, armor),
---         days= number (prices seen in that many days), "any", or nil (still listed at the last full scan),
---         profitable= bool, sort=, asc= , now=,
---         from= nil (auctions and everything that can be crafted), "ah", "craft", "unlisted" (craftable, but
---         nobody sells it) or "known" (only recipes this character knows) }
--- Returns a list of { id, item, price, qty, t, recipe, craft (reagents of the cheapest recipe), cost (the
--- cheaper of price and craft), results, hit (the wanted material's line), each (cost per wanted material),
--- value (average sale of what it gives, after the cut), profit }.
--- price and t are nil for items that are only craftable, craft is nil while a reagent has no price.
--- Random-suffix versions of an item disenchant the same, so only the cheapest one is listed.
function D.Deals(book, opts)
  local now = opts.now or time()
  local since = 0
  if opts.days == nil then since = D.LastScan(book) or (now - 2 * DAY)
  elseif opts.days ~= "any" then since = now - opts.days * DAY end

  local best = {}
  for key, e in pairs(book.items) do
    if type(e) == "table" then
      local low, t = tonumber(e.low), tonumber(e.t) or 0
      if low and low > 0 and t >= since then
        local id = keyId(key)
        if id then
          local b = best[id]
          local qty = math.max(1, tonumber(e.qty) or 1)
          if not b then best[id] = { price = low, qty = qty, t = t }
          else
            b.qty = b.qty + qty
            if low < b.price then b.price, b.t = low, t end
          end
        end
      end
    end
  end

  local from = opts.from
  local R = from ~= "ah" and ns.RecipeDB
  local recipes = R and R.Crafts() or {}
  for id in pairs(recipes) do best[id] = best[id] or { qty = 0 } end

  local prices = {}
  for _, group in ipairs(D.MATERIALS) do
    for _, id in ipairs(group.ids) do prices[id] = D.MaterialPrice(book, id) end
  end

  local out, asks = {}, { n = 0 }
  for id, b in pairs(best) do
    local recipe, craft
    if recipes[id] then recipe, craft = R.CraftCost(id, book, from == "known") end
    local cost = math.min(b.price or math.huge, craft or math.huge)
    local wantedFrom = cost < math.huge
    if from == "craft" or from == "known" then wantedFrom = craft ~= nil
    elseif from == "unlisted" then wantedFrom = craft ~= nil and not b.price end
    local item = wantedFrom and gear(id, asks)
    local results = item and (not opts.quality or item.q == opts.quality) and (not opts.kind or item.c == opts.kind)
      and D.Results(item.q, item.c, item.il)
    if results then
      local hit
      for _, r in ipairs(results) do if r.id == opts.material then hit = r end end
      local wanted = not opts.material or (hit and hit.chance >= (opts.minChance or 0))
      if wanted and not blocked(id) then
        local value = 0
        for _, r in ipairs(results) do
          if not prices[r.id] then value = nil break end
          value = value + r.avg * prices[r.id]
        end
        value = value and math.floor(value * (1 - AH_CUT))
        local profit = value and value - cost
        if not opts.profitable or (profit and profit > 0) then
          out[#out + 1] = { id = id, item = item, price = b.price, qty = b.qty, t = b.t,
            recipe = recipe, craft = craft, cost = cost, results = results, hit = hit,
            each = hit and math.floor(cost / hit.avg + 0.5) or nil, value = value, profit = profit }
        end
      end
    end
  end
  D.Sort(out, opts.sort or (opts.material and "each" or "profit"), opts.asc)
  return out, prices
end

-- Columns where the smallest number is the best one.
D.LOW_FIRST = { each = true, price = true, craft = true, name = true }

function D.Sort(list, key, asc)
  if asc == nil then asc = D.LOW_FIRST[key] or false end
  local function val(e)
    if key == "name" then return e.item.n or "" end
    if key == "ilvl" then return e.item.il or 0 end
    return e[key]
  end
  table.sort(list, function(a, b)
    local va, vb = val(a), val(b)
    if va ~= vb then
      if va == nil then return false elseif vb == nil then return true end -- unknown always last
      if asc then return va < vb else return va > vb end
    end
    if a.cost ~= b.cost then return a.cost < b.cost end
    return a.id < b.id
  end)
end
