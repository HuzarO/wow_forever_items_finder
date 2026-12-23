-- Item detail panel, docked to the right edge of the main window.
-- Shows stats, weapon damage, effects, spec score, quick actions, and sections
-- registered by other modules with ns.UI.AddDetailSection.
local _, ns = ...
local W, IU = ns.W, ns.ItemUI

local D = {}
ns.Detail = D

local WIDTH = 290
local panel

local STAT_ORDER = {
  "strength", "agility", "stamina", "intellect", "spirit",
  "attack_power", "ranged_attack_power", "feral_attack_power", "hit", "crit",
  "spell_power", "spell_damage", "healing", "spell_damage_shadow", "spell_damage_fire", "spell_damage_frost",
  "spell_damage_arcane", "spell_damage_nature", "spell_damage_holy", "spell_hit", "spell_crit", "mp5", "hp5",
  "defense", "dodge", "parry", "block", "block_value",
}

local function statLines(item)
  local s, seen, lines = item.s or {}, {}, {}
  local function add(key)
    local v = s[key]
    if v and v ~= 0 and key ~= "armor" and key ~= "dps" then
      seen[key] = true
      lines[#lines + 1] = string.format("|cff1eff00+%s %s|r", tostring(v), IU.StatLabel(key))
    end
  end
  for _, key in ipairs(STAT_ORDER) do add(key) end
  local rest = {}
  for key in pairs(s) do if not seen[key] then rest[#rest + 1] = key end end
  table.sort(rest)
  for _, key in ipairs(rest) do add(key) end
  return lines
end

local function classLine(item)
  if not item.cl then return nil end
  local names = {}
  for _, c in ipairs(item.cl) do names[#names + 1] = ns.Classes[c] and ns.Classes[c].name or tostring(c) end
  return "Classes: " .. table.concat(names, ", ")
end

local function BuildText(entry)
  local item, out = entry.item, {}
  local function add(l) if l then out[#out + 1] = l end end
  add("|cffccccccItem level " .. (item.il or 0) .. "   /   Requires level " .. (item.rl or 0) .. "|r")
  local q = ns.QUALITY_NAMES[item.q or 1] or "?"
  add("|cff" .. IU.Color(item) .. q:sub(1, 1):upper() .. q:sub(2) .. "|r   " .. IU.SlotText(item))
  add(classLine(item))
  add(" ")
  local s = item.s or {}
  if s.armor and s.armor > 0 then add(s.armor .. " Armor") end
  if item.w then
    add(string.format("%d - %d Damage   Speed %.2f", item.w.min or 0, item.w.max or 0, item.w.speed or 0))
    if s.dps then add(string.format("(%.1f damage per second)", s.dps)) end
  end
  for _, l in ipairs(statLines(item)) do add(l) end
  if item.fx then
    add(" ")
    for _, l in ipairs(item.fx) do add("|cff1eff00" .. l .. "|r") end
  end
  if not item.sl then
    -- non-gear: what it does comes from the game's own tooltip
    local use, flavor = item.use, nil
    if ns.ItemCache and ns.ItemCache.UseText then
      local ok, u, f = pcall(ns.ItemCache.UseText, entry.id)
      if ok then use, flavor = u or use, f end
    end
    if item.qs then add("|cffffd100This item begins a quest|r") end
    if use then add("|cff1eff00" .. use .. "|r") end
    if flavor then add("|cffffd100" .. flavor .. "|r") end
  end
  if entry.score then
    add(" ")
    add(string.format("|cffffd100Spec score: %.1f|r", entry.score))
  end
  return table.concat(out, "\n")
end

local function Create(main)
  panel = W.Panel(main, "Frame", 0.96)
  panel:SetWidth(WIDTH)
  panel:SetPoint("TOPLEFT", main, "TOPRIGHT", -2, 0)
  panel:SetPoint("BOTTOMLEFT", main, "BOTTOMRIGHT", -2, 0)
  panel:EnableMouse(true)
  panel:Hide()

  local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 0, 0)
  close:SetScript("OnClick", function() D.Close() end)

  -- header: icon + name, the icon shows the real tooltip
  local icon = CreateFrame("Button", nil, panel)
  icon:SetSize(40, 40)
  icon:SetPoint("TOPLEFT", 12, -12)
  icon.tex = icon:CreateTexture(nil, "ARTWORK")
  icon.tex:SetAllPoints()
  icon.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  icon.border = icon:CreateTexture(nil, "OVERLAY")
  icon.border:SetPoint("TOPLEFT", -2, 2)
  icon.border:SetPoint("BOTTOMRIGHT", 2, -2)
  icon.border:SetTexture("Interface\\Common\\WhiteIconFrame")
  icon:SetScript("OnEnter", function(self) if panel.entry then IU.ShowTooltip(self, panel.entry.id) end end)
  icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
  icon:SetScript("OnClick", function()
    if panel.entry and IsShiftKeyDown() then IU.LinkItem(panel.entry.id, panel.entry.item) end
  end)
  panel.icon = icon

  panel.name = W.Text(panel, "GameFontNormalLarge")
  panel.name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
  panel.name:SetPoint("RIGHT", panel, "RIGHT", -28, 0)
  panel.name:SetWordWrap(true)
  panel.idText = W.Text(panel, "GameFontDisableSmall")
  panel.idText:SetPoint("TOPLEFT", panel.name, "BOTTOMLEFT", 0, -3)

  -- actions
  local link = W.Button(panel, "Link", 80, function() IU.LinkItem(panel.entry.id, panel.entry.item) end)
  link:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", -2, -10)
  W.Tooltip(link, "Put the item link in the chat box")
  local preview = W.Button(panel, "Preview", 80, function() IU.Preview(panel.entry.id, panel.entry.item) end)
  preview:SetPoint("LEFT", link, "RIGHT", 4, 0)
  W.Tooltip(preview, "Show the item in the dressing room")
  local more = W.Button(panel, "More...", 80, function(self) IU.ShowItemMenu(self, panel.entry.id, panel.entry.item) end)
  more:SetPoint("LEFT", preview, "RIGHT", 4, 0)

  -- scrollable body
  local scroll = CreateFrame("ScrollFrame", nil, panel)
  scroll:SetPoint("TOPLEFT", link, "BOTTOMLEFT", 2, -10)
  scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 10)
  local body = CreateFrame("Frame", nil, scroll)
  body:SetSize(WIDTH - 26, 10)
  scroll:SetScrollChild(body)
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, delta)
    local max = math.max(0, (body:GetHeight() or 0) - (self:GetHeight() or 0))
    self:SetVerticalScroll(math.min(max, math.max(0, (self:GetVerticalScroll() or 0) - delta * 30)))
  end)
  panel.scroll, panel.body = scroll, body

  panel.info = W.Text(body, "GameFontHighlightSmall")
  panel.info:SetPoint("TOPLEFT", 0, 0)
  panel.info:SetWidth(WIDTH - 30)
  panel.info:SetSpacing(2)
  panel.sections = {}

  table.insert(ns.UI.refreshers, function() if panel:IsShown() and panel.entry then D.Show(panel.entry) end end)
