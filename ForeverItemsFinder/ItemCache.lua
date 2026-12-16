-- ItemCache: items the Blizzard Web API does not serve on WoW: Forever (most new boss loot,
-- and some vanilla items) are listed in ns.ExtraItems by tools/build_sources.py because a
-- loot table, vendor or quest gives them. The game client knows them, so they are read here
-- with C_Item / C_TooltipInfo, turned into the same records as Data/Items.lua and saved per
-- client build in ForeverItemsFinderDB.itemCache.
-- Items of any other kind (consumables, quest items, ...) that the player comes across
-- (tooltips, loot) and that no data file lists are read the same way into ns.OtherItems,
-- so the search grows with what Forever really has.
local _, ns = ...

local Cache = {}
ns.ItemCache = Cache

local IN_FLIGHT = 25      -- item requests waiting for the server at once (it throttles bursts)
local TICK = 0.2          -- seconds between queue checks
local TIMEOUT = 6         -- seconds before an unanswered request is sent again
local MAX_TRIES = 3       -- unanswered this often: given up for this session
local CACHE_VERSION = 2   -- 2: non-gear items are kept (version 1 skipped them)

-- C_Item.GetItemStats keys -> our stat keys
local STAT_KEYS = {
  ITEM_MOD_STRENGTH_SHORT = "strength", ITEM_MOD_AGILITY_SHORT = "agility",
  ITEM_MOD_STAMINA_SHORT = "stamina", ITEM_MOD_INTELLECT_SHORT = "intellect",
  ITEM_MOD_SPIRIT_SHORT = "spirit", ITEM_MOD_CRIT_RATING_SHORT = "crit_rating",
  ITEM_MOD_HIT_RATING_SHORT = "hit_rating", ITEM_MOD_ATTACK_POWER_SHORT = "attack_power",
  ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "ranged_attack_power", ITEM_MOD_SPELL_POWER_SHORT = "spell_power",
  ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "spell_damage", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "healing",
  ITEM_MOD_MANA_REGENERATION_SHORT = "mp5", ITEM_MOD_HEALTH_REGEN_SHORT = "hp5",
  ITEM_MOD_HEALTH_REGENERATION_SHORT = "hp5", ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "defense",
  ITEM_MOD_DODGE_RATING_SHORT = "dodge", ITEM_MOD_PARRY_RATING_SHORT = "parry",
  ITEM_MOD_BLOCK_RATING_SHORT = "block", ITEM_MOD_BLOCK_VALUE_SHORT = "block_value",
  ITEM_MOD_HASTE_RATING_SHORT = "haste", ITEM_MOD_EXPERTISE_RATING_SHORT = "expertise",
  ITEM_MOD_SPELL_PENETRATION_SHORT = "spell_penetration", ITEM_MOD_EXTRA_ARMOR_SHORT = "bonus_armor",
  ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "dps", RESISTANCE0_NAME = "armor",
  RESISTANCE2_NAME = "fire_resistance", RESISTANCE3_NAME = "nature_resistance",
  RESISTANCE4_NAME = "frost_resistance", RESISTANCE5_NAME = "shadow_resistance",
  RESISTANCE6_NAME = "arcane_resistance",
}

-- "Equip:" texts -> stats (a Lua port of tools/stats.py), matched on lower-case text
local N = "(%d+%.?%d*)"
local EFFECTS = {
  { "increases damage and healing done by magical spells and effects by up to " .. N,
    function(v) return { spell_damage = v, healing = v } end },
  { "increases t?h?e? ?damage done by magical spells and effects by up to " .. N,
    function(v) return { spell_damage = v } end },
  { "increases damage done by (%a+) spells and effects by up to " .. N,
    function(school, v) return { ["spell_damage_" .. school] = v } end },
  { "increases healing done by m?a?g?i?c?a?l? ?spells and effects by up to " .. N,
    function(v) return { healing = v } end },
  { "improves your chance to hit with spells by " .. N .. "%%", function(v) return { spell_hit = v } end },
  { "improves your chance to get a critical strike with spells by " .. N .. "%%",
    function(v) return { spell_crit = v } end },
  { "improves your chance to hit by " .. N .. "%%", function(v) return { hit = v } end },
  { "improves your chance to get a critical strike by " .. N .. "%%", function(v) return { crit = v } end },
  { "%+" .. N .. " ranged attack power", function(v) return { ranged_attack_power = v } end },
  { "%+" .. N .. " attack power in cat, bear,", function(v) return { feral_attack_power = v } end },
  { "^equip: %+" .. N .. " attack power%.?$", function(v) return { attack_power = v } end },
  { "increased defense %+" .. N, function(v) return { defense = v } end },
  { "increases your chance to dodge an attack by " .. N .. "%%", function(v) return { dodge = v } end },
  { "increases your chance to parry an attack by " .. N .. "%%", function(v) return { parry = v } end },
  { "increases your chance to block attacks with a shield by " .. N .. "%%",
    function(v) return { block = v } end },
  { "increases the block value of your shield by " .. N, function(v) return { block_value = v } end },
  { "restores " .. N .. " mana per 5 sec", function(v) return { mp5 = v } end },
  { "restores " .. N .. " health per 5 sec", function(v) return { hp5 = v } end },
  { "decreases the magical resistances of your spell targets by " .. N,
    function(v) return { spell_penetration = v } end },
}

