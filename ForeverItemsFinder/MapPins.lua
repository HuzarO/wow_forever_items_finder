-- World map pins and waypoints for item sources.
-- Static data holds world coordinates (yards on continent 0/1); they are converted to
-- zone map coordinates at runtime with C_Map, so no zone tables ship with the addon.
local _, ns = ...

local Map = {}
ns.Map = Map

local PIN_SIZE = 16
local ICONS = {
  drop = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
  object = "Interface\\Icons\\INV_Box_01",
  vendor = "Interface\\Icons\\INV_Misc_Coin_01",
  quest = "Interface\\GossipFrame\\AvailableQuestIcon",
  craft = "Interface\\Icons\\Trade_Tailoring",
  boss = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
  instance = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
  trainer = "Interface\\Icons\\INV_Misc_Book_09",
  gather = "Interface\\Icons\\INV_Misc_Flower_02",
  skin = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01",
}
Map.ICONS = ICONS

-------------------------------------------------------------------------------
-- coordinates
-------------------------------------------------------------------------------
local function mapType(uiMapID)
  local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(uiMapID)
  return info and info.mapType, info
end

-- World position (continent instance id + server x/y) -> uiMapID, x, y (0..1) of the zone.
local zoneCache = {}
local worldToZone
function Map.WorldToZone(continent, wx, wy)
  local key = continent .. ":" .. wx .. ":" .. wy
  local c = zoneCache[key]
  if c == nil then
    local m, x, y = worldToZone(continent, wx, wy)
    c = m and { m, x, y } or false
    zoneCache[key] = c
  end
  if c then return c[1], c[2], c[3] end
end

