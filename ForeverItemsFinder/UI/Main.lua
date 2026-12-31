-- Main window: movable and resizable frame, bottom tabs, footer, saved settings, slash commands.
local addonName, ns = ...
local W = ns.W

local DEFAULT_W, DEFAULT_H = 940, 600
local MIN_W, MIN_H = 800, 480
local MAX_W, MAX_H = 1600, 1100

local frame
local tabs, panels = {}, {}

local function SavePosition()
  local point, _, relPoint, x, y = frame:GetPoint(1)
  ns.db.frame = { point = point, relPoint = relPoint, x = x, y = y, w = frame:GetWidth(), h = frame:GetHeight() }
end

local function RestorePosition()
  local f = ns.db.frame
  frame:ClearAllPoints()
  if f and f.point then
    frame:SetPoint(f.point, UIParent, f.relPoint or f.point, f.x or 0, f.y or 0)
    frame:SetSize(math.max(MIN_W, f.w or DEFAULT_W), math.max(MIN_H, f.h or DEFAULT_H))
  else
    frame:SetPoint("CENTER")
    frame:SetSize(DEFAULT_W, DEFAULT_H)
  end
end

local function TabButton(key, text, index)
  local b = W.Panel(frame, "Button", 0.95)
  b:SetSize(110, 26)
  b:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 10 + (index - 1) * 114, 3)
  b.text = W.Text(b, "GameFontNormal", text, "CENTER")
  b.text:SetPoint("CENTER", 0, -1)
  b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  b:SetScript("OnClick", function() ns.ShowTab(key) end)
  tabs[key] = b
end

function ns.ShowTab(name)
  if not panels[name] then name = "search" end
  ns.db.tab = name
  W.CloseMenus()
  ns.Detail.Close()
  for key, p in pairs(panels) do p:SetShown(key == name) end
  for key, b in pairs(tabs) do
    local active = key == name
    b.text:SetTextColor(active and 1 or 0.6, active and 0.82 or 0.6, active and 0 or 0.6)
    if b.SetBackdropBorderColor then
      b:SetBackdropBorderColor(active and 1 or 0.4, active and 0.82 or 0.4, active and 0 or 0.45, 1)
    end
  end
end

local function CreateMainFrame()
  frame = CreateFrame("Frame", "ForeverItemsFinderFrame", UIParent, "BasicFrameTemplateWithInset")
  frame:SetFrameStrata("HIGH")
  frame:SetToplevel(true)
  frame:SetMovable(true)
  frame:SetResizable(true)
  if frame.SetResizeBounds then frame:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H)
  elseif frame.SetMinResize then frame:SetMinResize(MIN_W, MIN_H); frame:SetMaxResize(MAX_W, MAX_H) end
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) W.CloseMenus(); self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePosition() end)
  frame:SetClampedToScreen(true)
  frame:Hide()
  table.insert(UISpecialFrames, frame:GetName())
  frame:SetScript("OnHide", function() W.CloseMenus() end)
  RestorePosition()

  local title = rawget(frame, "TitleText")
  if type(title) ~= "table" then
    title = W.Text(frame, "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
  end
  title:SetText("Gearscout Forever")

  -- resize grip
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -4, 4)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetScript("OnMouseDown", function() W.CloseMenus(); frame:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", function() frame:StopMovingOrSizing(); SavePosition() end)
  W.Tooltip(grip, "Drag to resize", { "/fif resetpos puts the window back in the middle." })

  local info = W.Text(frame, "GameFontDisableSmall")
  info:SetPoint("BOTTOMLEFT", 16, 12)
  local di = ns.DataInfo or {}
  info:SetText(string.format("%s items  /  %s  /  %s", di.count or 0, di.namespace or "no data", di.generated or "?"))

  ns.Detail.Init(frame)
  panels.search = ns.SearchTab.Create(frame)
  panels.best = ns.BestTab.Create(frame)
  if ns.RecipesTab and ns.RecipeDB then panels.recipes = ns.RecipesTab.Create(frame) end
  if ns.MaterialsTab and ns.RecipeDB then panels.materials = ns.MaterialsTab.Create(frame) end
  if ns.DisenchantTab and ns.Disenchant then panels.disenchant = ns.DisenchantTab.Create(frame) end
  ns.Detail.onClose = function()
    for _, t in ipairs({ ns.SearchTab, ns.BestTab, ns.DisenchantTab }) do
      if t.list and t.list.selected then t.list.selected = nil; t.list:Refresh() end
    end
  end
  TabButton("search", "Search", 1)
  TabButton("best", "Best gear", 2)
  if panels.recipes then TabButton("recipes", "Recipes", 3) end
  if panels.materials then TabButton("materials", "Materials", 4) end
  if panels.disenchant then TabButton("disenchant", "Disenchant", 5) end
end

local function Ensure()
  if frame then return end
  CreateMainFrame()
  if not ns.db.class then ns.BestTab.UsePlayer() else ns.BestTab.level:SetNumber(UnitLevel("player") or 60) end
  ns.ShowTab(ns.db.tab)
end

function ns.Toggle()
  Ensure()
  frame:SetShown(not frame:IsShown())
end

function ns.ShowMain()
  Ensure()
  frame:Show()
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
  if name ~= addonName then return end
  ForeverItemsFinderDB = ForeverItemsFinderDB or {}
  local db = ForeverItemsFinderDB
  if db.tab == nil then db.tab = "search" end
  if db.perSlot == nil then db.perSlot = 3 end
  db.filters = db.filters or ns.SearchTab.DefaultFilters()
  for k, v in pairs(ns.SearchTab.DefaultFilters()) do if db.filters[k] == nil then db.filters[k] = v end end
  db.usable = nil -- replaced by the class filter
  ns.db = db
  self:UnregisterEvent("ADDON_LOADED")
end)

SLASH_FOREVERITEMSFINDER1 = "/fif"
SLASH_FOREVERITEMSFINDER2 = "/itemfinder"
SLASH_FOREVERITEMSFINDER3 = "/gearscout"
SlashCmdList.FOREVERITEMSFINDER = function(msg)
  msg = ns.trim(msg or "")
  if msg == "" then return ns.Toggle() end
  local cmd, rest = string.match(msg, "^(%S+)%s*(.*)$")
  if cmd and (string.lower(cmd) == "recipes" or string.lower(cmd) == "recipe") then
    Ensure()
    frame:Show()
    ns.ShowTab("recipes")
    if rest ~= "" and ns.RecipesTab and ns.RecipesTab.Search then ns.RecipesTab.Search(rest) end
    return
  end
  if cmd and (string.lower(cmd) == "mats" or string.lower(cmd) == "materials") then
    Ensure()
    frame:Show()
    ns.ShowTab("materials")
    if rest ~= "" and ns.MaterialsTab and ns.MaterialsTab.Search then ns.MaterialsTab.Search(rest) end
    return
  end
  if cmd and (string.lower(cmd) == "de" or string.lower(cmd) == "disenchant") and rest == "" then
    Ensure()
    frame:Show()
    ns.ShowTab("disenchant")
    return
  end
  if msg == "resetpos" then
    ns.db.frame = nil
    if frame then RestorePosition() end
    return
  end
  Ensure()
  frame:Show()
  ns.ShowTab("search")
  ns.SearchTab.SetText(msg)
end
