-- Window, search tab and best-gear tab. Only stock templates and plain frames are used,
-- so the addon does not depend on dropdown APIs that differ between client versions.
local addonName, ns = ...

local ROWS, ROW_H = 16, 22
local DB_DEFAULTS = { tab = "search", usable = false, perSlot = 3 }
local DEFAULT_ICON = 134400 -- question mark

local db
local frame, list, tabs = nil, nil, {}
local state = { entries = {}, offset = 0 }

-------------------------------------------------------------------------------
-- helpers
-------------------------------------------------------------------------------
local function colorName(item)
  return "|cff" .. (ns.QUALITY_COLORS[item.q or 1] or "ffffff") .. (item.n or "?") .. "|r"
end

local function itemIcon(id)
  if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) or DEFAULT_ICON end
  if GetItemIcon then return GetItemIcon(id) or DEFAULT_ICON end
  return DEFAULT_ICON
end

local function itemLink(id, item)
  local link
  if C_Item and C_Item.GetItemInfo then link = select(2, C_Item.GetItemInfo(id))
  elseif GetItemInfo then link = select(2, GetItemInfo(id)) end
  return link or ("|cff" .. (ns.QUALITY_COLORS[item.q or 1] or "ffffff") .. "|Hitem:" .. id .. "::::::::|h[" .. (item.n or id) .. "]|h|r")
end

local function insertLink(link)
  if ChatFrameUtil and ChatFrameUtil.InsertLink then return ChatFrameUtil.InsertLink(link) end
  if ChatEdit_InsertLink then return ChatEdit_InsertLink(link) end
end

local function statLabel(key) return (ns.StatLabels and ns.StatLabels[key]) or key end

local function slotText(item)
  local t = ns.ItemTypeName(item)
  local group = ns.SLOT_GROUP[item.sl] or item.sl
  if t == "misc" then return group end
  return group .. " / " .. t
end

local function playerClassAndLevel()
  local _, _, classId = UnitClass("player")
  return classId, UnitLevel("player")
end

