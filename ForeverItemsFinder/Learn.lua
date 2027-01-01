-- Learns item sources on Forever while you play: what NPCs and containers drop
-- (with a running drop chance), what bosses drop for the whole group (loot roll
-- history, chance = drops / kills), which instance they are in and where its
-- entrance is, what vendors sell and what quests give.
-- Forever disables the Encounter Journal, so this is how boss loot of Forever-only
-- dungeons and raids becomes known.
-- This is the only source that knows Forever-only content for sure.
-- Stored in ForeverItemsFinderDB.learned; nothing leaves your computer.
local _, ns = ...

local MAX_POINTS = 5
local seenCorpses = {}  -- GUIDs looted this session, so a corpse counts once

local function store()
  ForeverItemsFinderDB = ForeverItemsFinderDB or {}
  local L = ForeverItemsFinderDB.learned
  if not L then
    L = { items = {}, npcs = {}, objects = {}, quests = {} }
    ForeverItemsFinderDB.learned = L
  end
  L.instances = L.instances or {}   -- [instanceMapID] = { n=, raid=, entrance={uiMap,x,y} }
  L.encounters = L.encounters or {} -- [encounterID] = { n=, inst=instanceMapID, kills= }
  return L
end

local RECIPE_CLASS = 9

local function isRecipeItem(itemId)
  local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not fn then return false end
  local ok, _, _, _, _, _, classID = pcall(fn, itemId)
  return ok and classID == RECIPE_CLASS
end

-- Gear in the item database, and recipe items (patterns, plans, ...) for the recipe browser.
local function wanted(itemId)
  if not itemId then return false end
  if ns.Items and ns.Items[itemId] ~= nil then return true end
  return isRecipeItem(itemId)
end

-- Names of recipe items seen in game, so recipes added by Forever can be matched to them.
local function rememberName(itemId, link)
  if not (itemId and link) or (ns.Items and ns.Items[itemId]) then return end
  local name = string.match(link, "%[(.-)%]")
  if not name then return end
  local L = ForeverItemsFinderDB and ForeverItemsFinderDB.learned
  if not L then return end
  L.names = L.names or {}
  L.names[itemId] = name
end

local function idFromLink(link)
  return link and tonumber(string.match(link, "item:(%d+)"))
end

-- "Creature-0-1-2-3-<npcId>-<spawn>" -> "Creature", npcId
local function parseGUID(guid)
  if not guid then return nil end
  local kind, _, _, _, _, id = strsplit("-", guid)
  return kind, tonumber(id)
end

