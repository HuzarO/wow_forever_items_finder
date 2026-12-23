-- "Where to get it": sources window, item tooltip lines, Alt-click on item links,
-- slash commands and hooks into the main window (through ns.UI when it exists).
local _, ns = ...

local function say(msg) print("|cff33ff99Gearscout Forever|r: " .. msg) end

local KIND_COLOR = {
  boss = "ff8040", drop = "ffd100", object = "ffd100", world = "bbbbbb", vendor = "40c0ff",
  quest = "ffff40", craft = "40ff80", container = "ffd100", gather = "80ff40", skin = "d0a070", fishing = "60c0ff",
}

local function itemIcon(id)
  return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or 134400
end

local function sourceLine(s)
  local t = "|cff" .. (KIND_COLOR[s.kind] or "ffffff") .. s.text .. "|r"
  if s.chance then t = t .. "  |cffffffff" .. ns.FormatChance(s.chance) .. "|r" end
  local where = ns.Map and ns.Map.SourceWhere(s)
  if where then t = t .. "  |cffaaaaaa" .. where .. "|r" end
  if s.learned then t = t .. "  |cff33ff99(seen on Forever)|r" end
  return t
end
ns.SourceLine = sourceLine

-------------------------------------------------------------------------------
-- item name lookup (for reagents not in the generated tables)
-------------------------------------------------------------------------------
function ns.ItemNameLookup(id)
  if C_Item and C_Item.GetItemNameByID then return C_Item.GetItemNameByID(id) end
  if GetItemInfo then return (GetItemInfo(id)) end
end

-------------------------------------------------------------------------------
-- sources window
-------------------------------------------------------------------------------
local win
local ROWS = 14

local function createWindow()
  win = CreateFrame("Frame", "ForeverItemsFinderSources", UIParent, "BasicFrameTemplateWithInset")
  win:SetSize(560, 120)
  win:SetPoint("CENTER", 0, 80)
  win:SetMovable(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  win:SetClampedToScreen(true)
  win:SetFrameStrata("DIALOG")
  table.insert(UISpecialFrames, win:GetName())

  win.titleText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  win.titleText:SetPoint("TOP", 0, -5)
  win.titleText:SetText("Where to get it")

  win.icon = win:CreateTexture(nil, "ARTWORK")
  win.icon:SetSize(28, 28)
  win.icon:SetPoint("TOPLEFT", 14, -30)
  win.itemName = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  win.itemName:SetPoint("LEFT", win.icon, "RIGHT", 8, 0)
  win.itemName:SetPoint("RIGHT", -200, 0)
  win.itemName:SetJustifyH("LEFT")

  -- the icon and the name: game tooltip on hover, Shift-click links the item, drag moves the window
  win.itemButton = CreateFrame("Button", nil, win)
  win.itemButton:SetPoint("TOPLEFT", win.icon, "TOPLEFT")
  win.itemButton:SetPoint("BOTTOM", win.icon, "BOTTOM")
  win.itemButton:SetPoint("RIGHT", win.itemName, "RIGHT")
  win.itemButton:RegisterForDrag("LeftButton")
  win.itemButton:SetScript("OnDragStart", function() win:StartMoving() end)
  win.itemButton:SetScript("OnDragStop", function() win:StopMovingOrSizing() end)
  win.itemButton:SetScript("OnEnter", function(self) ns.ItemUI.ShowTooltip(self, win.itemId) end)
  win.itemButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
  win.itemButton:SetScript("OnClick", function()
    if IsShiftKeyDown() then ns.ItemUI.LinkItem(win.itemId) end
  end)

  win.track = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
  win.track:SetSize(90, 22)
  win.track:SetPoint("TOPRIGHT", -14, -32)
  win.track:SetScript("OnClick", function()
    ns.Tracker.Toggle(win.itemId)
    win.track:SetText(ns.IsTracked(win.itemId) and "Untrack" or "Track")
  end)
  win.mapAll = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
  win.mapAll:SetSize(90, 22)
  win.mapAll:SetPoint("RIGHT", win.track, "LEFT", -4, 0)
  win.mapAll:SetText("Show on map")
  win.mapAll:SetScript("OnClick", function() ns.Map.ShowItem(win.itemId) end)

  win.rows = {}
  for i = 1, ROWS do
    local row = CreateFrame("Button", nil, win)
    row:SetPoint("LEFT", 14, 0)
    row:SetPoint("RIGHT", -14, 0)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.text:SetPoint("TOPLEFT", 0, -2)
    row.text:SetPoint("RIGHT", -70, 0)
    row.text:SetJustifyH("LEFT")
    row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.detail:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 12, -2)
    row.detail:SetPoint("RIGHT", -70, 0)
    row.detail:SetJustifyH("LEFT")
    row.detail:SetTextColor(0.75, 0.75, 0.75)
    row.map = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.map:SetSize(60, 18)
    row.map:SetPoint("TOPRIGHT", 0, 0)
    row.map:SetText("Map")
    row.map:SetScript("OnClick", function(self)
      local s = self:GetParent().source
      local pts = ns.Map.SourcePoints(s)
      if #pts > 0 then
        ns.Map.ShowItem(win.itemId, s)
        ns.Map.SetWaypoint(ns.Map.NearestPoint(pts), ns.SourceItemName(win.itemId))
      end
    end)
    row:SetScript("OnClick", function(self) self.map:Click() end)
    win.rows[i] = row
  end
  win.empty = win:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  win.empty:SetPoint("TOPLEFT", 16, -70)
  win.empty:SetPoint("RIGHT", -16, 0)
  win.empty:SetJustifyH("LEFT")
  win.footer = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  win.footer:SetPoint("BOTTOMLEFT", 14, 10)
  win.footer:SetPoint("RIGHT", -14, 0)
  win.footer:SetJustifyH("LEFT")
