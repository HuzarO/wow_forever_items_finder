-- Small widget kit: skinned panels, buttons, dropdowns (single and multi select),
-- number boxes and a shared popup menu that closes on outside click, Escape,
-- or when the control that opened it disappears.
local _, ns = ...

local W = {}
ns.W = W

W.FONT = "GameFontHighlightSmall"
-- Inline arrow textures (the game font has no arrow glyphs).
W.UP = "|TInterface\\Buttons\\Arrow-Up-Up:12:12:0:-2|t"
W.DOWN = "|TInterface\\Buttons\\Arrow-Down-Up:12:12:0:2|t"
W.GOLD = { 1, 0.82, 0 }
W.BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8x8",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  edgeSize = 12,
  insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

--- Frame with a dark rounded backdrop. Falls back to a flat texture if backdrops are unavailable.
function W.Panel(parent, kind, alpha)
  local f = CreateFrame(kind or "Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  W.Skin(f, alpha)
  return f
end

function W.Skin(f, alpha)
  if f.SetBackdrop then
    f:SetBackdrop(W.BACKDROP)
    f:SetBackdropColor(0.06, 0.06, 0.08, alpha or 0.92)
    f:SetBackdropBorderColor(0.4, 0.4, 0.45, 1)
  else
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.06, 0.08, alpha or 0.92)
  end
end

function W.Text(parent, template, text, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or W.FONT)
  if text then fs:SetText(text) end
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

--- Small gold section caption with a thin line under it.
function W.Header(parent, text)
  local fs = W.Text(parent, "GameFontNormalSmall", text)
  local line = parent:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(1, 0.82, 0, 0.25)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -2)
  line:SetPoint("RIGHT", parent, "RIGHT", -6, 0)
  fs.line = line
  return fs
end

function W.Tooltip(widget, title, lines)
  widget:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(type(title) == "function" and title() or title)
    local list = lines
    if type(list) == "function" then list = list() end
    for _, l in ipairs(list or {}) do GameTooltip:AddLine(l, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

function W.Button(parent, text, width, onClick, height)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width or 90, height or 22)
  b:SetText(text)
  if onClick then b:SetScript("OnClick", onClick) end
  return b
end

--- Small square icon button (used for row actions, close, sort direction ...).
function W.IconButton(parent, texture, size, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size or 16, size or 16)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.icon:SetTexture(texture)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  if onClick then b:SetScript("OnClick", onClick) end
  return b
end

function W.Check(parent, label, onClick)
  local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  c:SetSize(22, 22)
  c.label = W.Text(parent, W.FONT, label)
  c.label:SetPoint("LEFT", c, "RIGHT", 1, 0)
  if onClick then c:SetScript("OnClick", onClick) end
  return c
end

