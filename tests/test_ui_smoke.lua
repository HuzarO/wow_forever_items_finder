-- Loads the UI files against a stub WoW API and drives both tabs, the filters and
-- the dropdown menu, to catch runtime errors. Run: lua5.1 tests/test_ui_smoke.lua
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

local ns = {}
-- Item data comes from a small fixed fixture, not the generated real database.
local files = { "ForeverItemsFinder/Core.lua", "ForeverItemsFinder/UIHooks.lua", "tests/fixtures/Items.lua",
  "ForeverItemsFinder/Classes.lua", "ForeverItemsFinder/Search.lua" }
for _, f in ipairs(files) do assert(loadfile(f))("ForeverItemsFinder", ns) end
-- every UI file listed in the TOC, in TOC order
local loader
for line in io.lines("ForeverItemsFinder/ForeverItemsFinder_Forever.toc") do
  local path = line:match("^(UI\\[%w_]+%.lua)%s*$")
  if path then
    local before = #allFrames
    assert(loadfile("ForeverItemsFinder/" .. path:gsub("\\", "/")))("ForeverItemsFinder", ns)
    if #allFrames > before then loader = allFrames[#allFrames] end
  end
end
assert(ns.ShowTab and ns.SearchTab and ns.BestTab and ns.Detail, "all UI modules loaded")
loader.scripts.OnEvent(loader, "ADDON_LOADED", "ForeverItemsFinder")
assert(ForeverItemsFinderDB and ForeverItemsFinderDB.perSlot == 3 and ForeverItemsFinderDB.filters)

-- extension hooks registered before the UI is built
local clicked
ns.UI.AddRowButton({ key = "track", icon = 1, tooltip = "Track", onClick = function(id) clicked = id end })
ns.UI.AddMenuAction({ key = "sources", text = "Where to get it", onClick = function() end })
ns.UI.AddDetailSection({ key = "sources", title = "Where to get it", order = 50,
  create = function(parent) return CreateFrame("Frame", nil, parent) end,
  update = function() return 40 end })

local function sawText(t)
  for _, x in ipairs(texts) do if x == t then return true end end
  return false
end
local function button(label)
  for _, f in ipairs(allFrames) do
    local t = rawget(f, "text")
    if t == label or (type(t) == "table" and rawget(t, "text") == label) then return f end
  end
end

-- text syntax still works
SlashCmdList.FOREVERITEMSFINDER("shadow>=25")
assert(sawText("|cffffffff4|r items"), "search should report 4 items")
assert(ns.SearchTab.list.entries[1].id == 90003)

-- filters from the panel (set through the stored filter table, as the controls do)
local f = ForeverItemsFinderDB.filters
f.text = ""
f.slots = { Head = true }
f.armor = { cloth = true }
ns.SearchTab.Run()
assert(#ns.SearchTab.list.entries == 3, "head + cloth = 3 items")
f.classId, f.specIndex = 5, 3
ns.SearchTab.Run()
assert(ns.SearchTab.lastQuery.sortUsed == "score", "spec sorts by score")
f.stats = { { key = "spell_damage_shadow", min = 30 } }
ns.SearchTab.Run()
assert(#ns.SearchTab.list.entries == 1)

-- the reset button clears everything
texts = {}
button("Reset (5)").scripts.OnClick()
assert(next(ForeverItemsFinderDB.filters.slots) == nil and #ForeverItemsFinderDB.filters.stats == 0)
assert(#ns.SearchTab.list.entries == 0)

-- adding a stat through the "+ Add stat filter" menu refreshes the results
local menuFrame
for _, fr in ipairs(allFrames) do if rawget(fr, "rows") and fr.scripts.OnKeyDown then menuFrame = fr end end
local addBtn = button("+ Add stat filter")
addBtn.scripts.OnClick(addBtn)
for _, fr in ipairs(allFrames) do if rawget(fr, "rows") and fr.scripts.OnKeyDown then menuFrame = fr end end
local mpRow
for _, r in ipairs(menuFrame.rows) do if r.option and r.option.value == "mp5" then mpRow = r end end
assert(mpRow, "mp5 in the stat menu")
mpRow.scripts.OnClick(mpRow)
assert(#ForeverItemsFinderDB.filters.stats == 1, "stat added")
assert(#ns.SearchTab.list.entries == 1 and ns.SearchTab.list.entries[1].id == 90010, "results refreshed after adding a stat")
button("Reset (1)").scripts.OnClick()

-- clicking a row opens the detail panel, row hook buttons call back
SlashCmdList.FOREVERITEMSFINDER("hood")
local row = ns.SearchTab.list.rows[1]
assert(row.entry and row.entry.id == 90001)
row.scripts.OnClick(row, "LeftButton")
assert(ns.Detail.IsShown(), "detail panel shown")
row.hookButtons[1].scripts.OnClick(row.hookButtons[1], "LeftButton")
assert(clicked == 90001, "row hook button got the item id")
row.scripts.OnClick(row, "RightButton") -- context menu

-- dropdown menu: opens, closes when its anchor is hidden or when the window closes
local menuOwner = ns.SearchTab.sortDrop
menuOwner.scripts.OnClick(menuOwner)
local menu
for _, fr in ipairs(allFrames) do if rawget(fr, "rows") and fr.scripts.OnKeyDown then menu = fr end end
assert(menu and menu.shown, "menu open")
ForeverItemsFinderFrame = nil
SlashCmdList.FOREVERITEMSFINDER("") -- toggle closed
assert(not menu.shown, "menu closes with the window")
SlashCmdList.FOREVERITEMSFINDER("") -- toggle open
menuOwner.scripts.OnClick(menuOwner)
assert(menu.shown)
menu.scripts.OnKeyDown(menu, "ESCAPE")
assert(not menu.shown, "escape closes the menu")

-- best gear tab for the stub player (priest 60), spec 3 (Shadow)
ForeverItemsFinderDB.spec = 3
texts = {}
button("Best gear").scripts.OnClick()
assert(sawText("Shadow"), "spec shown")
local sawHead = false
for _, e in ipairs(ns.BestTab.list.entries) do if e.header == "Head" then sawHead = true end end
assert(sawHead, "best gear should list a Head group for Shadow priest")
button("My character").scripts.OnClick()
button("Search").scripts.OnClick()
ns.UI.Refresh()
print("UI smoke test OK")