end

function ns.ShowSourcesWindow(itemId)
  if not itemId then return end
  if not win then createWindow() end
  win.itemId = itemId
  local item = ns.GetItem and ns.GetItem(itemId)
  win.icon:SetTexture(itemIcon(itemId))
  win.itemName:SetText("|cff" .. ((item and ns.QUALITY_COLORS[item.q or 1]) or "ffffff") .. ns.SourceItemName(itemId) .. "|r")
  win.track:SetText(ns.IsTracked(itemId) and "Untrack" or "Track")
  local src = ns.GetSources(itemId)
  local y = -68
  local anyMap = false
  for i = 1, ROWS do
    local row, s = win.rows[i], src[i]
    if not s then
      row:Hide()
    else
      row.source = s
      row.text:SetText(sourceLine(s))
      local detail = s.detail and table.concat(s.detail, "\n") or ""
      row.detail:SetText(detail)
      local hasMap = s.loc ~= nil
      anyMap = anyMap or hasMap
      row.map:SetShown(hasMap)
      local h = 18 + (detail ~= "" and (row.detail:GetStringHeight() + 4) or 0)
      row:SetHeight(h)
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 14, y)
      row:SetPoint("RIGHT", -14, 0)
      row:Show()
      y = y - h - 4
    end
  end
  win.mapAll:SetEnabled(anyMap)
  if #src == 0 then
    win.empty:SetText("No source known yet. This is probably an item new in WoW: Forever.\n" ..
      "The addon remembers drops, vendors and quest rewards you see while playing,\n" ..
      "so it will show up here once you (or anyone using your SavedVariables) meet it.")
    win.empty:Show()
    y = y - 50
  else
    win.empty:Hide()
  end
  local info = ns.SourceInfo or {}
  win.footer:SetText("Bosses: game Encounter Journal. Chances: CMaNGOS Classic-DB (vanilla 1.12), may differ on Forever." ..
    ((info.api or "") ~= "" and "  Recipes: Blizzard API." or ""))
  win:SetHeight(-y + 30)
  win:Show()
end

