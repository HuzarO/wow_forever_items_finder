-- ItemCache: items the Blizzard Web API does not serve on WoW: Forever (most new boss loot,
-- and some vanilla items) are listed in ns.ExtraItems by tools/build_sources.py because a
-- loot table, vendor or quest gives them. The game client knows them, so they are read here
-- with C_Item / C_TooltipInfo, turned into the same records as Data/Items.lua and saved per
-- client build in ForeverItemsFinderDB.itemCache.
local _, ns = ...

local Cache = {}
ns.ItemCache = Cache

local BATCH = 40          -- items requested per step
local STEP = 0.25         -- seconds between steps
local MAX_PASSES = 4      -- items still unknown after this many passes are given up for this session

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

--- Build an Items.lua record from the client, or false when the id is not armor/weapon
--- (or not the item the data expects), or nil while the client is still loading it.
function Cache.Read(id, expectName)
  local name, link, quality, ilvl, reqLevel, _, _, _, equipLoc, _, _, classID, subclassID = itemInfo(id)
  if not name then return nil end
  if classID ~= 2 and classID ~= 4 then return false end
  local sl = slotOf(equipLoc)
  if not sl then return false end
  if type(expectName) == "string" and expectName ~= "" and expectName ~= name then return false end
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
  local build = GetBuildInfo and select(2, GetBuildInfo()) or "?"
  local c = ForeverItemsFinderDB.itemCache
  if not c or c.build ~= build then
    c = { build = build, items = {}, skip = {} }
    ForeverItemsFinderDB.itemCache = c
  end
  return c
end

--- Put cached client items into ns.Items (never over the Web API's own records).
function Cache.Apply()
  local c = store()
  local n = 0
  for id, item in pairs(c.items) do
    if ns.Items and not ns.Items[id] then
      ns.Items[id] = item
      n = n + 1
    end
  end
  return n
end

--- Ids still to read from the client.
function Cache.Pending()
  local c = store()
  local list = {}
  for id in pairs(ns.ExtraItems or {}) do
    if not c.items[id] and not c.skip[id] and not (ns.Items and ns.Items[id]) then list[#list + 1] = id end
  end
  table.sort(list)
  return list
end

local running = false
--- Read the pending items in small batches; onDone(added) when finished.
function Cache.Run(onDone)
  if running then return end
  local c = store()
  local queue = Cache.Pending()
  if #queue == 0 then
    if onDone then onDone(0) end
    return
  end
  running = true
  local added, pass, idx, retry = 0, 1, 1, {}
  local function step()
    for _ = 1, BATCH do
      local id = queue[idx]
      if not id then break end
      idx = idx + 1
      local ok, item = pcall(Cache.Read, id, ns.ExtraItems[id])
      if ok and item then
        c.items[id] = item
        if ns.Items and not ns.Items[id] then ns.Items[id] = item end
        added = added + 1
      elseif ok and item == false then
        c.skip[id] = true
      else
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        retry[#retry + 1] = id
      end
    end
    if idx > #queue then
      if #retry > 0 and pass < MAX_PASSES then
        queue, retry, idx, pass = retry, {}, 1, pass + 1
      else
        running = false
        if ns.UI and ns.UI.Refresh then pcall(ns.UI.Refresh) end
        if onDone then onDone(added, #retry) end
        return
      end
    end
    if C_Timer and C_Timer.After then C_Timer.After(STEP, step) else step() end
  end
  step()
end

function Cache.Report()
  local c = store()
  local ni, ns_ = 0, 0
  for _ in pairs(c.items) do ni = ni + 1 end
  for _ in pairs(c.skip) do ns_ = ns_ + 1 end
  print(string.format("|cff33ff99ForeverItemsFinder|r: %d items read from the game client " ..
    "(not in Blizzard's web API), %d ids skipped (not armor/weapons or not on Forever), %d still pending.",
    ni, ns_, #Cache.Pending()))
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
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
