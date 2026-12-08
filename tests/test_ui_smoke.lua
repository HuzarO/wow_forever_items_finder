-- Loads UI.lua against a stub WoW API and drives both tabs, to catch runtime errors.
-- Run: lua5.1 tests/test_ui_smoke.lua
local texts = {}
local function newObject(kind)
  local o = { kind = kind, shown = true, scripts = {} }
  return setmetatable(o, { __index = function(t, k)
    if k == "SetScript" then return function(self, ev, fn) self.scripts[ev] = fn end end
    if k == "GetScript" then return function(self, ev) return self.scripts[ev] end end
    if k == "SetText" then return function(self, v) self.text = v; texts[#texts + 1] = v end end
    if k == "GetText" then return function(self) return rawget(self, "text") end end
    if k == "SetChecked" then return function(self, v) self.checked = v end end
    if k == "GetChecked" then return function(self) return rawget(self, "checked") end end
    if k == "Show" then return function(self) self.shown = true end end
    if k == "Hide" then return function(self) self.shown = false; if self.scripts.OnHide then self.scripts.OnHide(self) end end end
    if k == "SetShown" then return function(self, v) self.shown = v and true or false end end
    if k == "IsShown" then return function(self) return self.shown end end
    if k == "GetName" then return function(self) return rawget(self, "name") end end
    if k == "CreateFontString" or k == "CreateTexture" then return function() return newObject(k) end end
    return function() end
  end })
end
local allFrames = {}
CreateFrame = function(kind, name) local f = newObject(kind); f.name = name; allFrames[#allFrames + 1] = f; return f end
UIParent, GameTooltip, UISpecialFrames, SlashCmdList = newObject("UIParent"), newObject("Tooltip"), {}, {}
UnitClass = function() return "Priest", "PRIEST", 5 end
UnitLevel = function() return 60 end
IsShiftKeyDown, IsControlKeyDown = function() return false end, function() return false end
C_Timer = { After = function(_, fn) fn() end }

local ns = {}
-- Item data comes from a small fixed fixture, not the generated real database.
for _, f in ipairs({ "ForeverItemsFinder/Core.lua", "tests/fixtures/Items.lua",
                     "ForeverItemsFinder/Classes.lua", "ForeverItemsFinder/Search.lua" }) do
  assert(loadfile(f))("ForeverItemsFinder", ns)
end
-- Capture the ADDON_LOADED loader frame (the last frame UI.lua creates at load time).
local loader
local origCreate = CreateFrame
CreateFrame = function(...) local f = origCreate(...); loader = f; return f end
assert(loadfile("ForeverItemsFinder/UI.lua"))("ForeverItemsFinder", ns)
CreateFrame = origCreate
loader.scripts.OnEvent(loader, "ADDON_LOADED", "ForeverItemsFinder")
assert(ForeverItemsFinderDB and ForeverItemsFinderDB.perSlot == 3)

SlashCmdList.FOREVERITEMSFINDER("shadow>=25")
local found = false
for _, t in ipairs(texts) do if t == "4 items" then found = true end end
assert(found, "search status should report 4 items")
SlashCmdList.FOREVERITEMSFINDER("") -- toggle closed
SlashCmdList.FOREVERITEMSFINDER("") -- toggle open
-- best gear tab for the stub player (priest 60): click the tab, then pick spec 3 (Shadow)
local function button(label)
  for _, f in ipairs(allFrames) do if rawget(f, "text") == label then return f end end
end
ForeverItemsFinderDB.spec = 3
texts = {}
button("Best gear").scripts.OnClick()
local sawHead, sawSpec = false, false
for _, t in ipairs(texts) do
  if t == "|cffffd100Head|r" then sawHead = true end
  if t == "Shadow" then sawSpec = true end
end
assert(sawHead and sawSpec, "best gear should list a Head group for Shadow priest")
button("My character").scripts.OnClick()
button("Search").scripts.OnClick()
print("UI smoke test OK")