-------------------------------------------------------------------------------
-- tooltip lines
-------------------------------------------------------------------------------
local function addTooltipLines(tooltip, itemId)
  if not itemId or not ns.HasSources(itemId) then return end
  if ForeverItemsFinderDB and ForeverItemsFinderDB.tooltipSources == false then return end
  local lines = ns.SourceSummary(itemId, 3)
  tooltip:AddLine(" ")
  tooltip:AddLine("Where to get it:", 0.2, 1, 0.6)
  for _, l in ipairs(lines) do tooltip:AddLine(l, 1, 1, 1, true) end
  if ns.IsTracked(itemId) then tooltip:AddLine("Tracked", 0.2, 1, 0.6) end
end

local function hookTooltips()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
      if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
      local ok = pcall(addTooltipLines, tooltip, data and data.id)
      if not ok then return end
    end)
  elseif GameTooltip and GameTooltip.HookScript then
    local function onItem(tt)
      local _, link = tt:GetItem()
      pcall(addTooltipLines, tt, link and tonumber(string.match(link, "item:(%d+)")))
    end
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", onItem)
    if ItemRefTooltip then pcall(ItemRefTooltip.HookScript, ItemRefTooltip, "OnTooltipSetItem", onItem) end
  end
end

-------------------------------------------------------------------------------
-- Alt-click any item link (bags, chat, loot) to open the sources window
-------------------------------------------------------------------------------
local function hookModifiedClick()
  if HandleModifiedItemClick then
    hooksecurefunc("HandleModifiedItemClick", function(link)
      if IsAltKeyDown() and not IsShiftKeyDown() and not IsControlKeyDown() and type(link) == "string" then
        local id = tonumber(string.match(link, "item:(%d+)"))
        if id then ns.ShowSourcesWindow(id) end
      end
    end)
  end
end

-------------------------------------------------------------------------------
-- slash commands: /fif where|track|untrack|tracker ...
-------------------------------------------------------------------------------
local function findItem(arg)
  arg = ns.trim(arg or "")
  if arg == "" then return nil end
  local id = tonumber(string.match(arg, "item:(%d+)")) or tonumber(arg)
  if id then return id end
  local lower = string.lower(arg)
  for iid, it in pairs(ns.Items or {}) do
    if it.n and string.lower(it.n) == lower then return iid end
  end
  for iid, n in pairs(ns.SourceItemNames or {}) do  -- reagents and other non-gear items
    if string.lower(n) == lower then return iid end
  end
  local results = ns.Search and ns.Search(arg, { limit = 1 })
  return results and results[1] and results[1].id
end
ns.FindItem = findItem

local function slash(msg, orig)
  local cmd, rest = string.match(ns.trim(msg or ""), "^(%S+)%s*(.*)$")
  cmd = cmd and string.lower(cmd)
  if cmd == "where" or cmd == "source" or cmd == "sources" then
    local id = findItem(rest)
    if id then ns.ShowSourcesWindow(id) else say("item not found: " .. rest) end
    return true
  elseif cmd == "track" then
    local id = findItem(rest)
    if id then ns.Tracker.Track(id) else say("item not found: " .. rest) end
    return true
  elseif cmd == "untrack" then
    local id = findItem(rest)
    if id then ns.Tracker.Untrack(id) else say("item not found: " .. rest) end
    return true
  elseif cmd == "tracker" then
    ns.Tracker.ShowFrame()
    return true
  elseif cmd == "clearmap" then
    ns.Map.ClearFocus()
    return true
  elseif cmd == "tooltip" then
    ForeverItemsFinderDB.tooltipSources = not (ForeverItemsFinderDB.tooltipSources ~= false)
    say("sources in item tooltips " .. (ForeverItemsFinderDB.tooltipSources and "on" or "off"))
    return true
  elseif cmd == "journal" then
    if ns.Journal then ns.Journal.Report() end
    return true
  elseif cmd == "items" then
    if ns.ItemCache then
      if string.lower(rest or "") == "rescan" and ForeverItemsFinderDB.itemCache then
        ForeverItemsFinderDB.itemCache.skip = {}
      end
      ns.ItemCache.Run(function() ns.ItemCache.Report() end)
      ns.ItemCache.Report()
    end
    return true
  elseif cmd == "learned" then
    say((ns.LearnedStats and ns.LearnedStats() or 0) .. " items have sources learned on Forever")
    return true
  end
  return false
end

