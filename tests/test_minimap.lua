-- Minimap button and options panel against a stub WoW API, with and without
-- LibDataBroker/LibDBIcon. Run: lua5.1 tests/test_minimap.lua   (from the repo root)
local function newObject(kind)
  local o = { kind = kind, shown = true, scripts = {}, points = {} }
  return setmetatable(o, { __index = function(t, k)
    if not k:match("^%u") then return nil end
    if k == "SetScript" then return function(self, ev, fn) self.scripts[ev] = fn end end
    if k == "GetScript" then return function(self, ev) return self.scripts[ev] end end
    if k == "RegisterEvent" then return function() end end
    if k == "SetText" then return function(self, v) self.text = v end end
    if k == "SetChecked" then return function(self, v) self.checked = v end end
    if k == "GetChecked" then return function(self) return rawget(self, "checked") end end
    if k == "Show" then return function(self) self.shown = true end end
    if k == "Hide" then return function(self) self.shown = false end end
    if k == "SetShown" then return function(self, v) self.shown = v and true or false end end
    if k == "IsShown" then return function(self) return self.shown end end
    if k == "SetPoint" then return function(self, ...) self.points[#self.points + 1] = { ... } end end
    if k == "ClearAllPoints" then return function(self) self.points = {} end end
    if k == "GetWidth" then return function() return 140 end end
    if k == "GetCenter" then return function() return 100, 100 end end
    if k == "GetEffectiveScale" then return function() return 1 end end
    if k == "AddLine" then return function(self, s) self.lines = self.lines or {}; self.lines[#self.lines + 1] = s end end
    if k == "CreateFontString" or k == "CreateTexture" then return function() return newObject(k) end end
    return function() end
  end })
end

local function setup(withLibs)
  local frames = {}
  CreateFrame = function(kind, name, parent, template)
    local f = newObject(kind); f.name = name; f.template = template
    frames[#frames + 1] = f
    return f
  end
  Minimap, GameTooltip, SlashCmdList = newObject("Minimap"), newObject("Tooltip"), {}
  GetCursorPosition = function() return 100, 200 end -- straight above the minimap centre
  ForeverItemsFinderDB = nil
  local opened
  Settings = {
    RegisterCanvasLayoutCategory = function(panel, name) return { ID = name, GetID = function(s) return s.ID end } end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function(id) opened = id end,
  }
  local lib = { registered = {}, shown = {} }
  if withLibs then
    local ldb = { objs = {} }
    function ldb:NewDataObject(name, obj) self.objs[name] = obj; return obj end
    function ldb:GetDataObjectByName(name) return self.objs[name] end
    function lib:Register(name, obj, db) self.registered[name] = { obj = obj, db = db }; self.shown[name] = not db.hide end
    function lib:Show(name) self.shown[name] = true end
    function lib:Hide(name) self.shown[name] = false end
    function lib:Lock(name) self.registered[name].db.lock = true end
    function lib:Unlock(name) self.registered[name].db.lock = false end
    function lib:Refresh(name) self.refreshed = (self.refreshed or 0) + 1 end
    LibStub = function(major) return ({ ["LibDataBroker-1.1"] = ldb, ["LibDBIcon-1.0"] = lib })[major] end
  else
    LibStub = nil
  end

  local ns = { trim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end }
  local toggled = 0
  ns.Toggle = function() toggled = toggled + 1 end
  local searched
  SlashCmdList.FOREVERITEMSFINDER = function(msg) searched = msg end
  assert(loadfile("ForeverItemsFinder/Minimap.lua"))("ForeverItemsFinder", ns)
  assert(loadfile("ForeverItemsFinder/Options.lua"))("ForeverItemsFinder", ns)
  for _, f in ipairs(frames) do
    if f.scripts.OnEvent then f.scripts.OnEvent(f, "PLAYER_LOGIN") end
  end
  return {
    ns = ns, lib = lib, frames = frames,
    toggled = function() return toggled end,
    opened = function() return opened end,
    searched = function() return searched end,
  }
end

-- built-in button -------------------------------------------------------------
local t = setup(false)
local M = t.ns.Minimap
assert(M._Mode() == "builtin")
local b = M._Button()
assert(b and b.shown, "button shown by default")
assert(ForeverItemsFinderDB.minimap.minimapPos == 45, "default position is the top right")
b.scripts.OnClick(b, "LeftButton")
assert(t.toggled() == 1, "left click toggles the window")
b.scripts.OnClick(b, "RightButton")
assert(t.opened() == "Gearscout Forever", "right click opens the options")
b.scripts.OnEnter(b)
assert(GameTooltip.lines[1] == "Gearscout Forever")
b.scripts.OnDragStart(b)
assert(b.scripts.OnUpdate, "drag starts")
b.scripts.OnUpdate(b)
b.scripts.OnDragStop(b)
assert(not b.scripts.OnUpdate)
assert(math.abs(ForeverItemsFinderDB.minimap.minimapPos - 90) < 0.001, "dragged to the top")
local p = b.points[1]
assert(math.abs(p[4]) < 0.001 and p[5] > 70, "placed above the minimap")

M.SetLocked(true)
b.scripts.OnDragStart(b)
assert(not b.scripts.OnUpdate, "locked button does not drag")

SlashCmdList.FOREVERITEMSFINDER("minimap")
assert(not b.shown and ForeverItemsFinderDB.minimap.hide == true, "/fif minimap hides")
SlashCmdList.FOREVERITEMSFINDER("minimap")
assert(b.shown, "/fif minimap shows again")
SlashCmdList.FOREVERITEMSFINDER("minimap")
SlashCmdList.FOREVERITEMSFINDER("minimap reset")
assert(b.shown and ForeverItemsFinderDB.minimap.minimapPos == 45, "/fif minimap reset shows it at the default spot")
SlashCmdList.FOREVERITEMSFINDER("hood")
assert(t.searched() == "hood", "other commands still reach the search")

-- options checkboxes
local checks = {}
for _, f in ipairs(t.frames) do if f.template == "UICheckButtonTemplate" then checks[#checks + 1] = f end end
assert(#checks == 3)
t.ns.Options.Refresh()
assert(checks[1].checked == true and checks[2].checked == true and checks[3].checked == true)
checks[1].checked = false; checks[1].scripts.OnClick(checks[1])
assert(not b.shown, "unticking hides the button")
checks[3].checked = false; checks[3].scripts.OnClick(checks[3])
assert(ForeverItemsFinderDB.tooltipSources == false)

-- LibDataBroker + LibDBIcon ---------------------------------------------------
t = setup(true)
M = t.ns.Minimap
assert(M._Mode() == "lib" and not M._Button())
local reg = t.lib.registered.ForeverItemsFinder
assert(reg and reg.db == ForeverItemsFinderDB.minimap, "registered with the saved position table")
assert(reg.obj.type == "launcher" and reg.obj.icon == M.ICON)
reg.obj.OnClick(nil, "LeftButton")
assert(t.toggled() == 1)
reg.obj.OnClick(nil, "RightButton")
assert(t.opened())
local tt = newObject("Tooltip"); reg.obj.OnTooltipShow(tt)
assert(#tt.lines >= 3)
M.SetShown(false)
assert(t.lib.shown.ForeverItemsFinder == false)
M.SetShown(true)
assert(t.lib.shown.ForeverItemsFinder == true)
M.SetLocked(true)
assert(reg.db.lock == true)
M.SetShown(false)
M.ResetPosition()
assert(t.lib.shown.ForeverItemsFinder == true and reg.db.minimapPos == 45 and t.lib.refreshed == 1)

-- migration from the v1.0.0 default (200 degrees, left edge) ------------------
local function migrated(saved)
  local ns = {}
  ForeverItemsFinderDB = { minimap = saved }
  CreateFrame = function() return newObject("Frame") end
  LibStub = nil
  assert(loadfile("ForeverItemsFinder/Minimap.lua"))("ForeverItemsFinder", ns)
  return ns.Minimap.IsShown() and ForeverItemsFinderDB.minimap.minimapPos
end
assert(migrated({ minimapPos = 200 }) == 45, "old default moves to the top right")
assert(migrated({ minimapPos = 123 }) == 123, "a dragged position is kept")
assert(migrated({ minimapPos = 200, posV2 = true }) == 200, "dragged back to 200 after the move is kept")

print("minimap test OK")
