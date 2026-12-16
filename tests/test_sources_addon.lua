-- Sources, map pins, tracker and learning against a stub WoW API.
-- Run: lua5.1 tests/test_sources_addon.lua   (from the repo root)
local failures, count = 0, 0
local function check(name, cond)
  count = count + 1
  if not cond then failures = failures + 1; io.write("FAIL: " .. name .. "\n") end
end

-------------------------------------------------------------------------------
-- stub WoW API
-------------------------------------------------------------------------------
local printed = {}
print_ = print
print = function(s) printed[#printed + 1] = s end

local function newObject(kind)
  local o = { kind = kind, shown = true, scripts = {}, events = {} }
  return setmetatable(o, { __index = function(t, k)
    if k == "SetScript" then return function(self, ev, fn) self.scripts[ev] = fn end end
    if k == "HookScript" then return function(self, ev, fn) self.scripts[ev] = fn end end
    if k == "RegisterEvent" then return function(self, ev) self.events[ev] = true end end
    if k == "SetText" then return function(self, v) self.text = v end end
    if k == "GetText" then return function(self) return rawget(self, "text") end end
    if k == "Show" then return function(self) self.shown = true end end
    if k == "Hide" then return function(self) self.shown = false end end
    if k == "SetShown" then return function(self, v) self.shown = v and true or false end end
    if k == "IsShown" then return function(self) return self.shown end end
    if k == "GetName" then return function(self) return rawget(self, "name") end end
    if k == "GetWidth" or k == "GetHeight" then return function() return 1000 end end
    if k == "GetStringHeight" then return function() return 12 end end
    if k == "CreateFontString" or k == "CreateTexture" then return function() return newObject(k) end end
    if k == "Click" then return function(self) if self.scripts.OnClick then self.scripts.OnClick(self) end end end
    return function() end
  end })
end
local frames = {}
CreateFrame = function(kind, name, parent)
  local f = newObject(kind); f.name = name; f.parent = parent
  frames[#frames + 1] = f
  if name then _G[name] = f end
  return f
end
UIParent, GameTooltip, ItemRefTooltip, UISpecialFrames, SlashCmdList = newObject("UIParent"), newObject("Tooltip"), newObject("Tooltip"), {}, {}
IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown = function() return false end, function() return false end, function() return false end
strsplit = function(sep, s)
  local t = {}
  for part in string.gmatch(s, "([^" .. sep .. "]+)") do t[#t + 1] = part end
  return unpack(t)
end
hooksecurefunc = function(a, b, c)
  if type(a) == "string" then
    local orig = _G[a]
    _G[a] = function(...) orig(...); b(...) end
  end
end
HandleModifiedItemClick = function() end
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(self) return self.x, self.y end } end
Enum = { UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3 } }
local waypoint
C_Map = {
  -- Fake projection: continent 0 world (x,y) -> zone 1429, normalised by 10000.
  GetMapPosFromWorldPos = function(cont, v, override)
    return override or 1429, CreateVector2D(math.abs(v.y) / 10000, math.abs(v.x) / 10000)
  end,
  GetMapInfo = function(id) return { mapID = id, mapType = 3, name = id == 1429 and "Elwynn Forest" or "Zone " .. id } end,
  GetBestMapForUnit = function() return 1429 end,
  GetPlayerMapPosition = function() return CreateVector2D(0.5, 0.5) end,
  GetMapRectOnMap = function() return nil end,
  SetUserWaypoint = function(p) waypoint = p end,
  CanSetUserWaypointOnMap = function() return true end,
}
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m = m, x = x, y = y } end }
C_SuperTrack = { SetSuperTrackedUserWaypoint = function() end }
local bag = {}
C_Item = {
  GetItemCount = function(id) return bag[id] or 0 end,
  GetItemIconByID = function() return 1 end,
  GetItemNameByID = function(id) return "Cached item " .. id end,
  GetItemInfo = function(id) return "x", "|Hitem:" .. id .. "|h[x]|h" end,
}
WorldMapFrame = newObject("WorldMapFrame")
WorldMapFrame.shown = false
WorldMapFrame.GetCanvas = function() return WorldMapFrame.canvas end
WorldMapFrame.canvas = newObject("Canvas")
WorldMapFrame.GetMapID = function(self) return self.mapId end
WorldMapFrame.SetMapID = function(self, m) self.mapId = m end
WorldMapFrame.OnMapChanged = function() end
WorldMapFrame.ScrollContainer = { GetCanvasScale = function() return 2 end }
ToggleWorldMap = function() WorldMapFrame.shown = true end

