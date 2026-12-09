-- Minimap button. Left click opens the window, right click opens the options,
-- drag moves it around the minimap. Uses LibDataBroker + LibDBIcon when they are
-- embedded (the CurseForge package ships them in Libs\), otherwise a small built-in
-- button that behaves the same, so a plain git checkout works too.
local addonName, ns = ...

local M = {}
ns.Minimap = M

M.ICON = "Interface\\AddOns\\" .. addonName .. "\\Media\\Icon"
M.TITLE = "Gearscout Forever"

local LDB_NAME = "ForeverItemsFinder"
local DEFAULT_POS = 45      -- degrees, top right of the minimap
local OLD_DEFAULT_POS = 200 -- v1.0.0 default

local function db()
  ForeverItemsFinderDB = ForeverItemsFinderDB or {}
  local d = ForeverItemsFinderDB
  -- LibDBIcon's format: { hide = bool, minimapPos = degrees, lock = bool }
  d.minimap = d.minimap or {}
  local m = d.minimap
  -- v1.0.0 put the button at 200 degrees (left edge), where other minimap
  -- elements can cover it. Move it once to the top right; a position the
  -- player dragged to themselves is kept.
  if not m.posV2 then
    if m.minimapPos == nil or m.minimapPos == OLD_DEFAULT_POS then m.minimapPos = DEFAULT_POS end
    m.posV2 = true
  end
  if m.minimapPos == nil then m.minimapPos = DEFAULT_POS end
  return m
end

local function libs()
  local stub = _G.LibStub
  if not stub then return end
  local ldb = stub("LibDataBroker-1.1", true)
  local icon = stub("LibDBIcon-1.0", true)
  if ldb and icon then return ldb, icon end
end

function M.OnClick(mouseButton)
  if mouseButton == "RightButton" then
    if ns.Options then ns.Options.Open() end
  elseif ns.Toggle then
    ns.Toggle()
  end
end

function M.FillTooltip(tt)
  tt:AddLine(M.TITLE)
  tt:AddLine("|cffffffffLeft click:|r open / close the window", 0.8, 0.8, 0.8)
  tt:AddLine("|cffffffffRight click:|r options", 0.8, 0.8, 0.8)
  if not db().lock then tt:AddLine("|cffffffffDrag:|r move the button", 0.8, 0.8, 0.8) end
end

-------------------------------------------------------------------------------
-- built-in button (no libraries)
-------------------------------------------------------------------------------
local button

local function placeButton()
  if not button or not Minimap then return end
  local angle = math.rad(db().minimapPos or DEFAULT_POS)
  local x, y = math.cos(angle), math.sin(angle)
  local r = (Minimap:GetWidth() or 140) / 2 + 5
  local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
  if shape == "SQUARE" then
    -- push to the edge of the square: scale the unit vector so its larger component is 1
    local m = math.max(math.abs(x), math.abs(y))
    if m > 0 then x, y = x / m, y / m end
  end
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", x * r, y * r)
end

local function updateDrag(self)
  local mx, my = Minimap:GetCenter()
  local px, py = GetCursorPosition()
  local scale = Minimap:GetEffectiveScale()
  px, py = px / scale, py / scale
  db().minimapPos = math.deg(math.atan2(py - my, px - mx)) % 360
  placeButton()
end

local function createButton()
  if button or not Minimap then return button end
  local b = CreateFrame("Button", "ForeverItemsFinderMinimapButton", Minimap)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:SetSize(31, 31)
  b:RegisterForClicks("AnyUp")
  b:RegisterForDrag("LeftButton")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local overlay = b:CreateTexture(nil, "OVERLAY")
  overlay:SetSize(53, 53)
  overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  overlay:SetPoint("TOPLEFT")
  local background = b:CreateTexture(nil, "BACKGROUND")
  background:SetSize(20, 20)
  background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  background:SetPoint("TOPLEFT", 7, -5)
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetSize(17, 17)
  icon:SetTexture(M.ICON)
  icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
  icon:SetPoint("TOPLEFT", 7, -6)
  b.icon = icon

  b:SetScript("OnClick", function(_, mouseButton) M.OnClick(mouseButton) end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    M.FillTooltip(GameTooltip)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:SetScript("OnDragStart", function(self)
    if db().lock then return end
    self:SetScript("OnUpdate", updateDrag)
  end)
  b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  button = b
  placeButton()
  return b
end

-------------------------------------------------------------------------------
-- public
-------------------------------------------------------------------------------
local registered -- "lib" or "builtin"

function M.Init()
  if registered then return end
  local ldb, icon = libs()
  if ldb and icon then
    local obj = ldb:GetDataObjectByName(LDB_NAME) or ldb:NewDataObject(LDB_NAME, {
      type = "launcher",
      label = M.TITLE,
      icon = M.ICON,
      OnClick = function(_, mouseButton) M.OnClick(mouseButton) end,
      OnTooltipShow = function(tt) M.FillTooltip(tt) end,
    })
    icon:Register(LDB_NAME, obj, db())
    if icon.AddButtonToCompartment and not db().hide then pcall(icon.AddButtonToCompartment, icon, LDB_NAME) end
    registered = "lib"
  else
    createButton()
    registered = "builtin"
  end
  M.Refresh()
end

function M.Refresh()
  local d = db()
  if registered == "lib" then
    local _, icon = libs()
    if d.hide then icon:Hide(LDB_NAME) else icon:Show(LDB_NAME) end
    if icon.Lock then
      if d.lock then icon:Lock(LDB_NAME) else icon:Unlock(LDB_NAME) end
    end
  elseif button then
    button:SetShown(not d.hide)
    placeButton()
  end
end

function M.IsShown() return not db().hide end
function M.IsLocked() return db().lock and true or false end

function M.SetShown(show)
  db().hide = not show
  M.Refresh()
end

-- show the button again and put it back at the default spot (top right)
function M.ResetPosition()
  local d = db()
  d.hide = false
  d.minimapPos = DEFAULT_POS
  if registered == "lib" then
    local _, icon = libs()
    if icon.Refresh then icon:Refresh(LDB_NAME) end
  end
  M.Refresh()
end

function M.SetLocked(lock)
  db().lock = lock and true or false
  M.Refresh()
end

-- for tests
function M._Mode() return registered end
function M._Button() return button end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() M.Init() end)
