-- Profession recipes: lookup, categories, how to learn each one, filters, and what the
-- addon learns in game (known recipes, profession skill, trainers, recipe items of Forever).
-- Data comes from Data/Recipes.lua. WoW API calls are guarded, so the logic is testable.
local _, ns = ...

local R = {}
ns.RecipeDB = R

R.PROF_ORDER = { 171, 164, 333, 202, 165, 197, 185, 129, 186, 182, 393, 356 }
local PROF_NAMES = {
  [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [197] = "Tailoring",
  [202] = "Engineering", [333] = "Enchanting", [185] = "Cooking", [129] = "First Aid",
  [186] = "Mining", [356] = "Fishing", [393] = "Skinning", [182] = "Herbalism",
}
R.PROF_ICONS = {
  [171] = "Interface\\Icons\\Trade_Alchemy", [164] = "Interface\\Icons\\Trade_BlackSmithing",
  [333] = "Interface\\Icons\\Trade_Engraving", [202] = "Interface\\Icons\\Trade_Engineering",
  [165] = "Interface\\Icons\\Trade_LeatherWorking", [197] = "Interface\\Icons\\Trade_Tailoring",
  [185] = "Interface\\Icons\\INV_Misc_Food_15", [129] = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
  [186] = "Interface\\Icons\\Trade_Mining", [182] = "Interface\\Icons\\Trade_Herbalism",
  [393] = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01", [356] = "Interface\\Icons\\Trade_Fishing",
}

function R.ProfName(p) return PROF_NAMES[p] or (ns.Professions and ns.Professions[p]) or ("Profession " .. tostring(p)) end

local function norm(s) return (string.gsub(string.lower(s or ""), "[^%w]", "")) end
R.Norm = norm

local function stripPrefix(name)
  local lower = string.lower(name or "")
  for _, p in ipairs({ "recipe", "pattern", "plans", "formula", "schematic", "manual", "design", "technique", "guide" }) do
    local rest = string.match(lower, "^" .. p .. "%s*:%s*(.+)$")
    if rest then return rest end
  end
end
R.StripPrefix = stripPrefix

-------------------------------------------------------------------------------
-- saved data
-------------------------------------------------------------------------------
local function charKey()
  local name = UnitName and UnitName("player") or "?"
  local realm = GetRealmName and GetRealmName() or "?"
  return tostring(name) .. "-" .. tostring(realm)
end

local function store()
  ForeverItemsFinderDB = ForeverItemsFinderDB or {}
  local S = ForeverItemsFinderDB.recipes
  if not S then
    S = {}
    ForeverItemsFinderDB.recipes = S
  end
  S.known = S.known or {}       -- [char] = { [recipeKey] = true }
  S.skill = S.skill or {}       -- [char] = { [profession] = {rank, max} }
  S.trainers = S.trainers or {} -- [recipeKey] = { [npcId] = { cost=, s= } } seen on Forever
  S.effects = S.effects or {}   -- [recipeKey] = description read from the profession window
  S.ui = S.ui or {}
  return S
end
R.Store = store

-------------------------------------------------------------------------------
-- indexes
-------------------------------------------------------------------------------
local byItem, byName, count
local mats, crafts
local function index()
  if byItem then return end
  byItem, byName, count = {}, {}, 0
  for key, r in pairs(ns.Recipes or {}) do
    count = count + 1
    if r.c then byItem[r.c] = byItem[r.c] or key end
    local n = norm(r.n)
    byName[n] = byName[n] or key
  end
end
function R.ResetIndex() byItem, byName, mats, crafts = nil, nil, nil, nil end
function R.Count() index(); return count end

function R.Get(key) return ns.Recipes and ns.Recipes[key] end

--- Recipe key for a crafted item id, a recipe/spell name or a spell id.
function R.Find(itemId, name, spellId)
  index()
  if spellId and ns.Recipes and ns.Recipes[spellId] then return spellId end
  if itemId and byItem[itemId] then return byItem[itemId] end
  if name then return byName[norm(name)] end
end

-------------------------------------------------------------------------------
-- what a recipe does (enchants and other recipes that make no item)
-------------------------------------------------------------------------------
local function clean(text)
  if type(text) ~= "string" then return nil end
  text = string.gsub(text, "^%s+", "")
  text = string.gsub(text, "%s+$", "")
  return text ~= "" and text or nil
end

local pendingSpells = {}
local function spellDescription(id, request)
  local d
  if C_Spell and C_Spell.GetSpellDescription then d = C_Spell.GetSpellDescription(id)
  elseif GetSpellDescription then d = GetSpellDescription(id) end
  d = clean(d)
  if not d and request and not pendingSpells[id] and C_Spell and C_Spell.RequestLoadSpellData then
    pendingSpells[id] = true
    pcall(C_Spell.RequestLoadSpellData, id)
  end
  return d
end

--- The effect text of a recipe: Blizzard API description, else what the profession window
--- showed, else the spell description from the game client (vanilla spell ids only).
--- noRequest skips asking the client to load spell data (used by search).
function R.Effect(key, noRequest)
  local r = R.Get(key)
  if not r then return nil end
  if r.d then return r.d end
  local e = store().effects[key]
  if e then return e end
  if type(key) == "number" and key > 0 then return spellDescription(key, not noRequest) end
end

-------------------------------------------------------------------------------
-- categories
-------------------------------------------------------------------------------
local ARMOR = { [0] = "Jewelry and other armor", [1] = "Cloth armor", [2] = "Leather armor", [3] = "Mail armor",
  [4] = "Plate armor", [6] = "Shields" }
local CONSUMABLE = { [1] = "Potions", [2] = "Elixirs", [3] = "Flasks", [4] = "Scrolls", [5] = "Food and drink",
  [6] = "Item enhancements", [7] = "Bandages" }
local TRADE = { [1] = "Parts", [2] = "Explosives", [3] = "Devices", [5] = "Cloth", [6] = "Leather",
  [7] = "Metal and stone", [10] = "Elemental", [12] = "Enchanting materials" }

local function itemClass(r)
  if r.c and C_Item and C_Item.GetItemInfoInstant then
    local ok, _, _, _, _, _, classID, subID = pcall(C_Item.GetItemInfoInstant, r.c)
    if ok and classID then return classID, subID end
  elseif r.c and GetItemInfoInstant then
    local ok, _, _, _, _, _, classID, subID = pcall(GetItemInfoInstant, r.c)
    if ok and classID then return classID, subID end
  end
  if r.ic then return r.ic[1], r.ic[2] end
end

-- Consumable sub classes are not reliable across client versions, the names are.
local CONSUMABLE_WORDS = { { "potion", "Potions" }, { "elixir", "Elixirs" }, { "flask", "Flasks" },
  { "bandage", "Bandages" }, { "oil", "Item enhancements" }, { "sharpening stone", "Item enhancements" },
  { "weightstone", "Item enhancements" }, { "scroll", "Scrolls" } }

local function consumableCategory(r, sub)
  local lower = string.lower(r.n or "")
  for _, w in ipairs(CONSUMABLE_WORDS) do
    if string.find(lower, w[1], 1, true) then return w[2] end
  end
  if r.p == 185 then return "Food and drink" end
  if r.p == 129 then return "Bandages" end
  return CONSUMABLE[sub] or "Consumables"
end

local catCache = {}
function R.Category(key)
  local c = catCache[key]
  if c then return c end
  local r = R.Get(key)
  if not r then return "Other" end
  if not r.c then
    local slot = string.match(r.n or "", "^Enchant%s+(.-)%s+%-%s")
    c = slot and ("Enchant " .. string.lower(slot)) or "Other"
  else
    local cls, sub = itemClass(r)
    if cls == 4 then c = ARMOR[sub] or "Jewelry and other armor"
    elseif cls == 2 then c = "Weapons"
    elseif cls == 0 then c = consumableCategory(r, sub)
    elseif cls == 7 then c = TRADE[sub] or "Trade goods"
    elseif cls == 1 then c = "Bags"
    elseif cls == 6 then c = "Ammunition"
    elseif cls == 11 then c = "Quivers and ammo pouches"
    elseif cls == 15 then c = "Miscellaneous"
    elseif cls == 12 then c = "Quest items"
    elseif cls then c = "Other"
    else c = "Other" end
  end
  catCache[key] = c
  return c
end

-------------------------------------------------------------------------------
-- player state: profession skill and known recipes
-------------------------------------------------------------------------------
local nameToProf
local function profByName(name)
  if not nameToProf then
    nameToProf = {}
    for id, n in pairs(PROF_NAMES) do nameToProf[string.lower(n)] = id end
  end
  return name and nameToProf[string.lower(name)]
end
R.ProfByName = profByName

--- Read the character's profession skills from the game (if the API is there).
function R.ScanSkills()
  local S = store()
  local mine = S.skill[charKey()] or {}
  local found = false
  if GetProfessions and GetProfessionInfo then
    local list = { GetProfessions() }
    for i = 1, 6 do
      local idx = list[i]
      if idx then
        local ok, name, _, rank, max, _, _, skillLine = pcall(GetProfessionInfo, idx)
        local p = ok and (PROF_NAMES[skillLine] and skillLine or profByName(name))
        if p then mine[p] = { rank, max }; found = true end
      end
    end
  end
  if not found and GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() do
      local name, header, _, rank, _, _, max = GetSkillLineInfo(i)
      local p = not header and profByName(name)
      if p then mine[p] = { rank, max } end
    end
  end
  S.skill[charKey()] = mine
  return mine
end

function R.MySkill(p)
  local mine = store().skill[charKey()]
  local s = mine and mine[p]
  return s and s[1], s and s[2]
end

function R.MyProfessions()
  local out = {}
  for p, s in pairs(store().skill[charKey()] or {}) do out[#out + 1] = { p = p, rank = s[1], max = s[2] } end
  table.sort(out, function(a, b) return a.p < b.p end)
  return out
end

function R.IsKnown(key)
  local k = store().known[charKey()]
  return k and k[key] and true or false
end

local function markKnown(key)
  if not key then return end
  local S = store()
  local k = S.known[charKey()]
  if not k then k = {}; S.known[charKey()] = k end
  k[key] = true
end

local function idFromLink(link)
  if type(link) ~= "string" then return nil end
  return tonumber(string.match(link, "item:(%d+)")), tonumber(string.match(link, "enchant:(%d+)") or string.match(link, "spell:(%d+)"))
end

--- Called when the profession window is open: remember known recipes and the skill.
function R.ScanTradeSkill()
  local n = 0
  if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then
    local ok, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    local S = store()
    for _, rid in ipairs(ok and ids or {}) do
      local info = C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(rid)
      if info then
        local itemId
        if C_TradeSkillUI.GetRecipeItemLink then itemId = idFromLink(C_TradeSkillUI.GetRecipeItemLink(rid)) end
        local key = R.Find(itemId, info.name, rid)
        if key and info.learned then markKnown(key); n = n + 1 end
        local r = key and R.Get(key)
        if r and not r.c and not r.d then
          local d
          if C_TradeSkillUI.GetRecipeDescription then
            local okd, txt = pcall(C_TradeSkillUI.GetRecipeDescription, rid, {})
            d = okd and clean(txt) or nil
          end
          d = d or spellDescription(rid, false)
          if d then S.effects[key] = d end
        end
      end
    end
  end
  if n == 0 and GetNumTradeSkills and GetTradeSkillInfo then
    for i = 1, GetNumTradeSkills() do
      local name, kind = GetTradeSkillInfo(i)
      if name and kind ~= "header" and kind ~= "subheader" then
        local itemId, spellId = idFromLink(GetTradeSkillItemLink and GetTradeSkillItemLink(i))
        local key = R.Find(itemId, name, spellId)
        if key then markKnown(key); n = n + 1 end
      end
    end
  end
  if GetTradeSkillLine then
    local name, rank, max = GetTradeSkillLine()
    local p = profByName(name)
    if p and rank then
      local S = store()
      S.skill[charKey()] = S.skill[charKey()] or {}
      S.skill[charKey()][p] = { rank, max }
    end
  end
  return n
end

--- Called at a trainer: remember which recipes this NPC teaches on Forever, for how much.
function R.ScanTrainer()
  if not (GetNumTrainerServices and GetTrainerServiceInfo) then return 0 end
  local npc = ns.LearnNpcFromUnit and ns.LearnNpcFromUnit()
  if not npc then return 0 end
  local S, n = store(), 0
  for i = 1, GetNumTrainerServices() do
    local name, _, kind = GetTrainerServiceInfo(i)
    if name and kind ~= "header" then
      local itemId, spellId = idFromLink(GetTrainerServiceItemLink and GetTrainerServiceItemLink(i))
      local key = R.Find(itemId, name, spellId)
      if key then
        local _, rank = nil, nil
        if GetTrainerServiceSkillReq then _, rank = GetTrainerServiceSkillReq(i) end
        local cost = GetTrainerServiceCost and GetTrainerServiceCost(i)
        S.trainers[key] = S.trainers[key] or {}
        S.trainers[key][npc] = { cost = cost, s = rank }
        if kind == "used" then markKnown(key) end
        n = n + 1
      end
    end
  end
  return n
end

--- Required skill: from the database, else from a trainer seen on Forever, else nil.
function R.SkillOf(key)
  local r = R.Get(key)
  if r and r.s then return r.s end
  local best
  for _, t in pairs(store().trainers[key] or {}) do
    if t.s and t.s > 0 and (not best or t.s < best) then best = t.s end
  end
  return best
end

-------------------------------------------------------------------------------
-- how to learn a recipe
-------------------------------------------------------------------------------
function R.Money(c)
  c = tonumber(c) or 0
  local g, s, cu = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local out = {}
  if g > 0 then out[#out + 1] = g .. "g" end
  if s > 0 then out[#out + 1] = s .. "s" end
  if cu > 0 or #out == 0 then out[#out + 1] = cu .. "c" end
  return table.concat(out, " ")
end

local function staticLoc(rec)
  if not rec or not rec.m then return nil end
  if rec.p then return { world = { m = rec.m, p = rec.p } } end
  return { instance = rec.m }
end

local function myFaction()
  local f = UnitFactionGroup and UnitFactionGroup("player")
  return (f == "Alliance" and "A") or (f == "Horde" and "H") or nil
end

-- UnitPosition's first two values are the server X and Y the static data uses
-- (the wiki calls them posY, posX). Nil inside instances.
local function playerWorld()
  if not UnitPosition then return nil end
  local ok, sx, sy, _, inst = pcall(UnitPosition, "player")
  if ok and sx and sy and inst then return inst, sx, sy end
end

-- Distance from the player to a static NPC (huge when on another continent / unknown).
local function npcDistance(npc, pm, px, py)
  if not (npc and npc.p and pm) then return 1e12 end
  if npc.m ~= pm then return 1e11 end
  local best = 1e10
  for i = 1, #npc.p, 2 do
    local d = (npc.p[i] - px) ^ 2 + (npc.p[i + 1] - py) ^ 2
    if d < best then best = d end
  end
  return best
end

local function learnedNpc(id)
  local L = ForeverItemsFinderDB and ForeverItemsFinderDB.learned
  return L and L.npcs and L.npcs[id]
end

local MAX_TRAINERS = 4

--- Trainers who teach the recipe, the closest of your faction first.
function R.Trainers(key)
  local r = R.Get(key)
  local out = {}
  local seen = {}
  -- seen on Forever
  local learned = store().trainers[key]
  if learned then
    for npc, t in pairs(learned) do
      local rec = learnedNpc(npc) or {}
      local static = ns.SourceNpcs and ns.SourceNpcs[npc]
      seen[npc] = true
      out[#out + 1] = { npc = npc, name = rec.n or (static and static.n) or ("NPC " .. npc), title = static and static.t,
        cost = t.cost, s = t.s, learned = true,
        loc = (rec.pts and #rec.pts > 0) and { ui = rec.pts } or staticLoc(static), dist = 0 }
    end
  end
  local group = r and r.t and ns.RecipeTrainers and ns.RecipeTrainers[r.t]
  if group then
    local fac = myFaction()
    local pm, px, py = playerWorld()
    for _, npc in ipairs(group) do
      local st = ns.SourceNpcs and ns.SourceNpcs[npc]
      if st and not seen[npc] and not (fac and st.f and st.f ~= fac) then
        out[#out + 1] = { npc = npc, name = st.n, title = st.t, cost = r.tc, side = st.f,
          loc = staticLoc(st), dist = npcDistance(st, pm, px, py) }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.learned ~= b.learned then return a.learned and true or false end
    if a.dist ~= b.dist then return a.dist < b.dist end
    return a.name < b.name
  end)
  return out
end

-- Learned recipe items (seen at vendors or in loot) whose name teaches this recipe.
local function learnedRecipeItems(r)
  local L = ForeverItemsFinderDB and ForeverItemsFinderDB.learned
  if not (L and L.names) then return {} end
  local out, want = {}, norm(r.n)
  for id, name in pairs(L.names) do
    local rest = stripPrefix(name)
    if rest and norm(rest) == want then out[#out + 1] = id end
  end
  table.sort(out)
  return out
end

local function questSource(qid)
  local q = ns.SourceQuests and ns.SourceQuests[qid] or {}
  local giver = q.g and ns.SourceNpcs and ns.SourceNpcs[q.g[1]]
  local bits = {}
  if q.l and q.l > 0 then bits[#bits + 1] = "lvl " .. q.l end
  if q.f == "A" then bits[#bits + 1] = "Alliance" elseif q.f == "H" then bits[#bits + 1] = "Horde" end
  return { kind = "quest", quest = qid,
    text = "Quest: " .. (q.n or ("quest " .. qid)) .. (#bits > 0 and (" (" .. table.concat(bits, ", ") .. ")") or ""),
    detail = giver and { "Quest giver: " .. giver.n } or nil, loc = staticLoc(giver) }
end

--- Short label of how a recipe is learned, for the list ("Trainer", "Vendor", ...).
function R.LearnTags(key)
  local r = R.Get(key)
  if not r then return {} end
  local tags, have = {}, {}
  local function add(t) if not have[t] then have[t] = true; tags[#tags + 1] = t end end
  if r.st then add("starter") end
  if r.t or store().trainers[key] then add("trainer") end
  local items = r.ri or {}
  if r.new and #items == 0 then items = learnedRecipeItems(r) end
  for _, ri in ipairs(items) do
    add("item")
    for _, s in ipairs(ns.Sources and ns.Sources[ri] or {}) do
      local k = s[1]
      if k == "v" then add("vendor")
      elseif k == "d" or k == "w" or k == "b" or k == "o" or k == "i" then add("drop")
      elseif k == "q" then add("quest") end
    end
    local L = ForeverItemsFinderDB and ForeverItemsFinderDB.learned
    for _, s in ipairs(L and L.items and L.items[ri] or {}) do
      if s.k == "v" then add("vendor") elseif s.k == "q" then add("quest") else add("drop") end
    end
  end
  if r.q then add("quest") end
  if #tags == 0 then add("unknown") end
  return tags
end

R.TAG_TEXT = { starter = "Starter", trainer = "Trainer", vendor = "Vendor", drop = "Drop", quest = "Quest",
  item = "Recipe item", unknown = "Unknown" }
R.TAG_COLOR = { starter = "bbbbbb", trainer = "40ff80", vendor = "40c0ff", drop = "ffd100", quest = "ffff40",
  item = "ffffff", unknown = "999999" }

function R.LearnSummary(key)
  local tags, parts = R.LearnTags(key), {}
  for _, t in ipairs(tags) do
    if t ~= "item" or #tags == 1 then
      parts[#parts + 1] = "|cff" .. R.TAG_COLOR[t] .. R.TAG_TEXT[t] .. "|r"
    end
  end
  return table.concat(parts, ", ")
end

--- Everything about how to learn the recipe, as source entries like ns.GetSources returns
--- (kind, text, detail, loc, chance, item), ready for the sources UI and map pins.
function R.HowToLearn(key)
  local r = R.Get(key)
  local out = {}
  if not r then return out end
  local prof = R.ProfName(r.p)
  if r.st then
    out[#out + 1] = { kind = "starter", text = "Known as soon as you learn " .. prof }
  end
  local trainers = R.Trainers(key)
  for i = 1, math.min(MAX_TRAINERS, #trainers) do
    local t = trainers[i]
    local bits = {}
    if t.cost and t.cost > 0 then bits[#bits + 1] = R.Money(t.cost) end
    if t.s and t.s > 0 then bits[#bits + 1] = "skill " .. t.s end
    out[#out + 1] = { kind = "trainer", npc = t.npc, learned = t.learned,
      text = "Trainer: " .. t.name .. (t.title and (" <" .. t.title .. ">") or "") ..
        (#bits > 0 and ("  " .. table.concat(bits, ", ")) or ""),
      loc = t.loc }
  end
  if #trainers > MAX_TRAINERS then
    out[#out].detail = { string.format("%d more trainers teach it (closest shown first)", #trainers - MAX_TRAINERS) }
  end
  local items = r.ri or {}
  if #items == 0 then items = learnedRecipeItems(r) end
  for _, ri in ipairs(items) do
    local price = ns.RecipeItemPrices and ns.RecipeItemPrices[ri]
    out[#out + 1] = { kind = "recipe", item = ri,
      text = "Recipe item: " .. ns.SourceItemName(ri) .. (price and ("  " .. R.Money(price) .. " at a vendor") or "") }
    for _, s in ipairs(ns.GetSources and ns.GetSources(ri, 1) or {}) do
      s.recipeItem = ri
      out[#out + 1] = s
    end
  end
  for _, qid in ipairs(r.q or {}) do out[#out + 1] = questSource(qid) end
  if #out == 0 then
    if r.new then
      out[1] = { kind = "unknown", text = "Added by WoW: Forever, so no open database says where it is taught yet.",
        detail = { "Open a profession trainer or find the recipe item and Gearscout remembers it for next time." } }
    else
      out[1] = { kind = "unknown", text = "Not taught or sold anywhere in the vanilla data." }
    end
  end
  return out
end

-------------------------------------------------------------------------------
-- reagents
-------------------------------------------------------------------------------
--- { {id=, count=, have=, name=}, ... }
function R.Reagents(key)
  local r = R.Get(key)
  local out = {}
  if not (r and r.r) then return out end
  for i = 1, #r.r, 2 do
    local id, n = r.r[i], r.r[i + 1]
    local have = 0
    if C_Item and C_Item.GetItemCount then
      have = C_Item.GetItemCount(id, true) or 0
    elseif GetItemCount then
      have = GetItemCount(id, true) or 0
    end
    out[#out + 1] = { id = id, count = n, have = have, name = ns.SourceItemName and ns.SourceItemName(id) or ("item " .. id) }
  end
  return out
end

--- Cheapest way to buy one piece of a reagent: the auction house (ForeverForge's price book,
--- ns.Disenchant.Book) or a vendor with unlimited stock. Returns copper (or nil), true for a vendor.
function R.UnitPrice(id, book)
  local ah = ns.Disenchant.MaterialPrice(book, id)
  local L = ForeverItemsFinderDB and ForeverItemsFinderDB.learned
  local vendor = (L and L.prices and L.prices[id]) or (ns.VendorPrices and ns.VendorPrices[id])
  if vendor and (not ah or vendor <= ah) then return vendor, true end
  return ah, false
end

--- What the reagents of one craft cost. Returns { total=, rest= (only what you do not carry yet),
--- priced= (reagents with a price), missing= { reagents without one }, oldest= (time the oldest auction
--- price was seen) } and the reagent list, where each priced reagent gets each=, cost= and vendor=.
function R.Cost(key, book)
  local list = R.Reagents(key)
  local out = { total = 0, rest = 0, priced = 0, missing = {} }
  for _, rg in ipairs(list) do
    local price, vendor = R.UnitPrice(rg.id, book)
    if price then
      rg.each, rg.cost, rg.vendor = price, price * rg.count, vendor
      out.total = out.total + rg.cost
      out.rest = out.rest + price * math.max(0, rg.count - rg.have)
      out.priced = out.priced + 1
      local t = not vendor and tonumber(book.items[tostring(rg.id)].t)
      if t and (not out.oldest or t < out.oldest) then out.oldest = t end
    else
      out.missing[#out.missing + 1] = rg
    end
  end
  return out, list
end

--- Crafted item id -> list of its recipe keys.
function R.Crafts()
  if crafts then return crafts end
  crafts = {}
  for key, r in pairs(ns.Recipes or {}) do
    if r.c then
      crafts[r.c] = crafts[r.c] or {}
      table.insert(crafts[r.c], key)
    end
  end
  return crafts
end

--- Cheapest recipe for an item: recipe key and copper per item made. The copper is nil while a reagent
--- has no price, and the key is nil when nothing makes it. known: only recipes this character knows.
function R.CraftCost(itemId, book, known)
  local bestKey, best
  for _, key in ipairs(R.Crafts()[itemId] or {}) do
    local r = R.Get(key)
    if r and r.r and #r.r > 0 and (not known or R.IsKnown(key)) then
      local total = 0
      for i = 1, #r.r, 2 do
        local each = R.UnitPrice(r.r[i], book)
        if not each then total = nil break end
        total = total + each * r.r[i + 1]
      end
      if total then
        local made = type(r.cc) == "table" and (r.cc[1] + r.cc[2]) / 2 or r.cc or 1
        total = math.floor(total / made + 0.5)
      end
      if not bestKey or (total and (not best or total < best)) then bestKey, best = key, total end
    end
  end
  return bestKey, best
end

-------------------------------------------------------------------------------
-- filtering
-------------------------------------------------------------------------------
--- f: { prof=, cat=, text=, tag=, min=, max=, canLearn=bool, hideKnown=bool }
--- Returns a sorted list of keys: by skill (unknown skill last), then name.
function R.Filter(f)
  f = f or {}
  local out = {}
  local text = f.text and f.text ~= "" and string.lower(f.text) or nil
  local mySkill = f.canLearn and f.prof and R.MySkill(f.prof)
  for key, r in pairs(ns.Recipes or {}) do
    local ok = (not f.prof or r.p == f.prof)
    local skill = (f.min or f.max or f.canLearn) and R.SkillOf(key)
    if ok and f.min and (skill or 0) < f.min then ok = false end
    if ok and f.max and (not skill or skill > f.max) then ok = false end
    if ok and f.cat and R.Category(key) ~= f.cat then ok = false end
    if ok and f.hideKnown and R.IsKnown(key) then ok = false end
    if ok and f.canLearn then
      local mine = mySkill or (R.MySkill(r.p))
      if not mine or not skill or skill > mine or R.IsKnown(key) then ok = false end
    end
    if ok and f.tag then
      local hit = false
      for _, t in ipairs(R.LearnTags(key)) do if t == f.tag then hit = true break end end
      ok = hit
    end
    if ok and text then
      local hit = string.find(string.lower(r.n or ""), text, 1, true) ~= nil
      if not hit and not r.c then
        local e = R.Effect(key, true)
        hit = e ~= nil and string.find(string.lower(e), text, 1, true) ~= nil
      end
      if not hit and r.r then
        for i = 1, #r.r, 2 do
          local n = ns.SourceItemName and ns.SourceItemName(r.r[i])
          if n and string.find(string.lower(n), text, 1, true) then hit = true break end
        end
      end
      ok = hit
    end
    if ok then out[#out + 1] = key end
  end
  local Rs = ns.Recipes
  local sk = {}
  for _, k in ipairs(out) do sk[k] = R.SkillOf(k) or 9999 end
  table.sort(out, function(a, b)
    local ra, rb = Rs[a], Rs[b]
    local sa, sb = sk[a], sk[b]
    if sa ~= sb then return sa < sb end
    if ra.n ~= rb.n then return (ra.n or "") < (rb.n or "") end
    return a < b
  end)
  return out
end

--- Categories present for a profession (or all), sorted by name, with counts.
function R.Categories(prof)
  local counts = {}
  for key, r in pairs(ns.Recipes or {}) do
    if not prof or r.p == prof then
      local c = R.Category(key)
      counts[c] = (counts[c] or 0) + 1
    end
  end
  local out = {}
  for c, n in pairs(counts) do out[#out + 1] = { name = c, count = n } end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

function R.ProfessionCounts()
  local counts = {}
  for _, r in pairs(ns.Recipes or {}) do counts[r.p] = (counts[r.p] or 0) + 1 end
  return counts
end

-------------------------------------------------------------------------------
-- crafting materials (every reagent used by a recipe)
-------------------------------------------------------------------------------
local function materials()
  if mats then return mats end
  mats = {}
  for key, r in pairs(ns.Recipes or {}) do
    local list = r.r or {}
    for i = 1, #list, 2 do
      local m = mats[list[i]]
      if not m then m = { uses = {}, profs = {} }; mats[list[i]] = m end
      m.uses[#m.uses + 1] = key
      m.profs[r.p] = true
    end
  end
  return mats
end
function R.ResetMaterials() mats = nil end

function R.Material(id) return materials()[id] end

--- Recipes that use a material, lowest skill first.
function R.UsedIn(id)
  local m = materials()[id]
  local out = {}
  for _, k in ipairs(m and m.uses or {}) do out[#out + 1] = k end
  table.sort(out, function(a, b)
    local sa, sb = R.SkillOf(a) or 9999, R.SkillOf(b) or 9999
    if sa ~= sb then return sa < sb end
    return (ns.Recipes[a].n or "") < (ns.Recipes[b].n or "")
  end)
  return out
end

local MAT_TRADE = { [1] = "Parts", [2] = "Explosives", [3] = "Devices", [4] = "Gems", [5] = "Cloth", [6] = "Leather",
  [7] = "Metal and stone", [8] = "Cooking", [9] = "Herbs", [10] = "Elemental", [12] = "Enchanting" }
local MAT_WORDS = {
  { "cloth", "Cloth" }, { "bolt of", "Cloth" }, { "silk", "Cloth" }, { "thread", "Cloth" }, { "dye", "Cloth" },
  { "leather", "Leather" }, { "hide", "Leather" }, { "scale", "Leather" }, { "salt", "Leather" },
  { " ore", "Metal and stone" }, { " bar", "Metal and stone" }, { "stone", "Metal and stone" }, { "flux", "Metal and stone" },
  { "dust", "Enchanting" }, { "essence", "Enchanting" }, { "shard", "Enchanting" }, { "rod", "Enchanting" },
  { "of fire", "Elemental" }, { "of earth", "Elemental" }, { "of water", "Elemental" }, { "of air", "Elemental" },
  { "elemental", "Elemental" }, { "vial", "Vials" }, { "gem", "Gems" }, { "pearl", "Gems" },
}

local matCat = {}
function R.MaterialCategory(id)
  local c = matCat[id]
  if c then return c end
  local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if fn then
    local ok, _, _, _, _, _, classID, subID = pcall(fn, id)
    if ok and classID == 7 and MAT_TRADE[subID] then c = MAT_TRADE[subID] end
  end
  if not c then
    for _, s in ipairs(ns.Sources and ns.Sources[id] or {}) do
      if s[1] == "o" then
        local o = ns.SourceObjects and ns.SourceObjects[s[2]]
        if o and o.g == "herb" then c = "Herbs" elseif o and o.g == "ore" then c = "Metal and stone" end
      elseif s[1] == "sk" or s[1] == "k" then c = c or "Leather"
      elseif s[1] == "f" then c = c or "Cooking" end
      if c then break end
    end
  end
  if not c then
    local lower = " " .. string.lower(ns.SourceItemName and ns.SourceItemName(id) or "")
    for _, w in ipairs(MAT_WORDS) do
      if string.find(lower, w[1], 1, true) then c = w[2]; break end
    end
  end
  if not c then
    local m = materials()[id]
    if m and m.profs[185] and not next(m.profs, next(m.profs)) then c = "Cooking" end
  end
  c = c or "Other"
  matCat[id] = c
  return c
end

R.MAT_TAG_TEXT = { herb = "Herbalism", ore = "Mining", skin = "Skinning", fish = "Fishing", vendor = "Vendor",
  craft = "Crafted", drop = "Drop", quest = "Quest", container = "Container", unknown = "Unknown" }
R.MAT_TAG_COLOR = { herb = "80ff40", ore = "c0c0c0", skin = "d0a070", fish = "60c0ff", vendor = "40c0ff",
  craft = "40ff80", drop = "ffd100", quest = "ffff40", container = "ffd100", unknown = "999999" }

function R.MaterialTags(id)
  local tags, have = {}, {}
  local function add(t) if not have[t] then have[t] = true; tags[#tags + 1] = t end end
  for _, s in ipairs(ns.Sources and ns.Sources[id] or {}) do
    local k = s[1]
    if k == "o" then
      local o = ns.SourceObjects and ns.SourceObjects[s[2]]
      add((o and o.g == "herb" and "herb") or (o and o.g == "ore" and "ore") or "container")
    elseif k == "sk" or k == "k" then add("skin")
    elseif k == "f" then add("fish")
    elseif k == "v" then add("vendor")
    elseif k == "c" then add("craft")
    elseif k == "d" or k == "w" or k == "b" then add("drop")
    elseif k == "q" then add("quest")
    elseif k == "i" then add("container") end
  end
  if not have.craft and R.Find(id) then add("craft") end
  local L = ForeverItemsFinderDB and ForeverItemsFinderDB.learned
  for _, s in ipairs(L and L.items and L.items[id] or {}) do
    if s.k == "v" then add("vendor") elseif s.k == "q" then add("quest") else add("drop") end
  end
  if #tags == 0 then add("unknown") end
  return tags
end

function R.MaterialSummary(id, max)
  local parts = {}
  for i, t in ipairs(R.MaterialTags(id)) do
    if i > (max or 3) then break end
    parts[#parts + 1] = "|cff" .. R.MAT_TAG_COLOR[t] .. R.MAT_TAG_TEXT[t] .. "|r"
  end
  return table.concat(parts, ", ")
end

--- f: { text=, cat=, prof= (used by), tag= }. Sorted by name.
function R.FilterMaterials(f)
  f = f or {}
  local text = f.text and f.text ~= "" and string.lower(f.text) or nil
  local out, names = {}, {}
  for id, m in pairs(materials()) do
    local ok = (not f.prof or m.profs[f.prof])
    if ok and f.cat and R.MaterialCategory(id) ~= f.cat then ok = false end
    local name = ns.SourceItemName and ns.SourceItemName(id) or tostring(id)
    if ok and text and not string.find(string.lower(name), text, 1, true) then ok = false end
    if ok and f.tag then
      local hit = false
      for _, t in ipairs(R.MaterialTags(id)) do if t == f.tag then hit = true break end end
      ok = hit
    end
    if ok then out[#out + 1] = id; names[id] = name end
  end
  table.sort(out, function(a, b)
    if names[a] ~= names[b] then return names[a] < names[b] end
    return a < b
  end)
  return out
end

function R.MaterialCategories(prof)
  local counts = {}
  for id, m in pairs(materials()) do
    if not prof or m.profs[prof] then
      local c = R.MaterialCategory(id)
      counts[c] = (counts[c] or 0) + 1
    end
  end
  local out = {}
  for c, n in pairs(counts) do out[#out + 1] = { name = c, count = n } end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-------------------------------------------------------------------------------
-- events
-------------------------------------------------------------------------------
if CreateFrame then
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "PLAYER_LOGIN", "SKILL_LINES_CHANGED", "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE",
    "TRADE_SKILL_LIST_UPDATE", "TRAINER_SHOW", "TRAINER_UPDATE", "LEARNED_SPELL_IN_TAB", "NEW_RECIPE_LEARNED",
    "SPELL_DATA_LOAD_RESULT" }) do
    pcall(ev.RegisterEvent, ev, e)
  end
  ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "SPELL_DATA_LOAD_RESULT" then
      -- fires for every spell the client loads; only react to the ones asked for above
      if arg1 and pendingSpells[arg1] then
        pendingSpells[arg1] = nil
        if ns.RecipesTab and ns.RecipesTab.OnSpellLoaded then pcall(ns.RecipesTab.OnSpellLoaded, arg1) end
      end
      return
    end
    local ok, err = pcall(function()
      if event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then R.ScanTrainer()
      elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" or event == "TRADE_SKILL_LIST_UPDATE" then
        R.ScanTradeSkill()
      else
        R.ScanSkills()
      end
    end)
    if not ok and ForeverItemsFinderDB and ForeverItemsFinderDB.debug then
      print("|cff33ff99Gearscout Forever|r recipes error: " .. tostring(err))
    end
    if ns.RecipesTab and ns.RecipesTab.OnDataChanged then pcall(ns.RecipesTab.OnDataChanged) end
  end)
end