local function addPoint(rec)
  if not (C_Map and C_Map.GetBestMapForUnit) then return end
  local m = C_Map.GetBestMapForUnit("player")
  local pos = m and C_Map.GetPlayerMapPosition(m, "player")
  if not pos then return end
  local x, y = pos:GetXY()
  rec.pts = rec.pts or {}
  for _, p in ipairs(rec.pts) do
    if p[1] == m and math.abs(p[2] - x) < 0.03 and math.abs(p[3] - y) < 0.03 then return end
  end
  if #rec.pts >= MAX_POINTS then table.remove(rec.pts, 1) end
  rec.pts[#rec.pts + 1] = { m, math.floor(x * 1000 + 0.5) / 1000, math.floor(y * 1000 + 0.5) / 1000 }
end

-------------------------------------------------------------------------------
-- instances and their entrances
-------------------------------------------------------------------------------
local lastOutdoor, lastOutdoorTime -- last position outside an instance

local function currentInstance()
  if not (IsInInstance and IsInInstance()) or not GetInstanceInfo then return nil end
  local name, kind, _, _, _, _, _, mapId = GetInstanceInfo()
  if not mapId or (kind ~= "party" and kind ~= "raid") then return nil end
  local L = store()
  local rec = L.instances[mapId]
  if not rec then rec = {}; L.instances[mapId] = rec end
  rec.n = name or rec.n
  rec.raid = (kind == "raid") or nil
  return mapId, rec
end
ns.LearnCurrentInstance = currentInstance

local function rememberOutdoor()
  if IsInInstance and IsInInstance() then return end
  if not (C_Map and C_Map.GetBestMapForUnit) then return end
  local m = C_Map.GetBestMapForUnit("player")
  local pos = m and C_Map.GetPlayerMapPosition(m, "player")
  if not pos then return end
  local x, y = pos:GetXY()
  lastOutdoor = { m, math.floor(x * 1000 + 0.5) / 1000, math.floor(y * 1000 + 0.5) / 1000 }
  lastOutdoorTime = GetTime and GetTime() or 0
end

local function onZoneChanged()
  local mapId, rec = currentInstance()
  if not mapId then rememberOutdoor(); return end
  -- Entered an instance: the last outdoor spot (seen within 2 minutes) is the entrance.
  local now = GetTime and GetTime() or 0
  if not rec.entrance and lastOutdoor and (now - (lastOutdoorTime or 0)) < 120 then
    rec.entrance = lastOutdoor
  end
end

-------------------------------------------------------------------------------
-- item sources
-------------------------------------------------------------------------------
local function addItemSource(itemId, kind, id, extra)
  local L = store()
  local list = L.items[itemId]
  if not list then list = {}; L.items[itemId] = list end
  for _, s in ipairs(list) do
    if s.k == kind and s.id == id then
      if kind == "d" or kind == "e" then s.c = (s.c or 0) + 1 end
      if extra then for k, v in pairs(extra) do s[k] = v end end
      return s
    end
  end
  local s = { k = kind, id = id, c = 1 }
  if extra then for k, v in pairs(extra) do s[k] = v end end
  list[#list + 1] = s
  return s
end

local function onLoot()
  local L = store()
  local counted = {}
  for slot = 1, (GetNumLootItems and GetNumLootItems() or 0) do
    local link = GetLootSlotLink and GetLootSlotLink(slot)
    local itemId = idFromLink(link)
    if wanted(itemId) then rememberName(itemId, link) end
    local srcs = { GetLootSourceInfo and GetLootSourceInfo(slot) }
    for i = 1, #srcs, 2 do
      local guid = srcs[i]
      local kind, id = parseGUID(guid)
      if id and (kind == "Creature" or kind == "GameObject") then
        local tbl = kind == "Creature" and L.npcs or L.objects
        local rec = tbl[id]
        if not rec then rec = {}; tbl[id] = rec end
        if not counted[guid] and not seenCorpses[guid] then
          counted[guid] = true
          rec.loots = (rec.loots or 0) + 1
          local inst = currentInstance()
          if inst then rec.inst = inst else addPoint(rec) end
          if kind == "Creature" and UnitGUID and UnitGUID("target") == guid then
            rec.n = UnitName("target")
          end
        end
        if wanted(itemId) then
          addItemSource(itemId, kind == "Creature" and "d" or "o", id)
        end
      end
    end
  end
  for guid in pairs(counted) do seenCorpses[guid] = true end
end

local function npcFromUnit()
  local kind, id = parseGUID(UnitGUID and UnitGUID("npc"))
  if kind ~= "Creature" or not id then return nil end
  local L = store()
  local rec = L.npcs[id] or {}
  L.npcs[id] = rec
  rec.n = UnitName("npc") or rec.n
  addPoint(rec)
  return id
end
ns.LearnNpcFromUnit = npcFromUnit

--- What a vendor asks for one piece of a crafting reagent, unless the stock is limited.
local function rememberPrice(i, itemId)
  if not (itemId and ns.RecipeDB and ns.RecipeDB.Material(itemId)) then return end
  local price, stack, available, extended
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local m = C_MerchantFrame.GetItemInfo(i)
    if m then price, stack, available, extended = m.price, m.stackCount, m.numAvailable, m.hasExtendedCost end
  elseif GetMerchantItemInfo then
    local _
    _, _, price, stack, available, _, _, extended = GetMerchantItemInfo(i)
  end
  if not price or price <= 0 or available ~= -1 or extended then return end
  local L = store()
  L.prices = L.prices or {}
  L.prices[itemId] = price / math.max(1, stack or 1)
end

local function onMerchant()
  local npc
  for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
    local itemId = GetMerchantItemID and GetMerchantItemID(i)
    rememberPrice(i, itemId)
    if wanted(itemId) then
      npc = npc or npcFromUnit()
      if not npc then return end
      if GetMerchantItemLink then rememberName(itemId, GetMerchantItemLink(i)) end
      local extra
      local costs = GetMerchantItemCostInfo and GetMerchantItemCostInfo(i) or 0
      if costs > 0 then
        local _, _, link, currencyName = GetMerchantItemCostItem(i, 1)
        extra = { cost = currencyName or (link and string.match(link, "%[(.-)%]")) }
      end
      addItemSource(itemId, "v", npc, extra)
    end
  end
end

local function onQuest()
  local qid = GetQuestID and GetQuestID()
  if not qid or qid == 0 then return end
  local L = store()
  local q = L.quests[qid]
  local function record(itemId, choice, link)
    if not wanted(itemId) then return end
    rememberName(itemId, link)
    if not q then
      q = { n = GetTitleText and GetTitleText() }
      L.quests[qid] = q
      npcFromUnit()
      addPoint(q)
    end
    addItemSource(itemId, "q", qid, choice and { choice = true } or nil)
  end
  for i = 1, (GetNumQuestRewards and GetNumQuestRewards() or 0) do
    local link = GetQuestItemLink("reward", i)
    record(idFromLink(link), false, link)
  end
  for i = 1, (GetNumQuestChoices and GetNumQuestChoices() or 0) do
    local link = GetQuestItemLink("choice", i)
    record(idFromLink(link), true, link)
  end
end

-------------------------------------------------------------------------------
-- boss kills and the group's loot (roll history)
-------------------------------------------------------------------------------
local killOf = {}     -- [encounterID] = kill number this session's drops belong to
local seenDrops = {}  -- "enc:kill:lootListKey" already counted

local function onEncounterEnd(encounterID, name, _, _, success)
  if not encounterID or success ~= 1 then return end
  local L = store()
  local rec = L.encounters[encounterID]
  if not rec then rec = {}; L.encounters[encounterID] = rec end
  rec.n = name or rec.n
  rec.inst = currentInstance() or rec.inst
  rec.kills = (rec.kills or 0) + 1
  killOf[encounterID] = rec.kills
end

local function onLootHistory(encounterID)
  if not (encounterID and C_LootHistory and C_LootHistory.GetSortedDropsForEncounter) then return end
  local L = store()
  local enc = L.encounters[encounterID]
  if not enc or not killOf[encounterID] then return end -- only kills seen this session
  local drops = C_LootHistory.GetSortedDropsForEncounter(encounterID) or {}
  for _, d in ipairs(drops) do
    local key = encounterID .. ":" .. killOf[encounterID] .. ":" .. tostring(d.lootListKey)
    local itemId = idFromLink(d.itemHyperlink)
    if not seenDrops[key] and wanted(itemId) then
      seenDrops[key] = true
      addItemSource(itemId, "e", encounterID)
    end
  end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "LOOT_OPENED", "MERCHANT_SHOW", "QUEST_DETAIL", "QUEST_COMPLETE", "ENCOUNTER_END",
  "LOOT_HISTORY_UPDATE_ENCOUNTER", "LOOT_HISTORY_UPDATE_DROP", "PLAYER_ENTERING_WORLD",
  "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED" }) do
  pcall(ev.RegisterEvent, ev, e)
end
if C_Timer and C_Timer.NewTicker then
  C_Timer.NewTicker(5, function() pcall(rememberOutdoor) end)
end
ev:SetScript("OnEvent", function(_, event, ...)
  local args = { ... }
  local ok, err = pcall(function()
    if event == "LOOT_OPENED" then onLoot()
    elseif event == "MERCHANT_SHOW" then onMerchant()
    elseif event == "ENCOUNTER_END" then onEncounterEnd(unpack(args))
    elseif event == "LOOT_HISTORY_UPDATE_ENCOUNTER" or event == "LOOT_HISTORY_UPDATE_DROP" then onLootHistory(args[1])
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED" then onZoneChanged()
    else onQuest() end
  end)
  if not ok and ForeverItemsFinderDB and ForeverItemsFinderDB.debug then
    print("|cff33ff99Gearscout Forever|r learn error: " .. tostring(err))
  end
end)

function ns.LearnedStats()
  local L = store()
  local n = 0
  for _ in pairs(L.items) do n = n + 1 end
  return n
end
