-- Learns item sources on Forever while you play: what NPCs and containers drop
-- (with a running drop chance), what vendors sell and what quests give.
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
  return L
end

local function wanted(itemId)
  return itemId and ns.Items and ns.Items[itemId] ~= nil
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

local function addItemSource(itemId, kind, id, extra)
  local L = store()
  local list = L.items[itemId]
  if not list then list = {}; L.items[itemId] = list end
  for _, s in ipairs(list) do
    if s.k == kind and s.id == id then
      if kind == "d" then s.c = (s.c or 0) + 1 end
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
    local itemId = idFromLink(GetLootSlotLink and GetLootSlotLink(slot))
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
          addPoint(rec)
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

local function onMerchant()
  local npc
  for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
    local itemId = GetMerchantItemID and GetMerchantItemID(i)
    if wanted(itemId) then
      npc = npc or npcFromUnit()
      if not npc then return end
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
  local function record(itemId, choice)
    if not wanted(itemId) then return end
    if not q then
      q = { n = GetTitleText and GetTitleText() }
      L.quests[qid] = q
      npcFromUnit()
      addPoint(q)
    end
    addItemSource(itemId, "q", qid, choice and { choice = true } or nil)
  end
  for i = 1, (GetNumQuestRewards and GetNumQuestRewards() or 0) do
    record(idFromLink(GetQuestItemLink("reward", i)), false)
  end
  for i = 1, (GetNumQuestChoices and GetNumQuestChoices() or 0) do
    record(idFromLink(GetQuestItemLink("choice", i)), true)
  end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "LOOT_OPENED", "MERCHANT_SHOW", "QUEST_DETAIL", "QUEST_COMPLETE" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
  local ok, err = pcall(function()
    if event == "LOOT_OPENED" then onLoot()
    elseif event == "MERCHANT_SHOW" then onMerchant()
    else onQuest() end
  end)
  if not ok and ForeverItemsFinderDB and ForeverItemsFinderDB.debug then
    print("|cff33ff99Forever Items Finder|r learn error: " .. tostring(err))
  end
end)

function ns.LearnedStats()
  local L = store()
  local n = 0
  for _ in pairs(L.items) do n = n + 1 end
  return n
end