-------------------------------------------------------------------------------
-- load addon files with fixtures
-------------------------------------------------------------------------------
local ns = {}
for _, f in ipairs({ "ForeverItemsFinder/Core.lua", "tests/fixtures/Items.lua", "tests/fixtures/Sources.lua",
                     "ForeverItemsFinder/Classes.lua", "ForeverItemsFinder/Search.lua",
                     "ForeverItemsFinder/Sources.lua", "ForeverItemsFinder/MapPins.lua",
                     "ForeverItemsFinder/Tracker.lua", "ForeverItemsFinder/Learn.lua",
                     "ForeverItemsFinder/Journal.lua", "ForeverItemsFinder/ItemCache.lua",
                     "ForeverItemsFinder/SourcesUI.lua" }) do
  assert(loadfile(f))("ForeverItemsFinder", ns)
end
-- a stand-in for the main window's slash handler and the UI registry
local searched
SlashCmdList.FOREVERITEMSFINDER = function(msg) searched = msg end
local reg = { rows = {}, menu = {}, detail = {} }
ns.UI = {
  AddRowButton = function(b) reg.rows[b.key] = b end,
  AddMenuAction = function(a) reg.menu[a.key] = a end,
  AddDetailSection = function(d) reg.detail[d.key] = d end,
  Refresh = function() reg.refreshed = (reg.refreshed or 0) + 1 end,
}
ForeverItemsFinderDB = {}
for _, f in ipairs(frames) do
  if f.events.PLAYER_LOGIN and f.scripts.OnEvent then f.scripts.OnEvent(f, "PLAYER_LOGIN") end
end

