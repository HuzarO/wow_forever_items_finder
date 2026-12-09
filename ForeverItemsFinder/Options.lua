-- Options panel (Game Menu > Options > AddOns > Gearscout Forever), also opened by
-- right-clicking the minimap button or with /fif options.
local addonName, ns = ...

local O = {}
ns.Options = O

local panel, category
local checks = {}

local function say(msg) print("|cff33ff99Gearscout Forever|r: " .. msg) end

local function addCheck(parent, anchor, label, tooltip, get, set)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(26, 26)
  if anchor then cb:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -6) else cb:SetPoint("TOPLEFT", 16, -56) end
  local text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  text:SetPoint("LEFT", cb, "RIGHT", 4, 1)
  text:SetText(label)
  cb.label = text
  cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
  cb:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(label, 1, 1, 1)
    GameTooltip:AddLine(tooltip, nil, nil, nil, true)
    GameTooltip:Show()
  end)
  cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  cb.get = get
  checks[#checks + 1] = cb
  return cb
end

function O.Refresh()
  for _, cb in ipairs(checks) do cb:SetChecked(cb.get()) end
end

local function build()
  if panel then return panel end
  panel = CreateFrame("Frame", "ForeverItemsFinderOptionsPanel")
  panel.name = ns.Minimap and ns.Minimap.TITLE or "Gearscout Forever"

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText(panel.name)
  local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
    or (GetAddOnMetadata and GetAddOnMetadata(addonName, "Version"))
  if version and version:find("^@") then version = "dev" end
  local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  sub:SetText((version and ("Version " .. version .. ".  ") or "") .. "Type /fif to open the window.")

  local c1 = addCheck(panel, nil, "Show minimap button",
    "Shows the Gearscout Forever button at the edge of the minimap. /fif minimap toggles it too.",
    function() return ns.Minimap.IsShown() end,
    function(v) ns.Minimap.SetShown(v) end)
  local c2 = addCheck(panel, c1, "Lock minimap button",
    "Stops the minimap button from being dragged.",
    function() return ns.Minimap.IsLocked() end,
    function(v) ns.Minimap.SetLocked(v) end)
  addCheck(panel, c2, "Show item sources in tooltips",
    "Adds where an item drops, who sells it and which quest gives it to item tooltips.",
    function() return not ForeverItemsFinderDB or ForeverItemsFinderDB.tooltipSources ~= false end,
    function(v) ForeverItemsFinderDB.tooltipSources = v end)

  local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  open:SetSize(160, 24)
  open:SetPoint("TOPLEFT", checks[#checks], "BOTTOMLEFT", 2, -16)
  open:SetText("Open item finder")
  open:SetScript("OnClick", function() if ns.Toggle then ns.Toggle() end end)

  panel:SetScript("OnShow", O.Refresh)

  if Settings and Settings.RegisterCanvasLayoutCategory then
    category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
  end
  return panel
end

function O.Open()
  build()
  O.Refresh()
  if Settings and Settings.OpenToCategory and category then
    Settings.OpenToCategory(category.GetID and category:GetID() or category.ID)
  elseif InterfaceOptionsFrame_OpenToCategory then
    -- called twice: the first call only scrolls the list on old clients
    InterfaceOptionsFrame_OpenToCategory(panel)
    InterfaceOptionsFrame_OpenToCategory(panel)
  end
end

-- extra slash commands: /fif options, /fif minimap
local function hookSlash()
  local orig = SlashCmdList and SlashCmdList.FOREVERITEMSFINDER
  if not orig then return end
  SlashCmdList.FOREVERITEMSFINDER = function(msg)
    local cmd = string.lower(ns.trim and ns.trim(msg or "") or (msg or ""))
    if cmd == "options" or cmd == "config" or cmd == "settings" then
      return O.Open()
    elseif cmd == "minimap reset" then
      ns.Minimap.ResetPosition()
      say("minimap button shown at the top right of the minimap")
      O.Refresh()
      return
    elseif cmd == "minimap" then
      ns.Minimap.SetShown(not ns.Minimap.IsShown())
      say("minimap button " .. (ns.Minimap.IsShown() and "shown" or "hidden"))
      O.Refresh()
      return
    end
    return orig(msg)
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  build()
  hookSlash()
end)