--- Numeric input with grey placeholder text. onChange(numberOrNil) fires as the user types.
function W.NumberBox(parent, width, placeholder, onChange)
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetSize(width or 36, 20)
  e:SetAutoFocus(false)
  e:SetNumeric(true)
  e:SetMaxLetters(4)
  e:SetJustifyH("CENTER")
  e.ph = W.Text(e, "GameFontDisableSmall", placeholder, "CENTER")
  e.ph:SetPoint("CENTER")
  local function update(self) e.ph:SetShown((self:GetText() or "") == "") end
  e:SetScript("OnTextChanged", function(self, user)
    update(self)
    if user and onChange then onChange(tonumber(self:GetText() or "")) end
  end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnTabPressed", function(self) self:ClearFocus() end)
  function e:SetNumber(n) self:SetText(n and tostring(n) or ""); update(self) end
  return e
end

-------------------------------------------------------------------------------
-- shared popup menu
-------------------------------------------------------------------------------
local menu
local ROW_H = 18

local function inCombat() return InCombatLockdown and InCombatLockdown() end

function W.CloseMenus()
  if menu and menu:IsShown() then menu:Hide() end
end

local function mouseOver(f)
  return f and f.IsMouseOver and f:IsShown() and f:IsMouseOver()
end

local function CreateMenu()
  menu = W.Panel(UIParent, "Frame", 0.97)
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetClampedToScreen(true)
  menu:EnableMouse(true)
  menu:Hide()
  menu.rows = {}

  -- Close on a click anywhere else. GLOBAL_MOUSE_DOWN does not swallow the click;
  -- if a client lacks it, a full-screen click catcher behind the menu does the job.
  local ok = pcall(menu.RegisterEvent, menu, "GLOBAL_MOUSE_DOWN")
  if ok then
    menu:SetScript("OnEvent", function(self)
      if not self:IsShown() then return end
      if mouseOver(self) or mouseOver(self.anchor) then return end
      self:Hide()
    end)
  else
    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN")
    catcher:RegisterForClicks("AnyDown")
    catcher:SetScript("OnClick", function() menu:Hide() end)
    catcher:Hide()
    menu.catcher = catcher
  end

  -- Escape closes only the menu, not the whole window.
  menu:SetScript("OnKeyDown", function(self, key)
    if inCombat() then return end
    if key == "ESCAPE" then
      pcall(self.SetPropagateKeyboardInput, self, false)
      self:Hide()
    else
      pcall(self.SetPropagateKeyboardInput, self, true)
    end
  end)

  -- Close when the control that opened the menu is hidden (window closed, tab switched).
  menu:SetScript("OnUpdate", function(self)
    if self.anchor and not self.anchor:IsVisible() then self:Hide() end
  end)

  menu:SetScript("OnShow", function(self)
    if self.catcher then self.catcher:Show() end
    if not inCombat() then
      pcall(self.EnableKeyboard, self, true)
      pcall(self.SetPropagateKeyboardInput, self, true)
    end
  end)
  menu:SetScript("OnHide", function(self)
    if self.catcher then self.catcher:Hide() end
    if not inCombat() then pcall(self.EnableKeyboard, self, false) end
    local onClose = self.onClose
    self.anchor, self.onPick, self.onClose = nil, nil, nil
    if onClose then onClose() end
  end)
end

local function MenuRow(i)
  local b = menu.rows[i]
  if b then return b end
  b = CreateFrame("Button", nil, menu)
  b:SetHeight(ROW_H)
  b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  b.check = b:CreateTexture(nil, "ARTWORK")
  b.check:SetSize(14, 14)
  b.check:SetPoint("LEFT", 2, 0)
  b.text = W.Text(b, W.FONT)
  b.text:SetPoint("LEFT", b.check, "RIGHT", 3, 0)
  b.text:SetPoint("RIGHT", -2, 0)
  b.text:SetWordWrap(false)
  b:SetScript("OnClick", function(self)
    if self.disabled or self.isHeader then return end
    local opt, pick = self.option, menu.onPick
    if not menu.keepOpen then menu:Hide() end
    if pick then pick(opt.value, opt) end
  end)
  menu.rows[i] = b
  return b
end

--- Show a menu under anchor.
-- options: { {text=, value=, checked=bool, color="rrggbb", header=bool, disabled=bool, icon=} ... }
-- cfg: { multi=bool (keeps the menu open and shows check boxes), width=, perColumn=, onClose= }
function W.ShowMenu(anchor, options, onPick, cfg)
  cfg = cfg or {}
  if not menu then CreateMenu() end
  if menu:IsShown() and menu.anchor == anchor then menu:Hide(); return end
  menu:Hide()
  local perCol = cfg.perColumn or 18
  local colW = cfg.width or math.max(150, (anchor.GetWidth and anchor:GetWidth() or 150))
  local cols = math.max(1, math.ceil(#options / perCol))
  local rowsInCol = math.min(#options, perCol)
  menu:SetSize(cols * colW + 12, rowsInCol * ROW_H + 12)
  for i, opt in ipairs(options) do
    local b = MenuRow(i)
    local col, row = math.floor((i - 1) / perCol), (i - 1) % perCol
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 6 + col * colW, -6 - row * ROW_H)
    b:SetWidth(colW - 4)
    b.option, b.isHeader, b.disabled = opt, opt.header, opt.disabled
    local text = opt.text or tostring(opt.value)
    if opt.header then text = "|cffffd100" .. text .. "|r"
    elseif opt.disabled then text = "|cff808080" .. text .. "|r"
    elseif opt.color then text = "|cff" .. opt.color .. text .. "|r" end
    b.text:SetText(text)
    if opt.header then
      b.check:Hide()
    elseif cfg.multi then
      b.check:Show()
      b.check:SetTexture(opt.checked and "Interface\\Buttons\\UI-CheckBox-Check" or "Interface\\Buttons\\UI-CheckBox-Up")
    elseif opt.icon then
      b.check:Show()
      b.check:SetTexture(opt.icon)
    else
      b.check:SetShown(opt.checked and true or false)
      b.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    end
    if opt.header then b:UnlockHighlight() end
    b:Show()
  end
  for i = #options + 1, #menu.rows do menu.rows[i]:Hide() end
  menu.keepOpen = cfg.multi
  menu.onPick, menu.onClose = onPick, cfg.onClose
  menu.anchor = anchor
  menu:ClearAllPoints()
  menu:SetPoint(cfg.point or "TOPLEFT", anchor, cfg.relPoint or "BOTTOMLEFT", 0, -2)
  menu:Show()
end

--- Re-render an open multi-select menu in place (after a toggle).
function W.MenuIsOpenFor(anchor) return menu and menu:IsShown() and menu.anchor == anchor end

-------------------------------------------------------------------------------
-- dropdown button
-------------------------------------------------------------------------------
--- cfg: { options=function() return {...} end, get=function() return value | set end,
--   set=function(value | set) end, multi=bool, any="Any" (text of the "no filter" choice, nil = none),
--   width=, menuWidth=, perColumn= }
function W.Dropdown(parent, width, cfg)
  local d = W.Panel(parent, "Button", 0.9)
  d:SetSize(width, 22)
  d.text = W.Text(d, W.FONT)
  d.text:SetPoint("LEFT", 7, 0)
  d.text:SetPoint("RIGHT", -18, 0)
  d.text:SetWordWrap(false)
  d.arrow = d:CreateTexture(nil, "ARTWORK")
  d.arrow:SetSize(12, 12)
  d.arrow:SetPoint("RIGHT", -5, -1)
  d.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
  d:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  d.cfg = cfg

  local function summary()
    local v = cfg.get()
    local opts = cfg.options()
    if cfg.multi then
      local names, n = {}, 0
      for _, o in ipairs(opts) do
        if not o.header and v and v[o.value] then
          n = n + 1
          names[#names + 1] = o.color and ("|cff" .. o.color .. o.text .. "|r") or o.text
        end
      end
      if n == 0 then return "|cff999999" .. (cfg.any or "Any") .. "|r" end
      if n <= 2 then return table.concat(names, ", ") end
      return n .. " selected"
    end
    for _, o in ipairs(opts) do
      if not o.header and o.value == v then return o.color and ("|cff" .. o.color .. o.text .. "|r") or o.text end
    end
    return "|cff999999" .. (cfg.any or cfg.placeholder or "Choose") .. "|r"
  end

  function d:Refresh() self.text:SetText(summary()) end

  local function build()
    local v = cfg.get()
    local out = {}
    if cfg.any then
      local none = cfg.multi and not next(v or {}) or (not cfg.multi and v == nil)
      out[1] = { text = cfg.any, value = "__any", checked = none }
    end
    for _, o in ipairs(cfg.options()) do
      local c = {}
      for k, x in pairs(o) do c[k] = x end
      if cfg.multi then c.checked = v and v[o.value] and true or false else c.checked = (o.value == v) end
      out[#out + 1] = c
    end
    return out
  end

  local function open()
    W.ShowMenu(d, build(), function(value)
      if cfg.multi then
        local set = {}
        for k, x in pairs(cfg.get() or {}) do set[k] = x end
        if value == "__any" then set = {} elseif set[value] then set[value] = nil else set[value] = true end
        cfg.set(set)
        d:Refresh()
        W.CloseMenus()
        if next(set) ~= nil or value ~= "__any" then open() end
      else
        cfg.set(value ~= "__any" and value or nil)
        d:Refresh()
      end
    end, { multi = cfg.multi, width = cfg.menuWidth or width, perColumn = cfg.perColumn })
  end
  d:SetScript("OnClick", open)
  d:Refresh()
  return d
end