-------------------------------------------------------------------------------
-- GetSources
-------------------------------------------------------------------------------
local s = ns.GetSources(90001)
check("drop first", s[1].kind == "drop" and s[1].text == "Drop: Hogger (lvl 11 Elite)" and s[1].chance == 12.5)
check("vendor", s[2].kind == "vendor" and s[2].text:find("<Cloth Vendor>", 1, true))
check("quest", s[3].kind == "quest" and s[3].text == "Quest: Hood Quest (lvl 20, Alliance, reward choice)")
local craft = ns.GetSources(90002)[1]
check("craft text " .. craft.text, craft.text == "Crafted: Tailoring (150) - Sash Pattern")
check("craft reagents", craft.detail[1] == "Reagents: 4x Bolt of Silk, 1x Silkweed")
check("craft recipe source", craft.detail[2] == "Recipe: Pattern: Sash" and craft.detail[3]:find("Drop: Hogger", 1, true))
check("craft points at recipe drop", craft.loc and craft.loc.world)
local boss = ns.GetSources(90003)[1]
check("boss in instance", boss.kind == "boss" and boss.where == "Barrow Deeps" and boss.loc.instance == 2900)
check("boss loot chance + Forever flag", boss.chance == 12.5 and boss.detail[1] == "Added to this boss in WoW: Forever")
local bpts = ns.Map.SourcePoints(boss)
check("boss pin at the Forever dungeon entrance", #bpts == 1 and bpts[1].map == 1431 and bpts[1].x == 0.25)
local dm = ns.GetSources(90004)[1]
check("instance drop has entrance", dm.where == "The Deadmines" and dm.loc.instance == 36)
check("world drop", ns.GetSources(90005)[1].kind == "world")
check("no sources", #ns.GetSources(90006) == 0 and not ns.HasSources(90006))
local lines = ns.SourceSummary(90001, 2)
check("summary " .. lines[1], lines[1] == "Drop: Hogger (lvl 11 Elite)  13%" and lines[3]:find("1 more", 1, true))

-------------------------------------------------------------------------------
-- map
-------------------------------------------------------------------------------
local pts = ns.Map.SourcePoints(s[1])
check("two points", #pts == 2 and pts[1].map == 1429)
check("where from map", ns.Map.SourceWhere(s[1]) == "Elwynn Forest")
local entrance = ns.Map.SourcePoints(dm)
check("entrance point", #entrance == 1 and entrance[1].kind == "instance" and entrance[1].label:find("The Deadmines", 1, true))
check("show item opens map", ns.Map.ShowItem(90001) and WorldMapFrame.shown and WorldMapFrame.mapId == 1429)
check("no location", not ns.Map.ShowItem(90006))
ns.Map.SetWaypoint(pts[1], "x")
check("waypoint set", waypoint and waypoint.m == 1429)

-------------------------------------------------------------------------------
-- tracker + slash commands + registry
-------------------------------------------------------------------------------
SlashCmdList.FOREVERITEMSFINDER("track Shadowweave Hood")
check("tracked by name", ns.IsTracked(90001))
SlashCmdList.FOREVERITEMSFINDER("track item:90002")
check("tracked by link", ns.IsTracked(90002) and #ns.Tracker.List() == 2)
check("tracker visible", ForeverItemsFinderTracker.shown)
SlashCmdList.FOREVERITEMSFINDER("untrack 90002")
check("untracked", not ns.IsTracked(90002))
SlashCmdList.FOREVERITEMSFINDER("where hood")
check("sources window", ForeverItemsFinderSources and ForeverItemsFinderSources.shown)
SlashCmdList.FOREVERITEMSFINDER("shadow>=10")
check("other text still searches", searched == "shadow>=10")
check("registry used", reg.rows.track and reg.rows.map and reg.menu.sources and reg.detail.sources)
reg.rows.track.onClick(90003)
check("row button tracks + refreshes UI", ns.IsTracked(90003) and reg.refreshed >= 1)
check("map button hidden w/o sources", reg.rows.map.isShown(90006) == false)
local sec = reg.detail.sources
local h = sec.update(sec.create(newObject("Parent")), 90001)
check("detail section height", type(h) == "number" and h > 0)

-------------------------------------------------------------------------------
-- learning on Forever
-------------------------------------------------------------------------------
local learnFrame
for _, f in ipairs(frames) do if f.events.LOOT_OPENED then learnFrame = f end end
GetNumLootItems = function() return 1 end
GetLootSlotLink = function() return "|cffffffff|Hitem:90006::::|h[Stormcaller Blade]|h|r" end
GetLootSourceInfo = function() return "Creature-0-1-2-3-4242-0000AAAA", 1 end
UnitGUID = function() return nil end
learnFrame.scripts.OnEvent(learnFrame, "LOOT_OPENED")
learnFrame.scripts.OnEvent(learnFrame, "LOOT_OPENED") -- same corpse again: not counted twice as a loot
GetLootSourceInfo = function() return "Creature-0-1-2-3-4242-0000BBBB", 1 end
GetLootSlotLink = function() return "|Hitem:1234|h[Junk]|h" end
learnFrame.scripts.OnEvent(learnFrame, "LOOT_OPENED")
local learned = ns.GetSources(90006)
check("learned drop", #learned == 1 and learned[1].learned and learned[1].kind == "drop")
check("learned chance " .. tostring(learned[1].chance), learned[1].chance == 100 * 2 / 2)
check("learned has location", learned[1].loc and learned[1].loc.ui and learned[1].loc.ui[1][1] == 1429)

UnitGUID = function() return "Creature-0-1-2-3-11-0000CCCC" end
UnitName = function() return "Merchant Mo" end
GetMerchantNumItems = function() return 2 end
GetMerchantItemID = function(i) return i == 1 and 90001 or 5 end
GetMerchantItemCostInfo = function() return 0 end
learnFrame.scripts.OnEvent(learnFrame, "MERCHANT_SHOW")
local hood = ns.GetSources(90001)
check("learned vendor replaces static one", hood[1].learned and hood[1].kind == "vendor")
local vendors = 0
for _, x in ipairs(hood) do if x.kind == "vendor" then vendors = vendors + 1 end end
check("vendor not duplicated", vendors == 1)

GetQuestID = function() return 77 end
GetTitleText = function() return "New Forever Quest" end
GetNumQuestRewards, GetNumQuestChoices = function() return 0 end, function() return 1 end
GetQuestItemLink = function() return "|Hitem:90006|h[x]|h" end
learnFrame.scripts.OnEvent(learnFrame, "QUEST_DETAIL")
local q
for _, x in ipairs(ns.GetSources(90006)) do if x.kind == "quest" then q = x end end
check("learned quest", q and q.text == "Quest: New Forever Quest (choice)")

-- obtaining a tracked item announces it
local trackerEv
for _, f in ipairs(frames) do if f.events.BAG_UPDATE_DELAYED then trackerEv = f end end
bag[90001] = 1
printed = {}
trackerEv.scripts.OnEvent(trackerEv, "BAG_UPDATE_DELAYED")
local announced = false
for _, p in ipairs(printed) do if tostring(p):find("obtained tracked item", 1, true) then announced = true end end
check("obtained announced", announced)

-------------------------------------------------------------------------------
-- boss loot learned from the group's loot history, instance entrance
-------------------------------------------------------------------------------
GetTime = function() return 100 end
IsInInstance = function() return false end
learnFrame.scripts.OnEvent(learnFrame, "ZONE_CHANGED")          -- outdoors at 1429 (0.5, 0.5)
IsInInstance = function() return true end
GetInstanceInfo = function() return "Barrow Deeps", "party", 1, "Normal", 5, 0, false, 2900 end
learnFrame.scripts.OnEvent(learnFrame, "ZONE_CHANGED_NEW_AREA")  -- walked in: entrance remembered
local drops = { { lootListKey = 1, itemHyperlink = "|cffa335ee|Hitem:90003::::|h[Circlet]|h|r" } }
C_LootHistory = { GetSortedDropsForEncounter = function() return drops end }
learnFrame.scripts.OnEvent(learnFrame, "ENCOUNTER_END", 77, "Barrow King", 1, 5, 1)
learnFrame.scripts.OnEvent(learnFrame, "LOOT_HISTORY_UPDATE_DROP", 77, 1)
learnFrame.scripts.OnEvent(learnFrame, "LOOT_HISTORY_UPDATE_DROP", 77, 1)  -- same drop again: once
drops = {}
learnFrame.scripts.OnEvent(learnFrame, "ENCOUNTER_END", 77, "Barrow King", 1, 5, 1)   -- 2nd kill, no circlet
learnFrame.scripts.OnEvent(learnFrame, "ENCOUNTER_END", 77, "Barrow King", 1, 5, 0)   -- wipe: not a kill
IsInInstance = function() return false end
local circ = ns.GetSources(90003)
local lb = circ[1]
check("learned boss first " .. tostring(lb and lb.text), lb and lb.learned and lb.text == "Boss: Barrow King (Barrow Deeps)")
check("learned boss chance " .. tostring(lb and lb.chance), lb and lb.chance == 50)
check("learned boss entrance", lb and lb.loc and lb.loc.ui[1][1] == 1429 and lb.where == "Barrow Deeps")
local bossCount = 0
for _, x in ipairs(circ) do if x.kind == "boss" then bossCount = bossCount + 1 end end
check("static boss entry merged into the learned one", bossCount == 1)
local dbLine = false
for _, d in ipairs(lb.detail) do if d == "Database chance: 13%" then dbLine = true end end
check("database chance kept as a detail", dbLine)

-------------------------------------------------------------------------------
-- Encounter Journal read from the client
-------------------------------------------------------------------------------
local selectedEnc
local loot = { [50] = { 90006 }, [51] = { 90001 } }
EJ_GetNumTiers, EJ_GetCurrentTier, EJ_SelectTier = function() return 1 end, function() return 1 end, function() end
EJ_GetInstanceByIndex = function(i, raid)
  if i == 1 and not raid then return 900, "Barrow Deeps", "", 0, 0, 0, 0, 0, "", 0, 2900 end
end
EJ_SelectInstance = function() end
EJ_GetEncounterInfoByIndex = function(e)
  if e == 1 then return "Barrow King", "", 50 end
  if e == 2 then return "Hogger", "", 51 end
end
EJ_SelectEncounter = function(id) selectedEnc = id end
EJ_GetNumLoot = function() return #(loot[selectedEnc] or {}) end
C_EncounterJournal = {
  GetLootInfoByIndex = function(i) return { itemID = loot[selectedEnc][i] } end,
  GetDungeonEntrancesForMap = function(m)
    if m == 1429 then return { { journalInstanceID = 900, position = CreateVector2D(0.3, 0.7) } } end
  end,
}
C_Map.GetMapChildrenInfo = function() return { { mapID = 1429 } } end
GetBuildInfo = function() return "1.60.1", "71309" end
check("journal api detected", ns.Journal.Available())
local J = ns.Journal.Ensure(true)
check("journal scanned " .. tostring(J.itemCount), J.itemCount == 2 and J.instances[900].map == 2900)
check("entrance found", J.entrances[900] and J.entrances[900][1] == 1429)
local blade = ns.GetSources(90006)
local jb
for _, x in ipairs(blade) do if x.journal then jb = x end end
check("journal boss source", jb and jb.text == "Boss: Barrow King (Barrow Deeps)" and jb.where == "Barrow Deeps")
local bp = ns.Map.SourcePoints(jb)
check("boss pin at entrance", #bp == 1 and bp[1].map == 1429 and bp[1].x == 0.3)
local hoodSources = ns.GetSources(90001)
local journalDup, hogger = false, nil
for _, x in ipairs(hoodSources) do
  if x.journal then journalDup = true end
  if x.kind == "drop" and x.npc == 448 then hogger = x end
end
check("journal boss merged into classic drop", not journalDup and hogger and hogger.where == "Barrow Deeps" and hogger.chance == 12.5)
check("cached per build", ns.Journal.Ensure() == J)

--------------------------------------------------------------------------------
-- items the Web API does not serve, read from the game client
--------------------------------------------------------------------------------
ns.ExtraItems = { [95001] = true, [95002] = "Old Classic Name", [95003] = true, [95004] = true }
local loaded, requested, timers = {}, {}, {}
local clock = 200
GetTime = function() return clock end
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function runTimers()
  local t = timers; timers = {}
  for _, fn in ipairs(t) do fn() end
end
C_Item = {
  GetItemInfo = function(id)
    if id == 95001 then
      return "Thane's Warhammer", "link95001", 4, 20, 15, "Weapon", "Two-Handed Maces", 1, "INVTYPE_2HWEAPON",
        0, 0, 2, 5
    elseif id == 95002 then
      return "Renamed On Forever", "link95002", 2, 10, 5, "Armor", "Cloth", 1, "INVTYPE_HEAD", 0, 0, 4, 1
    elseif id == 95003 then
      return "Linen Cloth", "link95003", 1, 5, 0, "Trade Goods", "Cloth", 20, "", 0, 0, 7, 5
    elseif id == 95004 and loaded[95004] then
      return "Late Ring", "link95004", 3, 18, 13, "Armor", "Misc", 1, "INVTYPE_FINGER", 0, 0, 4, 0
    end
  end,
  RequestLoadItemDataByID = function(id) requested[id] = (requested[id] or 0) + 1 end,
  GetItemStats = function(link)
    if link == "link95001" then return { ITEM_MOD_STRENGTH_SHORT = 12, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 25.5 } end
    return { ITEM_MOD_STAMINA_SHORT = 3 }
  end,
}
C_TooltipInfo = { GetItemByID = function(id)
  if id ~= 95001 then return { lines = {} } end
  return { lines = { { leftText = "Thane's Warhammer" }, { leftText = "40 - 62 Damage" }, { leftText = "Speed 2.00" },
    { leftText = "Equip: Increases damage done by Shadow spells and effects by up to 7." },
    { leftText = "Equip: Improves your chance to hit by 1%." } } }
end }
ns.ExtraItems[95005] = true   -- the server answers: no such item
local doneAdded
ns.ItemCache.Run(function(added) doneAdded = added end)
check("unknown items requested", requested[95004] == 1 and requested[95005] == 1 and ns.ItemCache.Running() == 2)
ns.ItemCache.OnItemInfo(95005, false)
loaded[95004] = true
ns.ItemCache.OnItemInfo(95004, true)
runTimers()
local th = ns.Items[95001]
check("client item read " .. tostring(doneAdded), doneAdded == 3 and th and th.sl == "TWOHWEAPON" and th.c == 2 and th.sc == 5)
check("client item stats", th and th.s.strength == 12 and th.s.dps == 25.5 and th.s.spell_damage_shadow == 7 and th.s.hit == 1)
check("client weapon damage", th and th.w.min == 40 and th.w.max == 62 and th.w.speed == 2)
check("renamed classic id skipped", ns.Items[95002] == nil and ForeverItemsFinderDB.itemCache.skip[95002])
local linen = ns.OtherItems and ns.OtherItems[95003]
check("non-equipment kept as other item", ns.Items[95003] == nil and linen and linen.n == "Linen Cloth"
  and linen.c == 7 and linen.sc == 5 and linen.src == "client" and not ForeverItemsFinderDB.itemCache.skip[95003])
check("other item cached", ForeverItemsFinderDB.itemCache.other[95003] == linen)
check("item loaded when the server answers", ns.Items[95004] and ns.Items[95004].sl == "FINGER")
check("missing item skipped", ForeverItemsFinderDB.itemCache.skip[95005] and not ns.ItemCache.Running())
check("nothing pending", #ns.ItemCache.Pending() == 0)
-- an item the server never answers is re-requested, then given up for the session
ns.ExtraItems[95006] = true
local given
ns.ItemCache.Run(function(_, g) given = g end)
for _ = 1, 4 do clock = clock + 7; runTimers() end
check("unanswered item retried then given up " .. tostring(given), requested[95006] == 3 and given == 1)
C_Timer = nil
check("effect parser: spell power", ns.ItemCache.ParseEffect(
  "Equip: Increases damage and healing done by magical spells and effects by up to 21.").healing == 21)
check("effect parser: magical damage", ns.ItemCache.ParseEffect(
  "Equip: Increases damage done by magical spells and effects by up to 9.").spell_damage == 9)

-- a data refresh of the addon (hotfixed stats, same client build) reads the client items again
local oldGenerated = ns.DataInfo and ns.DataInfo.generated
ns.DataInfo = ns.DataInfo or {}
ns.DataInfo.generated = "2099-01-01"
check("data refresh clears the client item cache", ns.ItemCache.Apply() == 0 and next(ForeverItemsFinderDB.itemCache.skip) == nil)
ns.DataInfo.generated = oldGenerated
print = print_
print(string.format("%d/%d checks passed", count - failures, count))
if failures > 0 then os.exit(1) end
