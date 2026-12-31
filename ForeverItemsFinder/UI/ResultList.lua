-- Result table: sortable column headers, quality-bordered icons, item tooltips,
-- a scroll bar, rows that follow the frame size, and extension buttons from UIHooks.
local _, ns = ...
local W = ns.W

local IU = {}
ns.ItemUI = IU
local DEFAULT_ICON = 134400 -- question mark
local ROW_H = 26
local HEADER_H = 20
local LINK_TIMEOUT = 2 -- seconds to wait for an item the client has not loaded yet

function IU.Color(item) return ns.QUALITY_COLORS[item.q or 1] or "ffffff" end
function IU.ColorName(item) return "|cff" .. IU.Color(item) .. (item.n or "?") .. "|r" end

function IU.Icon(id)
  if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) or DEFAULT_ICON end
  if GetItemIcon then return GetItemIcon(id) or DEFAULT_ICON end
  return DEFAULT_ICON
end

function IU.Link(id, item)
  local link
  if C_Item and C_Item.GetItemInfo then link = select(2, C_Item.GetItemInfo(id))
  elseif GetItemInfo then link = select(2, GetItemInfo(id)) end
  return link or ("|cff" .. IU.Color(item) .. "|Hitem:" .. id .. "::::::::|h[" .. (item.n or id) .. "]|h|r")
end

--- Put a link where the player is typing. The game's own insert does nothing while no chat
--- box is open, so in that case the chat box is opened first.
function IU.InsertLink(link)
  if not link then return false end
  local insert = ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
  if insert and insert(link) then return true end
  -- ForeverForge's auction window has searched for the link by now: no need for the chat.
  if insert and ns.Disenchant and ns.Disenchant.AuctionOpen() then return true end
  local open = ChatFrameUtil and ChatFrameUtil.OpenChat or ChatFrame_OpenChat
  if not open then return false end
  open()                                          -- without text, so an unsent message stays
  if not (insert and insert(link)) then open(link) end
  return true
end

--- Put an item's link in the chat. The client only has a real link once the item is loaded,
--- so an item it has not seen yet is requested first and linked as soon as it arrives.
function IU.LinkItem(id, item)
  if not id then return end
  local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
  local link = getInfo and select(2, getInfo(id))
  if link then return IU.InsertLink(link) end
  local done = false
  local function finish()
    if done then return end
    done = true
    item = item or (ns.GetItem and ns.GetItem(id)) or { n = ns.SourceItemName and ns.SourceItemName(id) }
    IU.InsertLink(IU.Link(id, item))
  end
  local loading = false
  if Item and Item.CreateFromItemID and C_Timer and C_Timer.After then
    loading = pcall(function() Item:CreateFromItemID(id):ContinueOnItemLoad(finish) end)
  end
  if loading then C_Timer.After(LINK_TIMEOUT, finish) else finish() end
end

function IU.Preview(id, item)
  if DressUpItemLink then DressUpItemLink(IU.Link(id, item)) end
end

function IU.StatLabel(key) return (ns.StatLabels and ns.StatLabels[key]) or key end

local TYPE_NAMES = {
  axe1h = "Axe", axe2h = "Axe", bow = "Bow", gun = "Gun", mace1h = "Mace", mace2h = "Mace", polearm = "Polearm",
  sword1h = "Sword", sword2h = "Sword", staff = "Staff", fist = "Fist Weapon", dagger = "Dagger", thrown = "Thrown",
  crossbow = "Crossbow", wand = "Wand", fishingpole = "Fishing Pole", cloth = "Cloth", leather = "Leather",
  mail = "Mail", plate = "Plate", shield = "Shield", libram = "Libram", idol = "Idol", totem = "Totem",
}
IU.TYPE_NAMES = TYPE_NAMES

function IU.SlotName(item)
  if item.sl == "BODY" then return "Shirt" end
  if item.sl == "TABARD" then return "Tabard" end
  return ns.SLOT_GROUP[item.sl] or item.sl or "?"
end

function IU.TypeName(item)
  local t = ns.ItemTypeName(item)
  if t == "misc" then return nil end
  return TYPE_NAMES[t] or t
end

--- Subclass name of a non-gear item, e.g. "Potion" or "Quest", from the game when it knows it.
function IU.SubclassName(item)
  local fn = C_Item and C_Item.GetItemSubClassInfo or GetItemSubClassInfo
  if fn and item.c then
    local ok, name = pcall(fn, item.c, item.sc or 0)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
  local names = ns.SUBCLASS_NAMES[item.c]
  return names and names[item.sc or 0] or nil
end

local CATEGORY_TEXT = {}
for _, c in ipairs(ns.CATEGORIES) do CATEGORY_TEXT[c.key] = c.text end