end

local function LayoutSections(entry)
  local y = -(panel.info:GetStringHeight() or 0) - 14
  for _, def in ipairs(ns.UI.detailSections) do
    local s = panel.sections[def.key]
    if not s then
      s = CreateFrame("Frame", nil, panel.body)
      s:SetWidth(WIDTH - 30)
      s.title = W.Header(s, def.title or def.key)
      s.title:SetPoint("TOPLEFT", 0, 0)
      local ok, content = pcall(def.create, s)
      if ok and content then
        content:SetParent(s)
        content:ClearAllPoints()
        content:SetPoint("TOPLEFT", 0, -18)
        content:SetPoint("RIGHT", s, "RIGHT", 0, 0)
      end
      s.content = ok and content or nil
      panel.sections[def.key] = s
    end
    local h = 0
    if s.content and def.update then
      local ok, res = pcall(def.update, s.content, entry.id, entry.item)
      h = ok and tonumber(res) or 0
    end
    if h > 0 then
      s:ClearAllPoints()
      s:SetPoint("TOPLEFT", panel.body, "TOPLEFT", 0, y)
      s:SetHeight(h + 18)
      s.content:SetHeight(h)
      s:Show()
      y = y - h - 30
    else
      s:Hide()
    end
  end
  panel.body:SetHeight(-y)
end

function D.Init(main) if not panel then Create(main) end end

function D.Show(entry)
  if not panel or not entry then return end
  panel.entry = entry
  local item = entry.item
  panel.icon.tex:SetTexture(IU.Icon(entry.id))
  local hex = IU.Color(item)
  panel.icon.border:SetVertexColor(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255,
    tonumber(hex:sub(5, 6), 16) / 255)
  panel.name:SetText(IU.ColorName(item))
  panel.idText:SetText("Item ID " .. entry.id)
  panel.info:SetText(BuildText(entry))
  LayoutSections(entry)
  panel.scroll:SetVerticalScroll(0)
  -- dock on whichever side of the window has room
  local main = panel:GetParent()
  local right, screen = main:GetRight(), UIParent:GetRight()
  panel:ClearAllPoints()
  if right and screen and right + WIDTH > screen then
    panel:SetPoint("TOPRIGHT", main, "TOPLEFT", 2, 0)
    panel:SetPoint("BOTTOMRIGHT", main, "BOTTOMLEFT", 2, 0)
  else
    panel:SetPoint("TOPLEFT", main, "TOPRIGHT", -2, 0)
    panel:SetPoint("BOTTOMLEFT", main, "BOTTOMRIGHT", -2, 0)
  end
  panel:Show()
end

function D.Close()
  if panel then panel:Hide(); panel.entry = nil end
  if D.onClose then D.onClose() end
end

function D.IsShown() return panel and panel:IsShown() end