-------------------------------------------------------------------------------
-- popup menu (simple list of buttons, multi-column if long)
-------------------------------------------------------------------------------
local popup
local function ShowMenu(anchor, options, onPick)
  if not popup then
    popup = CreateFrame("Frame", nil, UIParent)
    popup:SetFrameStrata("DIALOG")
    popup:EnableMouse(true)
    local bg = popup:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.05, 0.95)
    popup.buttons = {}
    popup:SetScript("OnHide", function(self) self.onPick = nil end)
  end
  local perCol, colW, h = 22, 190, 16
  local cols = math.ceil(#options / perCol)
  popup:SetSize(cols * colW + 8, math.min(#options, perCol) * h + 8)
  for i, opt in ipairs(options) do
    local b = popup.buttons[i]
    if not b then
      b = CreateFrame("Button", nil, popup)
      b:SetSize(colW, h)
      b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      b.text:SetPoint("LEFT", 4, 0)
      b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      b:SetScript("OnClick", function(self)
        local pick = popup.onPick
        popup:Hide()
        if pick then pick(self.value) end
      end)
      popup.buttons[i] = b
    end
    local col, row = math.floor((i - 1) / perCol), (i - 1) % perCol
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 4 + col * colW, -4 - row * h)
    b.text:SetText(opt.text)
    b.value = opt.value
    b:Show()
  end
  for i = #options + 1, #popup.buttons do popup.buttons[i]:Hide() end
  popup.onPick = onPick
  popup:ClearAllPoints()
  popup:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  popup:Show()
end

-------------------------------------------------------------------------------
-- result list
-------------------------------------------------------------------------------
local function RefreshList()
  local entries = state.entries
  local maxOffset = math.max(0, #entries - ROWS)
  if state.offset > maxOffset then state.offset = maxOffset end
  for i = 1, ROWS do
    local row, e = list.rows[i], entries[i + state.offset]
    if not e then
      row:Hide()
    else
      row.entry = e
      if e.header then
        row.icon:Hide()
        row.name:SetText("|cffffd100" .. e.header .. "|r")
        row.info:SetText("")
      else
        row.icon:Show()
        row.icon:SetTexture(itemIcon(e.id))
        row.name:SetText(colorName(e.item))
        row.info:SetText(e.info or "")
      end
      row:Show()
    end
  end
  list.scrollText:SetText(#entries > ROWS and string.format("%d-%d / %d", state.offset + 1,
    math.min(#entries, state.offset + ROWS), #entries) or "")
end

local function SetEntries(entries)
  state.entries, state.offset = entries, 0
  RefreshList()
end

local function CreateList(parent)
  list = CreateFrame("Frame", nil, parent)
  list:SetPoint("TOPLEFT", 12, -112)
  list:SetPoint("BOTTOMRIGHT", -12, 30)
  list.rows = {}
  for i = 1, ROWS do
    local row = CreateFrame("Button", nil, list)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row:SetPoint("RIGHT")
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row:RegisterForClicks("LeftButtonUp")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_H - 2, ROW_H - 2)
    row.icon:SetPoint("LEFT", 2, 0)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetWidth(270)
    row.name:SetJustifyH("LEFT")
    row.info = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.info:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
    row.info:SetPoint("RIGHT", -4, 0)
    row.info:SetJustifyH("LEFT")
    row:SetScript("OnEnter", function(self)
      local e = self.entry
      if not e or e.header then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink("item:" .. e.id)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self)
      local e = self.entry
      if not e or e.header then return end
      local link = itemLink(e.id, e.item)
      if IsShiftKeyDown() then insertLink(link)
      elseif IsControlKeyDown() and DressUpItemLink then DressUpItemLink(link) end
    end)
    list.rows[i] = row
  end
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta)
    state.offset = math.max(0, state.offset - delta * 3)
    RefreshList()
  end)
  list.scrollText = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  list.scrollText:SetPoint("BOTTOMRIGHT", -14, 12)
end

-------------------------------------------------------------------------------
-- search tab
-------------------------------------------------------------------------------
local search = {}

local function RunSearch()
  local text = search.box:GetText() or ""
  local opts = { limit = 500 }
  if search.usable:GetChecked() then opts.classId, opts.level = playerClassAndLevel() end
  if ns.trim(text) == "" and not opts.classId then
    search.status:SetText("Type a name or a filter, e.g.  shadow>=10 slot:head")
    SetEntries({})
    return
  end
  local results, q = ns.Search(text, opts)
  local entries = {}
  for _, r in ipairs(results) do
    local bits = { slotText(r.item), "lvl " .. (r.item.rl or 0) }
    if q.sort and q.sort ~= "ilvl" and q.sort ~= "lvl" then
      table.insert(bits, 1, "|cff00ff00" .. ns.StatValue(r.item, q.sort) .. " " .. statLabel(q.sort) .. "|r")
    end
    r.info = table.concat(bits, "  ")
    entries[#entries + 1] = r
  end
  local msg = #results .. (#results >= 500 and "+" or "") .. " items"
  if #q.errors > 0 then msg = msg .. "  |cffff4040not understood: " .. table.concat(q.errors, " ") .. "|r" end
  search.status:SetText(msg)
  SetEntries(entries)
end

local pending = 0
local function ScheduleSearch()
  pending = pending + 1
  local token = pending
  if C_Timer and C_Timer.After then
    C_Timer.After(0.25, function() if token == pending then RunSearch() end end)
  else
    RunSearch()
  end
end

local function CreateSearchTab(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints()
  search.panel = p

  local box = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
  box:SetSize(380, 22)
  box:SetPoint("TOPLEFT", 20, -62)
  box:SetAutoFocus(false)
  box:SetScript("OnTextChanged", function(_, user) if user then ScheduleSearch() end end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus(); RunSearch() end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine("Search syntax")
    for _, l in ipairs({
      "words: part of the item name",
      "+shadow  item has the stat (any value)",
      "shadow>=10  sta>5  hit>=1  dps>40",
      "lvl<=40  ilvl>=60  q>=rare  q:epic",
      "slot:head  slot:2h  slot:ring  slot:offhand",
      "type:cloth  type:sword1h  type:staff",
      "class:mage  fx:proc  sort:sp",
      "Stats: str agi sta int spi sp dmg heal shadow fire frost",
      "arcane nature holy hit crit spellhit spellcrit ap rap",
      "def dodge parry block mp5 hp5 armor dps fr nr sr ar",
    }) do GameTooltip:AddLine(l, 1, 1, 1) end
    GameTooltip:Show()
  end)
  box:SetScript("OnLeave", function() GameTooltip:Hide() end)
  search.box = box

  local statBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  statBtn:SetSize(90, 22)
  statBtn:SetPoint("LEFT", box, "RIGHT", 8, 0)
  statBtn:SetText("Add stat")
  statBtn:SetScript("OnClick", function(self)
    local opts = {}
    for key, label in pairs(ns.StatLabels or {}) do opts[#opts + 1] = { text = label, value = key } end
    table.sort(opts, function(a, b) return a.text < b.text end)
    ShowMenu(self, opts, function(key)
      local t = ns.trim(box:GetText() or "")
      box:SetText((t ~= "" and t .. " " or "") .. "+" .. key)
      RunSearch()
    end)
  end)

  local usable = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
  usable:SetSize(24, 24)
  usable:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -2)
  usable:SetChecked(db.usable)
  usable:SetScript("OnClick", function(self) db.usable = self:GetChecked() and true or false; RunSearch() end)
  local ulabel = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ulabel:SetPoint("LEFT", usable, "RIGHT", 2, 0)
  ulabel:SetText("Only items my character can use")
  search.usable = usable

  search.status = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  search.status:SetPoint("LEFT", ulabel, "RIGHT", 16, 0)
  search.status:SetPoint("RIGHT", p, "RIGHT", -16, 0)
  search.status:SetJustifyH("LEFT")
end

-------------------------------------------------------------------------------
-- best gear tab
-------------------------------------------------------------------------------
local best = {}

local function RunBest()
  local classId, specIndex = db.class, db.spec or 1
  local level = tonumber(best.level:GetText() or "")
  local cls = ns.Classes[classId]
  local spec = cls and ns.Specs[classId][specIndex]
  best.classBtn:SetText(cls and cls.name or "Class")
  best.specBtn:SetText(spec and spec.name or "Spec")
  if not spec then SetEntries({}); return end
  local entries = {}
  for _, g in ipairs(ns.BestGear(classId, specIndex, level, db.perSlot)) do
    entries[#entries + 1] = { header = g.group }
    for _, r in ipairs(g.items) do
      r.info = string.format("score %.1f  %s  lvl %d", r.score, slotText(r.item), r.item.rl or 0)
      entries[#entries + 1] = r
    end
  end
  SetEntries(entries)
end

local function UsePlayer()
  local classId, level = playerClassAndLevel()
  if db.class ~= classId then db.spec = 1 end
  db.class = classId
  best.level:SetText(tostring(level or 60))
end

local function CreateBestTab(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints()
  best.panel = p

  local classBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  classBtn:SetSize(110, 22)
  classBtn:SetPoint("TOPLEFT", 16, -62)
  classBtn:SetScript("OnClick", function(self)
    local opts = {}
    for _, id in ipairs(ns.CLASS_ORDER) do opts[#opts + 1] = { text = ns.Classes[id].name, value = id } end
    ShowMenu(self, opts, function(id)
      if db.class ~= id then db.spec = 1 end
      db.class = id
      RunBest()
    end)
  end)
  best.classBtn = classBtn

  local specBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  specBtn:SetSize(120, 22)
  specBtn:SetPoint("LEFT", classBtn, "RIGHT", 6, 0)
  specBtn:SetScript("OnClick", function(self)
    local specs = ns.Specs[db.class]
    if not specs then return end
    local opts = {}
    for i, s in ipairs(specs) do opts[#opts + 1] = { text = s.name, value = i } end
    ShowMenu(self, opts, function(i) db.spec = i; RunBest() end)
  end)
  best.specBtn = specBtn

  local lvlLabel = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  lvlLabel:SetPoint("LEFT", specBtn, "RIGHT", 12, 0)
  lvlLabel:SetText("Level")
  local level = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
  level:SetSize(36, 22)
  level:SetPoint("LEFT", lvlLabel, "RIGHT", 8, 0)
  level:SetAutoFocus(false)
  level:SetNumeric(true)
  level:SetMaxLetters(2)
  level:SetScript("OnEnterPressed", function(self) self:ClearFocus(); RunBest() end)
  level:SetScript("OnTextChanged", function(_, user) if user then RunBest() end end)
  best.level = level

  local me = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  me:SetSize(110, 22)
  me:SetPoint("LEFT", level, "RIGHT", 10, 0)
  me:SetText("My character")
  me:SetScript("OnClick", function() UsePlayer(); RunBest() end)

  local hint = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", classBtn, "BOTTOMLEFT", 2, -8)
  hint:SetText("Top items per slot by weighted stats. Weights live in Classes.lua.")
end

-------------------------------------------------------------------------------
-- main frame
-------------------------------------------------------------------------------
local function ShowTab(name)
  db.tab = name
  search.panel:SetShown(name == "search")
  best.panel:SetShown(name == "best")
  for key, b in pairs(tabs) do
    if key == name then b:LockHighlight() else b:UnlockHighlight() end
  end
  if name == "search" then RunSearch() else RunBest() end
end

local function CreateMainFrame()
  frame = CreateFrame("Frame", "ForeverItemsFinderFrame", UIParent, "BasicFrameTemplateWithInset")
  frame:SetSize(680, 520)
  frame:SetPoint("CENTER")
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetClampedToScreen(true)
  frame:Hide()
  table.insert(UISpecialFrames, frame:GetName())

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  title:SetPoint("TOP", 0, -5)
  title:SetText("Forever Items Finder")

  local i = 0
  for _, t in ipairs({ { "search", "Search" }, { "best", "Best gear" } }) do
    local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    b:SetSize(110, 22)
    b:SetPoint("TOPLEFT", 14 + i * 114, -30)
    b:SetText(t[2])
    b:SetScript("OnClick", function() ShowTab(t[1]) end)
    tabs[t[1]] = b
    i = i + 1
  end

  local info = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  info:SetPoint("BOTTOMLEFT", 14, 12)
  local di = ns.DataInfo or {}
  info:SetText(string.format("%d items, %s, %s.  Shift-click: link, Ctrl-click: preview",
    di.count or 0, di.namespace or "no data", di.generated or "?"))

  CreateSearchTab(frame)
  CreateBestTab(frame)
  CreateList(frame)
end

function ns.Toggle()
  if not frame then
    CreateMainFrame()
    if not db.class then UsePlayer() else best.level:SetText(tostring(select(2, playerClassAndLevel()) or 60)) end
    ShowTab(db.tab)
  end
  frame:SetShown(not frame:IsShown())
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
  if name ~= addonName then return end
  ForeverItemsFinderDB = ForeverItemsFinderDB or {}
  db = ForeverItemsFinderDB
  for k, v in pairs(DB_DEFAULTS) do if db[k] == nil then db[k] = v end end
  self:UnregisterEvent("ADDON_LOADED")
end)

SLASH_FOREVERITEMSFINDER1 = "/fif"
SLASH_FOREVERITEMSFINDER2 = "/itemfinder"
SlashCmdList.FOREVERITEMSFINDER = function(msg)
  msg = ns.trim(msg or "")
  if msg == "" then return ns.Toggle() end
  if not frame then ns.Toggle() elseif not frame:IsShown() then frame:Show() end
  do
    ShowTab("search")
    search.box:SetText(msg)
    RunSearch()
  end
end