local function add(stats, extra)
  for k, v in pairs(extra) do stats[k] = (stats[k] or 0) + v end
end

function Cache.ParseEffect(text)
  local t = string.lower(text or "")
  for _, e in ipairs(EFFECTS) do
    local a, b = string.match(t, e[1])
    if a then
      if b then return e[2](a, tonumber(b)) end
      return e[2](tonumber(a))
    end
  end
  return {}
end

local function slotOf(equipLoc)
  if not equipLoc or equipLoc == "" then return nil end
  local sl = string.gsub(equipLoc, "^INVTYPE_", "")
  if sl == "2HWEAPON" then sl = "TWOHWEAPON" end
  if sl == "NON_EQUIP_IGNORE" or sl == "NON_EQUIP" or sl == "BAG" or sl == "AMMO" or sl == "QUIVER" then
    return nil
  end
  return sl
end

local function itemInfo(id)
  if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(id) end
  if GetItemInfo then return GetItemInfo(id) end
end

local function tooltipLines(id)
  if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return {} end
  local data = C_TooltipInfo.GetItemByID(id)
  local out = {}
  for _, line in ipairs(data and data.lines or {}) do
    if line.leftText and line.leftText ~= "" then out[#out + 1] = line.leftText end
  end
  return out
end

--- First "Use:" line and the quoted flavor text of an item's tooltip (either may be nil).
function Cache.UseText(id)
  local use, flavor
  for _, text in ipairs(tooltipLines(id)) do
    if not use and string.find(string.lower(text), "^use: ") then use = text end
    if not flavor and string.find(text, '^".+"$') then flavor = text end
  end
  return use, flavor
end

--- Build an Items.lua record from the client (gear), or an OtherItems record (anything
--- else), or false when it is not the item the data expects, or nil while it is loading.
function Cache.Read(id, expectName)
  local name, link, quality, ilvl, reqLevel, _, _, _, equipLoc, _, _, classID, subclassID = itemInfo(id)
  if not name then return nil end
  if type(expectName) == "string" and expectName ~= "" and expectName ~= name then return false end
  local sl = (classID == 2 or classID == 4) and slotOf(equipLoc)
  if not sl then
    local other = { n = name, q = quality or 1, il = ilvl or 0, rl = reqLevel or 0, c = classID or 15,
                    sc = subclassID or 0, src = "client" }
    other.use = Cache.UseText(id)
    return other
  end
  local item = { n = name, q = quality or 1, il = ilvl or 0, rl = reqLevel or 0, c = classID,
                 sc = subclassID or 0, sl = sl, s = {}, src = "client" }
  local raw = (C_Item and C_Item.GetItemStats and link) and C_Item.GetItemStats(link)
    or (GetItemStats and link and GetItemStats(link)) or {}
  for k, v in pairs(raw) do
    local key = STAT_KEYS[k]
    if key then item.s[key] = (item.s[key] or 0) + v end
  end
  local fx, wmin, wmax, speed = {}, nil, nil, nil
  for _, text in ipairs(tooltipLines(id)) do
    local lower = string.lower(text)
    if string.find(lower, "^equip: ") or string.find(lower, "^use: ") or string.find(lower, "^chance on hit: ") then
      fx[#fx + 1] = text
      if string.find(lower, "^equip: ") then add(item.s, Cache.ParseEffect(text)) end
    else
      local a, b = string.match(text, "^(%d+) %- (%d+) Damage")
      if a then wmin, wmax = tonumber(a), tonumber(b) end
      local sp = string.match(text, "Speed (%d+%.%d+)")
      if sp then speed = tonumber(sp) end
      local armor = string.match(text, "^(%d+) Armor$")
      if armor and not item.s.armor then item.s.armor = tonumber(armor) end
      local dps = string.match(text, "%((%d+%.?%d*) damage per second%)")
      if dps and not item.s.dps then item.s.dps = tonumber(dps) end
    end
  end
  if wmin then item.w = { min = wmin, max = wmax, speed = speed or 0 } end
  if #fx > 0 then item.fx = fx end
  return item
end

local function store()
  ForeverItemsFinderDB = ForeverItemsFinderDB or {}
  -- Hotfixes change item stats without a new client build, so a data refresh of the addon
  -- (new ns.DataInfo.generated) also reads the client items again.
  local build = (GetBuildInfo and select(2, GetBuildInfo()) or "?") .. "|" .. tostring(ns.DataInfo and ns.DataInfo.generated or "?")
  local c = ForeverItemsFinderDB.itemCache
  if not c or c.build ~= build then
    c = { build = build, items = {}, skip = {} }
    ForeverItemsFinderDB.itemCache = c
  end
  if c.v ~= CACHE_VERSION then
    c.v, c.skip = CACHE_VERSION, {}   -- version 1 skipped every non-gear item: read them again
  end
  c.other = c.other or {}
  c.seen = c.seen or {}
  return c
end

--- Put cached client items into ns.Items (never over the Web API's own records), and the
--- non-gear ones into ns.OtherItems (over Classic-DB's, since the client knows Forever's names).
function Cache.Apply()
  local c = store()
  local n = 0
  for id, item in pairs(c.items) do
    if ns.Items and not ns.Items[id] then
      ns.Items[id] = item
      n = n + 1
    end
  end
  ns.OtherItems = ns.OtherItems or {}
  for id, item in pairs(c.other) do
    if not (ns.Items and ns.Items[id]) then
      ns.OtherItems[id] = item
      n = n + 1
    end
  end
  return n
end

local function listed(id)
  return (ns.Items and ns.Items[id]) or (ns.OtherItems and ns.OtherItems[id])
end

--- Ids still to read from the client.
function Cache.Pending()
  local c = store()
  local list = {}
  local function want(id)
    return not c.items[id] and not c.other[id] and not c.skip[id] and not listed(id)
  end
  for id in pairs(ns.ExtraItems or {}) do
    if want(id) then list[#list + 1] = id end
  end
  for id in pairs(c.seen) do
    if want(id) and not (ns.ExtraItems and ns.ExtraItems[id]) then list[#list + 1] = id end
  end
  table.sort(list)
  return list
end

-- Event-driven loader: keeps a few requests in flight, finishes an item when the client
-- answers (GET_ITEM_INFO_RECEIVED), and skips ids the server says do not exist.
local run          -- current run state, nil when idle
local now = function() return GetTime and GetTime() or os.time() end

local function finish(id, item)
  local c = store()
  c.seen[id] = nil
  if item and item.sl then
    c.items[id] = item
    if ns.Items and not ns.Items[id] then ns.Items[id] = item end
    run.added = run.added + 1
  elseif item then
    c.other[id] = item
    ns.OtherItems = ns.OtherItems or {}
    if not (ns.Items and ns.Items[id]) then ns.OtherItems[id] = item end
    run.added = run.added + 1
  else
    c.skip[id] = true
    run.skipped = run.skipped + 1
  end
  run.waiting[id] = nil
end

local function try(id)
  local ok, item = pcall(Cache.Read, id, ns.ExtraItems and ns.ExtraItems[id])
  if ok and item ~= nil then finish(id, item) return true end
  if not ok then finish(id, false) return true end
  return false
end

function Cache.OnItemInfo(id, success)
  if not (run and id and run.waiting[id]) then return end
  if success == false then finish(id, false) return end
  if not try(id) then run.waiting[id].at = now() end  -- answered but not readable yet: wait again
end

local function done()
  local r = run
  run = nil
  if ns.UI and ns.UI.Refresh then pcall(ns.UI.Refresh) end
  if r.onDone then r.onDone(r.added, r.given) end
end

local function tick()
  if not run then return end
  local t = now()
  local inFlight = 0
  for id, w in pairs(run.waiting) do
    if t - w.at >= TIMEOUT then
      if not try(id) then
        if w.tries >= MAX_TRIES then
          run.waiting[id] = nil
          run.given = run.given + 1
        else
          w.tries, w.at = w.tries + 1, t
          if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
          inFlight = inFlight + 1
        end
      end
    else
      inFlight = inFlight + 1
    end
  end
  while inFlight < IN_FLIGHT and run.idx <= #run.queue do
    local id = run.queue[run.idx]
    run.idx = run.idx + 1
    if not try(id) then
      run.waiting[id] = { at = t, tries = 1 }
      if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
      inFlight = inFlight + 1
    end
  end
  if run.idx > #run.queue and not next(run.waiting) then return done() end
  if C_Timer and C_Timer.After then C_Timer.After(TICK, tick) end
end

--- Read the pending items from the client; onDone(added, givenUp) when finished.
function Cache.Run(onDone)
  if run then return end
  local queue = Cache.Pending()
  if #queue == 0 then
    if onDone then onDone(0, 0) end
    return
  end
  run = { queue = queue, idx = 1, waiting = {}, added = 0, skipped = 0, given = 0, onDone = onDone }
  tick()
end

function Cache.Running()
  if not run then return nil end
  local w = 0
  for _ in pairs(run.waiting) do w = w + 1 end
  return #run.queue - run.idx + 1 + w
end

function Cache.Report()
  local c = store()
  local ni, no, ns_ = 0, 0, 0
  for _ in pairs(c.items) do ni = ni + 1 end
  for _ in pairs(c.other) do no = no + 1 end
  for _ in pairs(c.skip) do ns_ = ns_ + 1 end
  print(string.format("|cff33ff99ForeverItemsFinder|r: %d gear items and %d other items read from the " ..
    "game client (not in the addon's data files), %d ids skipped (not on Forever), %d still pending.",
    ni, no, ns_, #Cache.Pending()) .. (run and " Still reading..." or ""))
end

--- An item came up in game (tooltip, loot). Unknown ones are read from the client soon after.
local noticeQueued = false
function Cache.Notice(id)
  id = tonumber(id)
  if not id or id <= 0 or listed(id) then return end
  local c = store()
  if c.skip[id] or c.other[id] or c.items[id] or c.seen[id] then return end
  c.seen[id] = true
  if noticeQueued or not (C_Timer and C_Timer.After) then return end
  noticeQueued = true
  C_Timer.After(2, function()
    noticeQueued = false
    if run then
      -- the running batch has its queue already: try again once it is done
      C_Timer.After(10, function() if not run then Cache.Run() end end)
    else
      Cache.Run()
    end
  end)
end

local function instantInfo(id)
  local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not fn then return nil end
  local ok, itemID = pcall(fn, id)
  return ok and itemID or nil
end

-- Hide Classic-DB items the client does not know (removed on Forever). Only switched on when
-- the client answers for an item every version has (Hearthstone), so a client that cannot
-- answer instantly never hides everything.
local function enableKnownCheck()
  if instantInfo(6948) then
    ns.ItemKnown = function(id) return instantInfo(id) ~= nil end
  end
end

local function hookSeen()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(_, data)
      if data and data.id then pcall(Cache.Notice, data.id) end
    end)
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
ev:RegisterEvent("CHAT_MSG_LOOT")
ev:SetScript("OnEvent", function(_, event, id, success)
  if event == "GET_ITEM_INFO_RECEIVED" then return Cache.OnItemInfo(id, success) end
  if event == "CHAT_MSG_LOOT" then
    for itemId in string.gmatch(id or "", "|Hitem:(%d+)") do pcall(Cache.Notice, itemId) end
    return
  end
  enableKnownCheck()
  hookSeen()
  Cache.Apply()
  local function go()
    Cache.Run(function(added)
      if added > 0 then
        print(string.format("|cff33ff99ForeverItemsFinder|r: added %d items from the game client.", added))
      end
    end)
  end
  if C_Timer and C_Timer.After then C_Timer.After(8, go) else go() end
end)