local function hookSlash()
  local orig = SlashCmdList and SlashCmdList.FOREVERITEMSFINDER
  if not orig then return end
  SlashCmdList.FOREVERITEMSFINDER = function(msg)
    if not slash(msg) then orig(msg) end
  end
end

-------------------------------------------------------------------------------
-- main window hooks (registry provided by the UI files, if present)
-------------------------------------------------------------------------------
local function registerUI()
  local UI = ns.UI
  if not UI then return end
  if UI.AddRowButton then
    UI.AddRowButton({
      key = "track", icon = "Interface\\Icons\\INV_Misc_Map_01",
      tooltip = function(id) return ns.IsTracked(id) and "Stop tracking" or "Track this item (like a quest)" end,
      onClick = function(id) ns.Tracker.Toggle(id) end,
      isActive = function(id) return ns.IsTracked(id) end,
    })
    UI.AddRowButton({
      key = "map", icon = "Interface\\Icons\\INV_Misc_Spyglass_02",
      tooltip = function(id)
        local lines = ns.SourceSummary(id, 3)
        return "Where to get it:\n" .. table.concat(lines, "\n") .. "\nClick: show on map. Alt-click: all sources"
      end,
      onClick = function(id)
        if IsAltKeyDown() then ns.ShowSourcesWindow(id)
        elseif not ns.Map.ShowItem(id) then ns.ShowSourcesWindow(id) end
      end,
      isShown = function(id) return ns.HasSources(id) end,
    })
  end
  if UI.AddMenuAction then
    UI.AddMenuAction({ key = "sources", text = "Where to get it", onClick = function(id) ns.ShowSourcesWindow(id) end })
    UI.AddMenuAction({ key = "track", text = "Track / untrack", onClick = function(id) ns.Tracker.Toggle(id) end })
  end
  if UI.AddDetailSection then
    UI.AddDetailSection({
      key = "sources", title = "Where to get it", order = 50,
      create = function(parent)
        local f = CreateFrame("Frame", nil, parent)
        f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.text:SetPoint("TOPLEFT")
        f.text:SetPoint("RIGHT")
        f.text:SetJustifyH("LEFT")
        f.buttons = CreateFrame("Frame", nil, f)
        f.buttons:SetHeight(22)
        f.buttons:SetPoint("TOPLEFT", f.text, "BOTTOMLEFT", 0, -4)
        f.buttons:SetPoint("RIGHT")
        local function btn(label, x, onClick)
          local b = CreateFrame("Button", nil, f.buttons, "UIPanelButtonTemplate")
          b:SetSize(100, 20)
          b:SetPoint("LEFT", x, 0)
          b:SetText(label)
          b:SetScript("OnClick", function() onClick(f.itemId) end)
          return b
        end
        f.map = btn("Show on map", 0, function(id) ns.Map.ShowItem(id) end)
        f.track = btn("Track", 104, function(id)
          ns.Tracker.Toggle(id)
          f.track:SetText(ns.IsTracked(id) and "Untrack" or "Track")
        end)
        btn("All sources", 208, function(id) ns.ShowSourcesWindow(id) end)
        return f
      end,
      update = function(f, id)
        f.itemId = id
        local src = ns.GetSources(id)
        local lines = {}
        for i = 1, math.min(6, #src) do lines[#lines + 1] = sourceLine(src[i]) end
        if #src > 6 then lines[#lines + 1] = string.format("|cffaaaaaa... %d more|r", #src - 6) end
        if #src == 0 then lines[1] = "|cff999999Unknown yet (new on Forever?). Learned automatically as you play.|r" end
        f.text:SetText(table.concat(lines, "\n"))
        f.track:SetText(ns.IsTracked(id) and "Untrack" or "Track")
        local anyLoc = false
        for _, s in ipairs(src) do if s.loc then anyLoc = true; break end end
        f.map:SetEnabled(anyLoc)
        return f.text:GetStringHeight() + 30
      end,
    })
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  ForeverItemsFinderDB = ForeverItemsFinderDB or {}
  hookTooltips()
  hookModifiedClick()
  hookSlash()
  registerUI()
end)