function worldToZone(continent, wx, wy)
  if not (C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
  local ok, uiMapID, pos = pcall(C_Map.GetMapPosFromWorldPos, continent, CreateVector2D(wx, wy))
  if not ok or not uiMapID or not pos then return nil end
  -- If we got a continent map, look for the zone under that point.
  local mt = mapType(uiMapID)
  local Enum_ = Enum and Enum.UIMapType
  if Enum_ and mt and mt <= Enum_.Continent and C_Map.GetMapInfoAtPosition then
    local px, py = pos:GetXY()
    local zone = C_Map.GetMapInfoAtPosition(uiMapID, px, py)
    if zone and zone.mapID and zone.mapID ~= uiMapID then
      local ok2, _, zpos = pcall(C_Map.GetMapPosFromWorldPos, continent, CreateVector2D(wx, wy), zone.mapID)
      if ok2 and zpos then
        local zx, zy = zpos:GetXY()
        if zx >= 0 and zx <= 1 and zy >= 0 and zy <= 1 then return zone.mapID, zx, zy end
      end
    end
  end
  local x, y = pos:GetXY()
  return uiMapID, x, y
end

function Map.MapName(uiMapID)
  local _, info = mapType(uiMapID)
  return info and info.name
end

-- All pin points of a source: list of { map=uiMapID, x=, y=, label=, kind= }.
function Map.SourcePoints(src)
  local pts = {}
  local loc = src and src.loc
  if not loc then return pts end
  local label = src.text
  if loc.world then
    for _, w in ipairs({ loc.world, loc.world2 }) do
      local p = w.p or {}
      for i = 1, #p, 2 do
        local m, x, y = Map.WorldToZone(w.m, p[i], p[i + 1])
        if m then pts[#pts + 1] = { map = m, x = x, y = y, label = label, kind = src.kind } end
      end
    end
  elseif loc.instance then
    local inst = ns.Instances and ns.Instances[loc.instance]
    -- the game's own entrance position, when the Encounter Journal knows this instance
    local J = ForeverItemsFinderDB and ForeverItemsFinderDB.journal
    local jEntrance
    if J and J.instances and J.entrances then
      for jid, ji in pairs(J.instances) do
        if ji.map == loc.instance and J.entrances[jid] then jEntrance = J.entrances[jid]; break end
      end
    end
    if jEntrance then
      pts[#pts + 1] = { map = jEntrance[1], x = jEntrance[2], y = jEntrance[3], kind = "instance",
        label = label .. "\nEntrance: " .. (inst and inst.n or "instance") }
    elseif inst and inst.e then
      pts[#pts + 1] = { map = inst.e[1], x = inst.e[2], y = inst.e[3], kind = "instance",
        label = label .. "\nEntrance: " .. inst.n }
    elseif inst and inst.m then
      local m, x, y = Map.WorldToZone(inst.m, inst.x, inst.y)
      if m then
        pts[#pts + 1] = { map = m, x = x, y = y, kind = "instance",
          label = label .. "\nEntrance: " .. inst.n }
      end
    end
  elseif loc.ui then
    for _, p in ipairs(loc.ui) do
      pts[#pts + 1] = { map = p[1], x = p[2], y = p[3], label = label, kind = src.kind }
    end
  end
  return pts
end

-- Zone name for a source (first point), cached on the source table.
function Map.SourceWhere(src)
  if src.where then return src.where end
  local pts = Map.SourcePoints(src)
  if pts[1] then src.where = Map.MapName(pts[1].map) end
  return src.where
end

function Map.PlayerPosition()
  if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
  local m = C_Map.GetBestMapForUnit("player")
  local pos = m and C_Map.GetPlayerMapPosition(m, "player")
  if not pos then return m end
  local x, y = pos:GetXY()
  return m, x, y
end

-- Nearest point to the player: same zone first, else the first point.
function Map.NearestPoint(points)
  local pm, px, py = Map.PlayerPosition()
  local best, bestD
  for _, p in ipairs(points) do
    if pm and p.map == pm and px then
      local d = (p.x - px) ^ 2 + (p.y - py) ^ 2
      if not bestD or d < bestD then best, bestD = p, d end
    end
  end
  return best or points[1]
end

-------------------------------------------------------------------------------
-- waypoints
-------------------------------------------------------------------------------
local tomtomUid
function Map.SetWaypoint(p, title)
  if not p then return false end
  local done = false
  if TomTom and TomTom.AddWaypoint then
    if tomtomUid and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, tomtomUid) end
    local ok, uid = pcall(TomTom.AddWaypoint, TomTom, p.map, p.x, p.y,
      { title = title or p.label, persistent = false, minimap = true, world = true, from = "ForeverItemsFinder" })
    if ok then tomtomUid, done = uid, true end
  end
  if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
    local can = not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(p.map)
    if can then
      local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(p.map, p.x, p.y))
      if ok then
        done = true
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
          pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
        end
      end
    end
  end
  local name = Map.MapName(p.map) or "?"
  print(string.format("|cff33ff99Gearscout Forever|r: waypoint %s %.1f, %.1f%s", name, p.x * 100, p.y * 100,
    done and "" or " (no waypoint API, open the map to see the pin)"))
  return done
end

-------------------------------------------------------------------------------
-- pins on the world map
-------------------------------------------------------------------------------
-- Two layers: "focus" (sources of the item you clicked) and "tracked" (all tracked items).
local layers = { focus = {}, tracked = {} }
local pool, used = {}, 0
local canvasFrame

local function pinOnEnter(self)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if self.title then GameTooltip:AddLine(self.title) end
  for line in string.gmatch(self.label or "", "[^\n]+") do GameTooltip:AddLine(line, 1, 1, 1, true) end
  GameTooltip:AddLine("Click: set waypoint", 0.5, 0.8, 1)
  GameTooltip:Show()
end

local function acquire(parent)
  used = used + 1
  local pin = pool[used]
  if not pin then
    pin = CreateFrame("Button", nil, parent)
    pin:SetSize(PIN_SIZE, PIN_SIZE)
    pin.icon = pin:CreateTexture(nil, "OVERLAY")
    pin.icon:SetAllPoints()
    pin.ring = pin:CreateTexture(nil, "BACKGROUND")
    pin.ring:SetPoint("CENTER")
    pin.ring:SetSize(PIN_SIZE + 6, PIN_SIZE + 6)
    pin.ring:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    pin:SetScript("OnEnter", pinOnEnter)
    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pin:SetScript("OnClick", function(self) Map.SetWaypoint(self.point, self.title) end)
    pool[used] = pin
  end
  pin:SetParent(parent)
  pin:SetFrameStrata("HIGH")
  return pin
end

-- Position of point p on displayed map `shown`, or nil.
local function project(p, shown)
  if p.map == shown then return p.x, p.y end
  if C_Map and C_Map.GetMapRectOnMap then
    local ok, l, r, t, b = pcall(C_Map.GetMapRectOnMap, p.map, shown)
    if ok and l and r and (r - l) > 0 then
      return l + p.x * (r - l), t + p.y * (b - t)
    end
  end
end

function Map.RefreshPins()
  for i = 1, used do pool[i]:Hide() end
  used = 0
  if not (WorldMapFrame and WorldMapFrame:IsShown()) then return end
  local canvas = WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas()
  local shown = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
  if not canvas or not shown then return end
  canvasFrame = canvas
  local w, h = canvas:GetWidth(), canvas:GetHeight()
  local scale = 1
  if WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.GetCanvasScale then
    scale = WorldMapFrame.ScrollContainer:GetCanvasScale() or 1
  end
  for _, layer in pairs(layers) do
    for _, entry in ipairs(layer) do
      for _, p in ipairs(entry.points) do
        local x, y = project(p, shown)
        if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
          local pin = acquire(canvas)
          pin:SetScale(1 / scale)
          pin:ClearAllPoints()
          pin:SetPoint("CENTER", canvas, "TOPLEFT", x * w * scale, -y * h * scale)
          pin.icon:SetTexture(entry.icon or ICONS[p.kind] or ICONS.drop)
          pin.title, pin.label, pin.point = entry.title, p.label, p
          pin:Show()
        end
      end
    end
  end
end

local hooked
local function hookMap()
  if hooked or not WorldMapFrame then return end
  hooked = true
  WorldMapFrame:HookScript("OnShow", Map.RefreshPins)
  if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", Map.RefreshPins) end
  local lastScale
  local watcher = CreateFrame("Frame", nil, WorldMapFrame)
  watcher:SetScript("OnUpdate", function()
    local sc = WorldMapFrame.ScrollContainer
    local s = sc and sc.GetCanvasScale and sc:GetCanvasScale()
    if s ~= lastScale then lastScale = s; Map.RefreshPins() end
  end)
end

-- entries: list of { title=, icon=, points={...} }
function Map.SetLayer(name, entries)
  hookMap()
  layers[name] = entries or {}
  Map.RefreshPins()
end

-- Show all sources of an item on the world map and open the map at the best point.
function Map.ShowItem(itemId, onlySource)
  local item = ns.GetItem and ns.GetItem(itemId)
  local title = item and item.n or ns.SourceItemName(itemId)
  local entries, all = {}, {}
  for _, src in ipairs(onlySource and { onlySource } or ns.GetSources(itemId)) do
    local pts = Map.SourcePoints(src)
    if #pts > 0 then
      for _, p in ipairs(pts) do
        if src.chance then p.label = p.label .. "  " .. ns.FormatChance(src.chance) end
        all[#all + 1] = p
      end
      entries[#entries + 1] = { title = title, points = pts }
    end
  end
  Map.SetLayer("focus", entries)
  if #all == 0 then
    print("|cff33ff99Gearscout Forever|r: no map location known for " .. title)
    return false
  end
  local target = Map.NearestPoint(all)
  if WorldMapFrame then
    if not WorldMapFrame:IsShown() then
      if ToggleWorldMap then ToggleWorldMap() else ShowUIPanel(WorldMapFrame) end
    end
    if WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(target.map) end
  end
  Map.RefreshPins()
  return true
end

function Map.ClearFocus() Map.SetLayer("focus", {}) end
