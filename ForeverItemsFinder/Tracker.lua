-- Track items like quests: a small movable list with each item's best source,
-- how many you already have, pins on the world map and a waypoint on click.
local addonName, ns = ...

local Tracker = {}
ns.Tracker = Tracker

local MAX_LINES = 12
local frame
local lines = {}

local function db()
  ForeverItemsFinderDB = ForeverItemsFinderDB or {}
  local d = ForeverItemsFinderDB
  d.tracked = d.tracked or {}       -- [itemId] = order number
  d.trackerPos = d.trackerPos or nil
  return d
end

local function say(msg) print("|cff33ff99Forever Items Finder|r: " .. msg) end

local function itemTitle(id)
  local it = ns.Items and ns.Items[id]
  local name = it and it.n or ns.SourceItemName(id)
  local color = it and ns.QUALITY_COLORS and ns.QUALITY_COLORS[it.q or 1] or "ffffff"
  return "|cff" .. color .. name .. "|r"
end

local function countOwned(id)
  if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, true) or 0 end
  if GetItemCount then return GetItemCount(id, true) or 0 end
  return 0
end

function ns.IsTracked(id) return db().tracked[id] ~= nil end

function Tracker.List()
  local t = {}
  for id, order in pairs(db().tracked) do t[#t + 1] = { id = id, order = order } end
  table.sort(t, function(a, b) return a.order < b.order end)
  return t
end

local function updatePins()
  if not ns.Map then return end
  local entries = {}
  for _, e in ipairs(Tracker.List()) do
    for _, src in ipairs(ns.GetSources(e.id)) do
      local pts = ns.Map.SourcePoints(src)
      if #pts > 0 then
        for _, p in ipairs(pts) do
          if src.chance then p.label = p.label .. "  " .. ns.FormatChance(src.chance) end
        end
        entries[#entries + 1] = { title = itemTitle(e.id), points = pts,
          icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id)) or nil }
      end
    end
  end
  ns.Map.SetLayer("tracked", entries)
end

local function bestSource(id)
  local src = ns.GetSources(id)
  -- prefer something with a location
  for _, s in ipairs(src) do if s.loc then return s, src end end
  return src[1], src
end

function Tracker.Refresh()
  if not frame then return end
  local list = Tracker.List()
  frame:SetShown(#list > 0 and not db().trackerHidden)
  local y = -22
  for i = 1, MAX_LINES do
    local line, e = lines[i], list[i]
    if not e then
      line:Hide()
    else
      local have = countOwned(e.id)
      local s = bestSource(e.id)
      line.itemId, line.source = e.id, s
      line.title:SetText((have > 0 and "|cff00ff00\226\156\147|r " or "") .. itemTitle(e.id))
      local sub
      if have > 0 then
        sub = "|cff00ff00Obtained (" .. have .. ")|r"
      elseif s then
        sub = s.text .. (s.chance and ("  " .. ns.FormatChance(s.chance)) or "")
        local where = ns.Map and ns.Map.SourceWhere(s)
        if where then sub = sub .. " - " .. where end
      else
        sub = "|cff999999Source unknown|r"
      end
      line.sub:SetText(sub)
      line:ClearAllPoints()
      line:SetPoint("TOPLEFT", 8, y)
      line:SetPoint("RIGHT", -8, 0)
      line:Show()
      y = y - 34
    end
  end
  frame:SetHeight(-y + 6)
  updatePins()
end

local function lineOnClick(self, button)
  local id = self.itemId
  if not id then return end
  if button == "RightButton" then
    Tracker.Untrack(id)
  elseif IsShiftKeyDown() then
    local link = select(2, (C_Item and C_Item.GetItemInfo or GetItemInfo)(id))
    if link then
      if ChatFrameUtil and ChatFrameUtil.InsertLink then ChatFrameUtil.InsertLink(link)
      elseif ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
    end
  elseif IsAltKeyDown() then
    if ns.ShowSourcesWindow then ns.ShowSourcesWindow(id) end
  else
    local s = self.source
    local pts = s and ns.Map and ns.Map.SourcePoints(s) or {}
    if #pts > 0 then
      ns.Map.SetWaypoint(ns.Map.NearestPoint(pts), ns.SourceItemName(id))
      ns.Map.ShowItem(id)
    elseif ns.ShowSourcesWindow then
      ns.ShowSourcesWindow(id)
    end
  end
end

local function create()
  frame = CreateFrame("Frame", "ForeverItemsFinderTracker", UIParent)
  frame:SetSize(260, 60)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetClampedToScreen(true)
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, yy = self:GetPoint()
    db().trackerPos = { p, rp, x, yy }
  end)
  local pos = db().trackerPos
  if pos then frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -300, -260) end

  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.35)
  local header = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  header:SetPoint("TOPLEFT", 8, -5)
  header:SetText("Tracked items")
  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetSize(20, 20)
  close:SetPoint("TOPRIGHT", 0, 0)
  close:SetScript("OnClick", function() db().trackerHidden = true; frame:Hide()
    say("tracker hidden, /fif tracker shows it again") end)

  for i = 1, MAX_LINES do
    local line = CreateFrame("Button", nil, frame)
    line:SetHeight(32)
    line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    line:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    line.title = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    line.title:SetPoint("TOPLEFT", 0, -1)
    line.title:SetPoint("RIGHT")
    line.title:SetJustifyH("LEFT")
    line.sub = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line.sub:SetPoint("TOPLEFT", line.title, "BOTTOMLEFT", 10, -2)
    line.sub:SetPoint("RIGHT")
    line.sub:SetJustifyH("LEFT")
    line.sub:SetWordWrap(false)
    line:SetScript("OnClick", lineOnClick)
    line:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetHyperlink("item:" .. self.itemId)
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine("Click: waypoint + map   Alt-click: all sources", 0.5, 0.8, 1)
      GameTooltip:AddLine("Right-click: stop tracking   Shift-click: link", 0.5, 0.8, 1)
      GameTooltip:Show()
    end)
    line:SetScript("OnLeave", function() GameTooltip:Hide() end)
    lines[i] = line
  end
end

function Tracker.Track(id)
  local d = db()
  if d.tracked[id] then return end
  local n = 0
  for _ in pairs(d.tracked) do n = n + 1 end
  if n >= MAX_LINES then say("you can track up to " .. MAX_LINES .. " items"); return end
  d.nextOrder = (d.nextOrder or 0) + 1
  d.tracked[id] = d.nextOrder
  d.trackerHidden = nil
  say("tracking " .. itemTitle(id))
  Tracker.Refresh()
  if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
end

function Tracker.Untrack(id)
  db().tracked[id] = nil
  Tracker.Refresh()
  if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
end

function Tracker.Toggle(id)
  if ns.IsTracked(id) then Tracker.Untrack(id) else Tracker.Track(id) end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
local owned = {}
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    create()
    for _, e in ipairs(Tracker.List()) do owned[e.id] = countOwned(e.id) end
  elseif event == "BAG_UPDATE_DELAYED" then
    for _, e in ipairs(Tracker.List()) do
      local c = countOwned(e.id)
      if c > (owned[e.id] or 0) then
        say("obtained tracked item " .. itemTitle(e.id) .. "! Right-click it in the tracker to stop tracking.")
        if PlaySound and SOUNDKIT and SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01 then
          pcall(PlaySound, SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01)
        end
      end
      owned[e.id] = c
    end
  end
  Tracker.Refresh()
end)

function Tracker.ShowFrame()
  db().trackerHidden = nil
  Tracker.Refresh()
  if frame and #Tracker.List() == 0 then say("nothing tracked yet: /fif track <item name or link>") end
end
