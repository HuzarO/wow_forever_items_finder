-- Reads the game client's own Encounter Journal (EJ_* / C_EncounterJournal) at login:
-- dungeons and raids, their bosses, the loot each boss drops and dungeon entrances on the
-- world map. Forever hides the Journal window, but the client still serves this data,
-- including Forever-only instances. Drop chances are not part of the Journal.
-- The result is cached per game build in ForeverItemsFinderDB.journal.
local _, ns = ...

local Journal = {}
ns.Journal = Journal

local function say(msg) print("|cff33ff99Forever Items Finder|r: " .. msg) end

local function cache()
  ForeverItemsFinderDB = ForeverItemsFinderDB or {}
  return ForeverItemsFinderDB.journal
end

local function buildId()
  if GetBuildInfo then
    local _, build = GetBuildInfo()
    return tostring(build or "?")
  end
  return "?"
end

local function available()
  return EJ_GetNumTiers and EJ_SelectTier and EJ_GetInstanceByIndex and EJ_SelectInstance
    and EJ_GetEncounterInfoByIndex and EJ_SelectEncounter and EJ_GetNumLoot
    and C_EncounterJournal and C_EncounterJournal.GetLootInfoByIndex
end
Journal.Available = function() return available() and true or false end

-- Walk every tier -> instance (dungeons, then raids) -> encounter -> loot.
-- Returns the table that is stored in SavedVariables.
function Journal.Scan()
  local data = { build = buildId(), instances = {}, encounters = {}, items = {}, entrances = {} }
  if not available() then return data end
  local prevTier = EJ_GetCurrentTier and EJ_GetCurrentTier()
  local nItems = 0
  for tier = 1, EJ_GetNumTiers() do
    EJ_SelectTier(tier)
    for _, isRaid in ipairs({ false, true }) do
      for i = 1, 300 do
        local instId, name, _, _, _, _, _, _, _, _, mapID = EJ_GetInstanceByIndex(i, isRaid)
        if not instId then break end
        if not data.instances[instId] then
          data.instances[instId] = { n = name, raid = isRaid or nil, map = mapID }
          EJ_SelectInstance(instId)
          if EJ_ResetLootFilter then pcall(EJ_ResetLootFilter) end
          if EJ_SetLootFilter then pcall(EJ_SetLootFilter, 0, 0) end
          for e = 1, 60 do
            local ename, _, encId = EJ_GetEncounterInfoByIndex(e, instId)
            if not encId then break end
            data.encounters[encId] = { n = ename, i = instId }
            EJ_SelectEncounter(encId)
            for l = 1, (EJ_GetNumLoot() or 0) do
              local info = C_EncounterJournal.GetLootInfoByIndex(l)
              local itemId = info and (info.itemID or info.itemId)
              if itemId then
                local list = data.items[itemId]
                if not list then list = {}; data.items[itemId] = list; nItems = nItems + 1 end
                local dup = false
                for _, x in ipairs(list) do if x == encId then dup = true end end
                if not dup then list[#list + 1] = encId end
              end
            end
          end
        end
      end
    end
  end
  if prevTier and EJ_SelectTier then pcall(EJ_SelectTier, prevTier) end
  if EJ_ResetLootFilter then pcall(EJ_ResetLootFilter) end
  data.itemCount = nItems
  Journal.ScanEntrances(data)
  return data
end

-- Dungeon entrances shown on zone maps: [journalInstanceID] = { uiMapID, x, y }.
function Journal.ScanEntrances(data)
  local getE = C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap
  if not (getE and C_Map and C_Map.GetMapChildrenInfo and Enum and Enum.UIMapType) then return end
  local seen = {}
  local roots = { 946, 947 } -- Cosmic, Azeroth: children cover every continent and zone
  for _, root in ipairs(roots) do
    local ok, children = pcall(C_Map.GetMapChildrenInfo, root, Enum.UIMapType.Zone, true)
    if ok and children then
      for _, m in ipairs(children) do
        if not seen[m.mapID] then
          seen[m.mapID] = true
          local ok2, list = pcall(getE, m.mapID)
          if ok2 and list then
            for _, en in ipairs(list) do
              if en.journalInstanceID and en.position and not data.entrances[en.journalInstanceID] then
                local x, y = en.position:GetXY()
                data.entrances[en.journalInstanceID] = { m.mapID, x, y }
              end
            end
          end
        end
      end
    end
  end
end

function Journal.Get() return cache() end

-- Scan unless this build was already scanned and had loot.
function Journal.Ensure(force)
  local c = cache()
  if not force and c and c.build == buildId() and (c.itemCount or 0) > 0 then return c end
  local ok, data = pcall(Journal.Scan)
  if not ok then
    if ForeverItemsFinderDB and ForeverItemsFinderDB.debug then say("journal scan failed: " .. tostring(data)) end
    return c
  end
  ForeverItemsFinderDB.journal = data
  return data
end

function Journal.Report()
  local c = Journal.Ensure(true) or {}
  local ni, ne, nn = 0, 0, 0
  for _ in pairs(c.instances or {}) do ni = ni + 1 end
  for _ in pairs(c.encounters or {}) do ne = ne + 1 end
  for _ in pairs(c.entrances or {}) do nn = nn + 1 end
  if not available() then
    say("this client has no Encounter Journal API")
  else
    say(string.format("Encounter Journal: %d instances, %d bosses, %d items with boss loot, %d entrances on the map",
      ni, ne, c.itemCount or 0, nn))
  end
  if ne == 0 then
    say("WoW: Forever disables the Encounter Journal, so boss loot comes from the addon's own tables " ..
      "and from what your group loots (it is remembered as you play).")
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  -- after other addons have loaded, off the login frame
  if C_Timer and C_Timer.After then
    C_Timer.After(5, function() Journal.Ensure() end)
  else
    Journal.Ensure()
  end
end)
