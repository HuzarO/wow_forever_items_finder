-- Loads every file of the TOC in order (with fixture data) against a stub WoW API and checks
-- that the item sources / tracking modules plug into the search UI. Run: lua5.1 tests/test_integration.lua
local texts = {}
local function newObject(kind)
  local o = { kind = kind, shown = true, scripts = {}, hooks = {} }
  return setmetatable(o, { __index = function(t, k)
    if not k:match("^%u") or k == "TitleText" or k == "Instructions" then return nil end -- fields, not methods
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
CreateFrame = function(kind, name)
  local f = newObject(kind); f.name = name; f.shown = true; allFrames[#allFrames + 1] = f; return f
end
UIParent, GameTooltip, UISpecialFrames, SlashCmdList = newObject("UIParent"), newObject("Tooltip"), {}, {}
UnitClass = function() return "Priest", "PRIEST", 5 end
UnitLevel = function() return 60 end
IsShiftKeyDown, IsControlKeyDown = function() return false end, function() return false end
C_Timer = { After = function(_, fn) fn() end }


IsAltKeyDown = function() return false end
ItemRefTooltip = newObject("Tooltip")
strsplit = function(sep, s) local t = {} for p in string.gmatch(s, "([^" .. sep .. "]+)") do t[#t + 1] = p end return unpack(t) end
hooksecurefunc = function(a, b, c) if type(a) == "string" then local o = _G[a]; _G[a] = function(...) o(...); b(...) end end end
HandleModifiedItemClick = function() end
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(self) return self.x, self.y end } end
Enum = { UIMapType = { Continent = 2, Zone = 3 } }
C_Map = {
  GetMapPosFromWorldPos = function(c, v, o) return o or 1429, CreateVector2D(0.4, 0.6) end,
  GetMapInfo = function(id) return { mapID = id, mapType = 3, name = "Elwynn Forest" } end,
  GetBestMapForUnit = function() return 1429 end,
  GetPlayerMapPosition = function() return CreateVector2D(0.5, 0.5) end,
}
C_Item = { GetItemCount = function() return 0 end, GetItemIconByID = function() return 1 end,
  GetItemNameByID = function(id) return "item" .. id end }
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
    if path == "Data/OtherItems.lua" then path = "../tests/fixtures/OtherItems.lua" end
    if path == "Data/Sources.lua" then path = "../tests/fixtures/Sources.lua" end
    -- Libs\ come from .pkgmeta externals and exist only in the packaged zip
    if not path:find("^Libs/") then assert(loadfile("ForeverItemsFinder/" .. path))("ForeverItemsFinder", ns) end
  end
end
for _, f in ipairs(allFrames) do
  if f.scripts.OnEvent then
    f.scripts.OnEvent(f, "ADDON_LOADED", "ForeverItemsFinder")
    f.scripts.OnEvent(f, "PLAYER_LOGIN")
  end
end

assert(#ns.UI.rowButtons == 2 and #ns.UI.menuActions == 2 and #ns.UI.detailSections == 1, "hooks registered")
SlashCmdList.FOREVERITEMSFINDER("hood")
local row = ns.SearchTab.list.rows[1]
assert(row.entry and row.entry.id == 90001, "search still works through the wrapped /fif")
row.scripts.OnClick(row, "LeftButton")          -- detail panel with the sources section
assert(ns.Detail.IsShown())
for _, b in ipairs(row.hookButtons) do if b.shown and b.scripts.OnClick then b.scripts.OnClick(b, "LeftButton") end end
assert(ns.IsTracked(90001), "track row button tracks the item")
assert(WorldMapFrame.shown and WorldMapFrame.mapId == 1429, "map row button opens the map")
SlashCmdList.FOREVERITEMSFINDER("untrack hood")
assert(not ns.IsTracked(90001))
SlashCmdList.FOREVERITEMSFINDER("where 90002")
local win
for _, f in ipairs(allFrames) do if f.name == "ForeverItemsFinderSources" then win = f end end
assert(win and win.shown, "sources window")
row.scripts.OnClick(row, "RightButton")
ns.UI.Refresh()
print("integration test OK")