function IU.SlotText(item)
  if not item.sl then
    local cat = CATEGORY_TEXT[ns.ItemCategory(item)] or "Item"
    local sub = IU.SubclassName(item)
    if not sub or sub == cat then return cat end
    return cat .. " / " .. sub
  end
  local t = IU.TypeName(item)
  local slot = IU.SlotName(item)
  if not t or t == slot then return slot end
  return slot .. " / " .. t
end

function IU.ShowTooltip(owner, id)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetHyperlink("item:" .. id)
  GameTooltip:Show()
end

--- Right-click menu: built-in actions plus everything registered with ns.UI.AddMenuAction.
function IU.ShowItemMenu(anchor, id, item, extra)
  local opts = {
    { text = IU.ColorName(item), header = true },
    { text = "Link in chat", value = "link" },
    { text = "Preview (dressing room)", value = "preview" },
  }
  for _, o in ipairs(extra or {}) do opts[#opts + 1] = o end
  for _, a in ipairs(ns.UI.VisibleHooks(ns.UI.menuActions, id, item)) do
    local text = type(a.text) == "function" and a.text(id, item) or a.text
    opts[#opts + 1] = { text = text, value = a }
  end
  W.ShowMenu(anchor, opts, function(v)
    if v == "link" then IU.LinkItem(id, item)
    elseif v == "preview" then IU.Preview(id, item)
    elseif type(v) == "function" then v(id, item)
    elseif type(v) == "table" and v.onClick then v.onClick(id, item) end
  end, { width = 200, point = "TOPLEFT", relPoint = "CENTER" })
end

-------------------------------------------------------------------------------
-- list
-------------------------------------------------------------------------------
local RL = {}
ns.ResultList = RL

local COLS = { -- right-aligned columns, right to left after the action buttons
  { key = "value", width = 70 },
  { key = "ilvl", width = 40, label = "iLvl", sort = "ilvl" },
  { key = "req", width = 40, label = "Req", sort = "lvl" },
  { key = "type", width = 130, label = "Slot / Type", align = "LEFT" },
}

local function setRowButtons(list, row, e)
  local hooks = e and not e.header and ns.UI.VisibleHooks(ns.UI.rowButtons, e.id, e.item) or {}
  row.hookButtons = row.hookButtons or {}
  for i, def in ipairs(hooks) do
    local b = row.hookButtons[i]
    if not b then
      b = W.IconButton(row, nil, 16)
      b:SetScript("OnClick", function(self, mb)
        if self.def and self.def.onClick then self.def.onClick(row.entry.id, row.entry.item, mb) end
        list:Refresh()
      end)
      b:SetScript("OnEnter", function(self)
        if not self.def then return end
        local tip = self.def.tooltip
        if type(tip) == "function" then tip = tip(row.entry.id, row.entry.item) end
        if tip then
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          GameTooltip:SetText(tip)
          GameTooltip:Show()
        end
      end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      row.hookButtons[i] = b
    end
    b.def = def
    b.icon:SetTexture(def.icon)
    local active = true
    if def.isActive then
      local ok, res = pcall(def.isActive, e.id, e.item)
      active = ok and res and true or false
    end
    b.icon:SetDesaturated(not active)
    b.icon:SetAlpha(active and 1 or 0.6)
    b:ClearAllPoints()
    b:SetPoint("RIGHT", row, "RIGHT", -4 - (i - 1) * 18, 0)
    b:Show()
  end
  for i = #hooks + 1, #row.hookButtons do row.hookButtons[i]:Hide() end
end

local function CreateRow(list, i)
  local row = CreateFrame("Button", nil, list.body)
  row:SetHeight(ROW_H)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
  row:SetPoint("RIGHT", list.body, "RIGHT", 0, 0)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row.stripe = row:CreateTexture(nil, "BACKGROUND")
  row.stripe:SetAllPoints()
  row.stripe:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.035 or 0)
  row.sel = row:CreateTexture(nil, "BORDER")
  row.sel:SetAllPoints()
  row.sel:SetColorTexture(1, 0.82, 0, 0.12)
  row.sel:Hide()
  row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(ROW_H - 4, ROW_H - 4)
  row.icon:SetPoint("LEFT", 4, 0)
  row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  row.border = row:CreateTexture(nil, "OVERLAY")
  row.border:SetPoint("TOPLEFT", row.icon, -1, 1)
  row.border:SetPoint("BOTTOMRIGHT", row.icon, 1, -1)
  row.border:SetTexture("Interface\\Common\\WhiteIconFrame")

  row.cols = {}
  local prev
  for _, c in ipairs(list.columns) do
    local fs = W.Text(row, "GameFontHighlightSmall", nil, c.align or "RIGHT")
    fs:SetWidth(c.width)
    fs:SetWordWrap(false)
    if prev then fs:SetPoint("RIGHT", prev, "LEFT", -8, 0) else fs:SetPoint("RIGHT", row, "RIGHT", -8 - (list.reserve or 0), 0) end
    row.cols[c.key] = fs
    prev = fs
  end
  row.name = W.Text(row, "GameFontNormal")
  row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
  row.name:SetPoint("RIGHT", prev, "LEFT", -8, 0)
  row.name:SetWordWrap(false)
  row.header = W.Text(row, "GameFontNormal")
  row.header:SetPoint("LEFT", 6, -2)

  row:SetScript("OnEnter", function(self)
    local e = self.entry
    if not e or e.header then return end
    if list.cfg.onEnter then list.cfg.onEnter(self, e) else IU.ShowTooltip(self, e.id) end
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  row:SetScript("OnClick", function(self, mb)
    local e = self.entry
    if not e or e.header then return end
    if mb == "RightButton" then
      IU.ShowItemMenu(self, e.id, e.item)
    elseif IsShiftKeyDown() then
      IU.LinkItem(e.id, e.item)
    elseif IsControlKeyDown() then
      IU.Preview(e.id, e.item)
    else
      list.selected = (list.selected ~= e.id) and e.id or nil
      list:Refresh()
      if list.cfg.onSelect then list.cfg.onSelect(list.selected and e or nil) end
    end
  end)
  list.rows[i] = row
  return row
end

local function Layout(list)
  local h = list.body:GetHeight() or 0
  local n = math.max(1, math.floor(h / ROW_H))
  for i = #list.rows + 1, n do CreateRow(list, i) end
  list.visible = n
  list:Refresh()
end

local function RefreshHeaders(list)
  local sortKey, asc = list.cfg.sortKey and list.cfg.sortKey(), list.cfg.sortAsc and list.cfg.sortAsc()
  local valueLabel, valueSort = list.cfg.valueColumn and list.cfg.valueColumn()
  for key, h in pairs(list.headers) do
    local label, sort = h.def.label, h.def.sort
    if key == "value" then label, sort = valueLabel or "", valueSort end
    if key == "name" then label, sort = "Item", "name" end
    h.sortKey = sort
    if sort and sort == sortKey then label = label .. " " .. (asc and W.UP or W.DOWN) end
    h.text:SetText(label)
    h:SetEnabled(sort ~= nil)
  end
end

--- cfg: { onSelect(entry|nil), onSort(key), sortKey(), sortAsc(), valueColumn() -> label, sortKey,
--         valueText(entry) -> string, emptyText() -> string,
--         columns = like COLS with text(entry) -> string (optional), onEnter(row, entry) (optional tooltip) }
function RL.Create(parent, cfg)
  local list = W.Panel(parent, "Frame", 0.55)
  list.columns = cfg.columns or COLS
  list.cfg, list.rows, list.entries, list.offset, list.visible = cfg, {}, {}, 0, 0

  -- column headers
  local head = CreateFrame("Frame", nil, list)
  head:SetHeight(HEADER_H)
  head:SetPoint("TOPLEFT", 4, -4)
  head:SetPoint("TOPRIGHT", -20, -4)
  local hbg = head:CreateTexture(nil, "BACKGROUND")
  hbg:SetAllPoints()
  hbg:SetColorTexture(1, 1, 1, 0.06)
  list.headers = {}
  local function headerButton(def)
    local b = CreateFrame("Button", nil, head)
    b:SetHeight(HEADER_H)
    b.text = W.Text(b, "GameFontNormalSmall", nil, def.key == "name" and "LEFT" or def.align or "RIGHT")
    b.text:SetAllPoints()
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b.def = def
    b:SetScript("OnClick", function(self) if self.sortKey and cfg.onSort then cfg.onSort(self.sortKey) end end)
    list.headers[def.key] = b
    return b
  end
  local prev
  for _, c in ipairs(list.columns) do
    local b = headerButton(c)
    b:SetWidth(c.width)
    if prev then b:SetPoint("RIGHT", prev, "LEFT", -8, 0) else b:SetPoint("RIGHT", head, "RIGHT", -8, 0) end
    prev = b
  end
  local nameH = headerButton({ key = "name" })
  nameH:SetPoint("LEFT", head, "LEFT", ROW_H + 8, 0)
  nameH:SetPoint("RIGHT", prev, "LEFT", -8, 0)

  -- rows
  list.body = CreateFrame("Frame", nil, list)
  list.body:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
  list.body:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -20, 4)
  list.body:SetScript("OnSizeChanged", function() Layout(list) end)
  list:SetScript("OnShow", function() Layout(list) end)

  list.empty = W.Text(list, "GameFontDisable", nil, "CENTER")
  list.empty:SetPoint("CENTER", list.body, "CENTER", 0, 20)
  list.empty:SetWidth(360)

  -- scroll bar
  local bar = CreateFrame("Slider", nil, list)
  bar:SetOrientation("VERTICAL")
  bar:SetWidth(12)
  bar:SetPoint("TOPRIGHT", -5, -6)
  bar:SetPoint("BOTTOMRIGHT", -5, 6)
  bar:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
  local thumb = bar:GetThumbTexture()
  if thumb then thumb:SetSize(16, 24) end
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints()
  track:SetColorTexture(0, 0, 0, 0.35)
  bar:SetMinMaxValues(0, 0)
  bar:SetValueStep(1)
  if bar.SetObeyStepOnDrag then bar:SetObeyStepOnDrag(true) end
  bar:SetScript("OnValueChanged", function(_, v)
    v = math.floor((v or 0) + 0.5)
    if v ~= list.offset then list.offset = v; list:Refresh() end
  end)
  list.bar = bar

  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta) list:Scroll(-delta * 3) end)

  function list:Scroll(d)
    local maxOffset = math.max(0, #self.entries - self.visible)
    self.offset = math.min(maxOffset, math.max(0, self.offset + d))
    self:Refresh()
  end

  function list:SetEntries(entries, keepOffset)
    self.entries = entries or {}
    if not keepOffset then self.offset = 0 end
    local still = false
    for _, e in ipairs(self.entries) do if e.id == self.selected and not e.header then still = true break end end
    if not still and self.selected then
      self.selected = nil
      if cfg.onSelect then cfg.onSelect(nil) end
    end
    Layout(self) -- also creates rows if the size was not known yet
  end

  function list:Refresh()
    RefreshHeaders(self)
    -- keep the columns clear of extension buttons registered through ns.UI.AddRowButton
    local reserve = #ns.UI.rowButtons * 18
    if reserve ~= self.reserve then
      self.reserve = reserve
      for _, row in ipairs(self.rows) do
        local last = row.cols[self.columns[1].key]
        last:ClearAllPoints()
        last:SetPoint("RIGHT", row, "RIGHT", -8 - reserve, 0)
      end
      local hv = self.headers[self.columns[1].key]
      hv:ClearAllPoints()
      hv:SetPoint("RIGHT", hv:GetParent(), "RIGHT", -8 - reserve, 0)
    end
    local entries = self.entries
    local maxOffset = math.max(0, #entries - self.visible)
    if self.offset > maxOffset then self.offset = maxOffset end
    self.bar:SetMinMaxValues(0, maxOffset)
    self.bar:SetValue(self.offset)
    self.bar:SetShown(maxOffset > 0)
    self.empty:SetText(#entries == 0 and cfg.emptyText and cfg.emptyText() or "")
    for i, row in ipairs(self.rows) do
      local e = i <= self.visible and entries[i + self.offset] or nil
      row.entry = e
      if not e then
        row:Hide()
      else
        local isHeader = e.header and true or false
        row.header:SetShown(isHeader)
        row.icon:SetShown(not isHeader)
        row.border:SetShown(not isHeader)
        row.name:SetShown(not isHeader)
        for _, fs in pairs(row.cols) do fs:SetShown(not isHeader) end
        if isHeader then
          row.header:SetText(e.header)
          row.sel:Hide()
          row.stripe:SetColorTexture(1, 0.82, 0, 0.08)
        else
          local item = e.item
          local r, g, b = 1, 1, 1
          local hex = IU.Color(item)
          r, g, b = tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
          row.icon:SetTexture(IU.Icon(e.id))
          row.border:SetVertexColor(r, g, b)
          row.name:SetText(IU.ColorName(item))
          if cfg.columns then
            for _, c in ipairs(cfg.columns) do row.cols[c.key]:SetText(c.text(e)) end
          else
            row.cols.type:SetText("|cffcccccc" .. IU.SlotText(item) .. "|r")
            row.cols.req:SetText(tostring(item.rl or 0))
            row.cols.ilvl:SetText(tostring(item.il or 0))
            row.cols.value:SetText(cfg.valueText and cfg.valueText(e) or "")
          end
          row.sel:SetShown(self.selected == e.id)
          row.stripe:SetColorTexture(1, 1, 1, ((i + self.offset) % 2 == 0) and 0.035 or 0)
        end
        setRowButtons(self, row, e)
        row:Show()
      end
    end
  end

  table.insert(ns.UI.refreshers, function() if list:IsVisible() then list:Refresh() end end)
  return list
end
