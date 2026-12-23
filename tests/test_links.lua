-- Shift-click puts a chat link in from every list of the addon, also with no chat box open and
-- for items the client has not loaded yet. Run: lua5.1 tests/test_links.lua
local texts = {}
local function newObject(kind)
  local o = { kind = kind, shown = true, scripts = {}, hooks = {} }
  return setmetatable(o, { __index = function(t, k)
    if not k:match("^%u") or k == "TitleText" or k == "Instructions" then return nil end
    if k == "SetScript" then return function(self, ev, fn) self.scripts[ev] = fn end end
    if k == "GetScript" then return function(self, ev) return self.scripts[ev] end end
    if k == "HookScript" then return function(self, ev, fn) self.hooks[ev] = fn end end
    if k == "SetText" then return function(self, v) self.text = v; texts[#texts + 1] = v end end
    if k == "GetText" then return function(self) return rawget(self, "text") end end
    if k == "SetChecked" then return function(self, v) self.checked = v end end
    if k == "GetChecked" then return function(self) return rawget(self, "checked") end end
    if k == "Show" then return function(self)
      local was = self.shown; self.shown = true
      if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end end
    if k == "Hide" then return function(self)
      local was = self.shown; self.shown = false
      if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end end
    if k == "SetShown" then return function(self, v) if v then self:Show() else self:Hide() end end end
    if k == "IsShown" or k == "IsVisible" then return function(self) return self.shown end end
    if k == "GetName" then return function(self) return rawget(self, "name") end end
    if k == "GetParent" then return function(self) return rawget(self, "parent") or UIParent end end
    if k == "GetHeight" or k == "GetWidth" or k == "GetRight" then return function() return 400 end end
    if k == "GetStringHeight" then return function() return 12 end end
    if k == "CreateFontString" or k == "CreateTexture" then return function() return newObject(k) end end
    return function() end
  end })
end
local allFrames = {}
CreateFrame = function(kind, name, parent)
  local f = newObject(kind); f.name = name; f.parent = parent; f.shown = true; allFrames[#allFrames + 1] = f; return f
end
UIParent, GameTooltip, UISpecialFrames, SlashCmdList = newObject("UIParent"), newObject("Tooltip"), {}, {}
UnitClass = function() return "Priest", "PRIEST", 5 end
UnitLevel = function() return 60 end
UnitName = function(u) if u == "npc" then return "Trainer Tess" end return "Bart" end
UnitGUID = function(u) if u == "npc" then return "Creature-0-1-2-3-777-0001" end end
GetRealmName = function() return "Realm" end
UnitFactionGroup = function() return "Alliance" end
UnitPosition = function() return -8800, 600, 0, 0 end  -- server x, y, z, continent (Stormwind)
IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown = function() return false end, function() return false end, function() return false end
C_Timer = { After = function(_, fn) fn() end }
ItemRefTooltip = newObject("Tooltip")
strsplit = function(sep, s) local t = {} for p in string.gmatch(s, "([^" .. sep .. "]+)") do t[#t + 1] = p end return unpack(t) end
hooksecurefunc = function() end
HandleModifiedItemClick = function() end
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(self) return self.x, self.y end } end
Enum = { UIMapType = { Continent = 2, Zone = 3 } }
C_Map = {
  GetMapPosFromWorldPos = function(c, v, o) return o or 1429, CreateVector2D(0.4, 0.6) end,
  GetMapInfo = function(id) return { mapID = id, mapType = 3, name = "Elwynn Forest" } end,
  GetBestMapForUnit = function() return 1429 end,
  GetPlayerMapPosition = function() return CreateVector2D(0.5, 0.5) end,
}
local bag = { [300] = 5, [301] = 0 }
C_Item = { GetItemCount = function(id) return bag[id] or 0 end, GetItemIconByID = function() return 1 end,
  GetItemNameByID = function(id) return "item" .. id end,
  GetItemInfoInstant = function(id)
    if id == 279269 then return id, "Armor", "Cloth", "INVTYPE_CLOAK", 1, 4, 1 end
    if id == 555 or id == 200 then return id, "Recipe", "Tailoring", "", 1, 9, 2 end
    return nil
  end }
WorldMapFrame = newObject("WorldMapFrame")
WorldMapFrame.shown = false
WorldMapFrame.ScrollContainer = { GetCanvasScale = function() return 1 end }
WorldMapFrame.canvas = newObject("Canvas")
WorldMapFrame.GetCanvas = function(self) return self.canvas end
WorldMapFrame.GetMapID = function(self) return self.mapId end
WorldMapFrame.SetMapID = function(self, m) self.mapId = m end
ToggleWorldMap = function() WorldMapFrame.shown = true end

local ns = {}
for line in io.lines("ForeverItemsFinder/ForeverItemsFinder_Forever.toc") do
  local path = line:match("^([%w_\\]+%.lua)%s*$")
  if path then
    path = path:gsub("\\", "/")
    if path == "Data/Items.lua" then path = "../tests/fixtures/Items.lua" end
    if path == "Data/Sources.lua" then path = "../tests/fixtures/Sources.lua" end
    if path == "Data/Recipes.lua" then path = "../tests/fixtures/Recipes.lua" end
    if not path:find("^Libs/") then assert(loadfile("ForeverItemsFinder/" .. path))("ForeverItemsFinder", ns) end
  end
end
for _, f in ipairs(allFrames) do
  if f.scripts.OnEvent then
    f.scripts.OnEvent(f, "ADDON_LOADED", "ForeverItemsFinder")
    f.scripts.OnEvent(f, "PLAYER_LOGIN")
  end
end

local n = 0
local function check(cond, msg) n = n + 1; assert(cond, msg) end

-- chat like the game's: inserting a link fails while no chat box is open
local chatOpen, chat, opened = false, {}, 0
ChatFrameUtil = {
  InsertLink = function(link) if not chatOpen then return false end chat[#chat + 1] = link return true end,
  OpenChat = function(text) assert(text == nil, "an unsent message must stay"); chatOpen = true; opened = opened + 1 end,
}
local loaded = setmetatable({ [777] = false, [4243] = false }, { __index = function() return true end })
C_Item.GetItemInfo = function(id) if loaded[id] then return "item" .. id, "link:" .. id end end
C_Spell = { GetSpellLink = function(id) return "spell:" .. id end }

local function shiftClick(frame, expected, what)
  chatOpen, chat, opened = false, {}, 0
  IsShiftKeyDown = function() return true end
  frame.scripts.OnClick(frame, "LeftButton")
  IsShiftKeyDown = function() return false end
  check(#chat == 1 and chat[1] == expected, what .. ": " .. tostring(chat[1]))
  check(opened == 1, what .. " opens the chat")
end
local function detailLine(d, text)
  for _, l in ipairs(d.pool) do
    if l.shown and (rawget(l.text, "text") or ""):find(text, 1, true) then return l end
  end
  error("no detail line " .. text)
end

-- an open chat box is used as it is
chatOpen = true
check(ns.ItemUI.InsertLink("x") and chat[1] == "x" and opened == 0, "open chat box is reused")

-- Search, its detail panel, and a non-gear item
SlashCmdList.FOREVERITEMSFINDER("hood")
local row = ns.SearchTab.list.rows[1]
shiftClick(row, "link:" .. row.entry.id, "search row")
row.scripts.OnClick(row, "LeftButton")
local detailIcon
for _, f in ipairs(allFrames) do
  if rawget(f, "border") and rawget(f, "tex") and f.scripts.OnClick then detailIcon = f end
end
shiftClick(detailIcon, "link:" .. row.entry.id, "detail icon")
ns.OtherItems[4242] = { n = "Test Potion", q = 1, il = 5, rl = 5, c = 0, sc = 1 }
ns.ItemKnown = nil
SlashCmdList.FOREVERITEMSFINDER("test potion")
check(row.entry and row.entry.id == 4242, "potion found")
shiftClick(row, "link:4242", "consumable row")

-- Best gear
ns.ShowTab("best")
local best = ns.BestTab.list
local bestRow
for _, r in ipairs(best.rows) do if not bestRow and r.shown and r.entry and not r.entry.header then bestRow = r end end
check(bestRow, "best gear has an item row")
shiftClick(bestRow, "link:" .. bestRow.entry.id, "best gear row")

-- Recipes: crafted item, recipe item, spell; the list row does not change the selection
ns.ShowTab("recipes")
local T, M = ns.RecipesTab, ns.MaterialsTab
T.Open(3001)
local rrow
for _, r in ipairs(T.list.rows) do if r.shown and r.key == 502 then rrow = r end end
shiftClick(rrow, "link:" .. ns.RecipeDB.Get(502).c, "recipe row")
check(T.selected == 3001, "Shift-click keeps the selection")
shiftClick(T.detail.icon, "link:" .. ns.RecipeDB.Get(3001).c, "recipe icon")
shiftClick(detailLine(T.detail, "Bolt of Silk"), "link:300", "reagent line")
T.Select(502)
shiftClick(detailLine(T.detail, "Pattern: Sash"), "link:200", "recipe item line")
check(not ns.RecipeDB.Get(7000).c, "7000 is an enchant")
T.Select(7000)
shiftClick(T.detail.icon, "spell:7000", "enchant without an item")

-- Materials
M.Open(301)
local mrow
for _, r in ipairs(M.list.rows) do if r.shown and r.key == 300 then mrow = r end end
shiftClick(mrow, "link:300", "material row")
local used
for _, l in ipairs(M.detail.pool) do if l.shown and l.onClick then used = used or l end end
shiftClick(used, "link:300", "used-in line")

-- tracker and sources window
ns.Tracker.Track(300)
ns.Tracker.Track(ns.Tracker.RecipeId(3001))
ns.Tracker.Refresh()
local seen = 0
for _, f in ipairs(allFrames) do
  local id = rawget(f, "itemId")
  if rawget(f, "sub") and rawget(f, "title") and f.shown and id then
    seen = seen + 1
    shiftClick(f, "link:" .. (id == 300 and 300 or ns.RecipeDB.Get(3001).c), "tracker line")
  end
end
check(seen == 2, "two tracker lines: " .. seen)
ns.ShowSourcesWindow(301)
for _, f in ipairs(allFrames) do
  if f.name == "ForeverItemsFinderSources" then shiftClick(f.itemButton, "link:301", "sources window") end
end

-- an item the client has not loaded: linked once, when it arrives or after the timeout
local arrive, timeout
Item = { CreateFromItemID = function(_, id)
  return { ContinueOnItemLoad = function(_, fn) arrive = function() loaded[id] = true; fn() end end }
end }
C_Timer.After = function(_, fn) timeout = fn end
chatOpen, chat = false, {}
ns.ItemUI.LinkItem(777)
check(#chat == 0, "waits for the item")
arrive()
timeout()
check(#chat == 1 and chat[1] == "link:777", "linked once when it arrives")
ns.ItemUI.LinkItem(4243, { n = "Slow Item", q = 2 })
timeout()
check(#chat == 2 and chat[2]:find("item:4243", 1, true) and chat[2]:find("[Slow Item]", 1, true), "own link after the timeout")
print(n .. "/" .. n .. " link checks passed")
