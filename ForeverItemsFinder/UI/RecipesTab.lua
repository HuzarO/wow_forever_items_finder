-- Recipes tab: every profession recipe on WoW: Forever, split by profession and category,
-- with reagents (and how many you have), required skill, and where to learn it
-- (trainers, recipe items from vendors, drops and quests) with map pins and waypoints.
local _, ns = ...
local W = ns.W

local T = {}
ns.RecipesTab = T

local ROW_H = 22
local DEFAULT_ICON = 134400
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t"

local function RDB() return ns.RecipeDB end
local function F()
  local ui = RDB().Store().ui
  return ui
end

local function itemIcon(id)
  if not id then return DEFAULT_ICON end
  if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) or DEFAULT_ICON end
  if GetItemIcon then return GetItemIcon(id) or DEFAULT_ICON end
  return DEFAULT_ICON
end

local function recipeIcon(r)
  if r.c then return itemIcon(r.c) end
  return RDB().PROF_ICONS[r.p] or DEFAULT_ICON
end

local function qualityColor(id)
  local q
  if id and ns.Items and ns.Items[id] then q = ns.Items[id].q end
  if not q and id and C_Item and C_Item.GetItemQualityByID then q = C_Item.GetItemQualityByID(id) end
  return (q and ns.QUALITY_COLORS and ns.QUALITY_COLORS[q]) or "ffffff"
end

local function showRecipeTooltip(owner, key)
  local r = RDB().Get(key)
  if not r then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if r.c and GameTooltip.SetItemByID then
    GameTooltip:SetItemByID(r.c)
  elseif key > 0 and GameTooltip.SetSpellByID then
    GameTooltip:SetSpellByID(key)
  else
    GameTooltip:AddLine(r.n)
  end
  GameTooltip:Show()
end

local function itemLink(id)
  local link
  if C_Item and C_Item.GetItemInfo then link = select(2, C_Item.GetItemInfo(id))
  elseif GetItemInfo then link = select(2, GetItemInfo(id)) end
  return link
end

-------------------------------------------------------------------------------
-- map
-------------------------------------------------------------------------------
local function showOnMap(title, sources, waypoint)
  local Map = ns.Map
  if not Map then return false end
  local entries, all = {}, {}
  for _, src in ipairs(sources) do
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
  if waypoint then Map.SetWaypoint(target, title) end
  return true
end
T.ShowOnMap = showOnMap

-------------------------------------------------------------------------------
-- list
-------------------------------------------------------------------------------
local function CreateList(p)
  local list = W.Panel(p, "Frame", 0.55)
  list.rows, list.keys, list.offset, list.visible = {}, {}, 0, 0

  list.body = CreateFrame("Frame", nil, list)
  list.body:SetPoint("TOPLEFT", 4, -4)
  list.body:SetPoint("BOTTOMRIGHT", -20, 4)

  list.empty = W.Text(list, "GameFontDisable", nil, "CENTER")
  list.empty:SetPoint("CENTER", list.body, "CENTER", 0, 20)
  list.empty:SetWidth(300)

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
  list:SetScript("OnMouseWheel", function(_, delta)
    local maxOffset = math.max(0, #list.keys - list.visible)
    list.offset = math.min(maxOffset, math.max(0, list.offset - delta * 3))
    list:Refresh()
  end)

  local function CreateRow(i)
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
    row.learn = W.Text(row, "GameFontHighlightSmall", nil, "RIGHT")
    row.learn:SetWidth(120)
    row.learn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.learn:SetWordWrap(false)
    row.skill = W.Text(row, "GameFontHighlightSmall", nil, "RIGHT")
    row.skill:SetWidth(30)
    row.skill:SetPoint("RIGHT", row.learn, "LEFT", -6, 0)
    row.name = W.Text(row, "GameFontNormalSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.skill, "LEFT", -6, 0)
    row.name:SetWordWrap(false)
    row:SetScript("OnEnter", function(self) if self.key then showRecipeTooltip(self, self.key) end end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self)
      if not self.key then return end
      local r = RDB().Get(self.key)
      if IsShiftKeyDown() and r and r.c then
        local link = itemLink(r.c)
        if link and ns.ItemUI then ns.ItemUI.InsertLink(link) end
        return
      end
      T.Select(self.key)
    end)
    list.rows[i] = row
    return row
  end

  function list:Layout()
    local h = self.body:GetHeight() or 0
    local n = math.max(1, math.floor(h / ROW_H))
    for i = #self.rows + 1, n do CreateRow(i) end
    self.visible = n
    self:Refresh()
  end
  list.body:SetScript("OnSizeChanged", function() list:Layout() end)
  list:SetScript("OnShow", function() list:Layout() end)

  function list:SetKeys(keys)
    self.keys = keys or {}
    self.offset = 0
    self:Layout()
  end

  function list:Refresh()
    local keys = self.keys
    local maxOffset = math.max(0, #keys - self.visible)
    if self.offset > maxOffset then self.offset = maxOffset end
    self.bar:SetMinMaxValues(0, maxOffset)
    self.bar:SetValue(self.offset)
    self.bar:SetShown(maxOffset > 0)
    self.empty:SetText(#keys == 0 and (ns.Recipes and "No recipe matches these filters." or
      "Recipe data is missing (Data\\Recipes.lua).") or "")
    for i, row in ipairs(self.rows) do
      local key = i <= self.visible and keys[i + self.offset] or nil
      row.key = key
      local r = key and RDB().Get(key)
      if not r then
        row:Hide()
      else
        row.icon:SetTexture(recipeIcon(r))
        local known = RDB().IsKnown(key)
        row.name:SetText("|cff" .. qualityColor(r.c) .. r.n .. "|r" .. (known and (" " .. CHECK) or "")
          .. (r.new and " |cff33ff99(Forever)|r" or ""))
        local mine, need = RDB().MySkill(r.p), RDB().SkillOf(key)
        local sc = "ffffff"
        if mine and need then sc = (need <= mine) and "40ff40" or "ff6060" end
        row.skill:SetText(need and ("|cff" .. sc .. need .. "|r") or "|cff999999?|r")
        row.learn:SetText(RDB().LearnSummary(key))
        row.sel:SetShown(T.selected == key)
        row.stripe:SetColorTexture(1, 1, 1, ((i + self.offset) % 2 == 0) and 0.035 or 0)
        row:Show()
      end
    end
  end
  return list
end

-------------------------------------------------------------------------------
-- detail panel
-------------------------------------------------------------------------------
local function CreateDetail(p)
  local d = W.Panel(p, "Frame", 0.55)

  local icon = CreateFrame("Button", nil, d)
  icon:SetSize(36, 36)
  icon:SetPoint("TOPLEFT", 10, -10)
  icon.tex = icon:CreateTexture(nil, "ARTWORK")
  icon.tex:SetAllPoints()
  icon.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  icon:SetScript("OnEnter", function(self) if T.selected then showRecipeTooltip(self, T.selected) end end)
  icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
  icon:SetScript("OnClick", function()
    local r = T.selected and RDB().Get(T.selected)
    if r and r.c and IsShiftKeyDown() then
      local link = itemLink(r.c)
      if link and ns.ItemUI then ns.ItemUI.InsertLink(link) end
    end
  end)
  d.icon = icon
  d.name = W.Text(d, "GameFontNormalLarge")
  d.name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
  d.name:SetPoint("RIGHT", d, "RIGHT", -10, 0)
  d.name:SetWordWrap(false)
  d.sub = W.Text(d, "GameFontHighlightSmall")
  d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -3)
  d.sub:SetPoint("RIGHT", d, "RIGHT", -10, 0)

  -- buttons
  d.mapAll = W.Button(d, "Show on map", 100, function()
    local key = T.selected
    if key then showOnMap(RDB().Get(key).n, RDB().HowToLearn(key), true) end
  end)
  d.mapAll:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", -2, -8)
  W.Tooltip(d.mapAll, "Where to learn it", { "Pins every trainer, vendor and drop on the world map",
    "and sets a waypoint to the closest one." })
  d.track = W.Button(d, "Track", 80, function()
    local r = T.selected and RDB().Get(T.selected)
    local ri = r and T.RecipeItem(T.selected)
    if ri and ns.Tracker then ns.Tracker.Toggle(ri); T.ShowDetail() end
  end)
  d.track:SetPoint("LEFT", d.mapAll, "RIGHT", 4, 0)
  W.Tooltip(d.track, "Track the recipe item", { "Adds the pattern, plans or formula to the tracker like a quest,",
    "with its vendors and drops pinned on the map." })
  d.link = W.Button(d, "Link", 60, function()
    local r = T.selected and RDB().Get(T.selected)
    local link = r and r.c and itemLink(r.c)
    if link and ns.ItemUI then ns.ItemUI.InsertLink(link) end
  end)
  d.link:SetPoint("LEFT", d.track, "RIGHT", 4, 0)
  W.Tooltip(d.link, "Put the crafted item's link in the chat box")

  -- scrollable body
  local scroll = CreateFrame("ScrollFrame", nil, d)
  scroll:SetPoint("TOPLEFT", d.mapAll, "BOTTOMLEFT", 2, -8)
  scroll:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -8, 8)
  local body = CreateFrame("Frame", nil, scroll)
  body:SetSize(300, 10)
  scroll:SetScrollChild(body)
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, delta)
    local max = math.max(0, (body:GetHeight() or 0) - (self:GetHeight() or 0))
    self:SetVerticalScroll(math.min(max, math.max(0, (self:GetVerticalScroll() or 0) - delta * 30)))
  end)
  scroll:SetScript("OnSizeChanged", function(self, w) if w and w > 0 then body:SetWidth(w) end end)
  d.scroll, d.body = scroll, body
  d.pool = {}
  d.empty = W.Text(d, "GameFontDisable", "Pick a recipe on the left.", "CENTER")
  d.empty:SetPoint("CENTER")
  return d
end

-- Reusable line in the detail body: optional icon, text, detail and a Map button.
local function Line(d, i)
  local l = d.pool[i]
  if l then return l end
  l = CreateFrame("Button", nil, d.body)
  l:SetPoint("LEFT", 0, 0)
  l:SetPoint("RIGHT", d.body, "RIGHT", 0, 0)
  l.icon = l:CreateTexture(nil, "ARTWORK")
  l.icon:SetSize(16, 16)
  l.icon:SetPoint("TOPLEFT", 0, -1)
  l.text = W.Text(l, "GameFontHighlightSmall")
  l.text:SetPoint("TOPLEFT", 20, -3)
  l.text:SetPoint("RIGHT", l, "RIGHT", -52, 0)
  l.detail = W.Text(l, "GameFontDisableSmall")
  l.detail:SetPoint("TOPLEFT", l.text, "BOTTOMLEFT", 10, -2)
  l.detail:SetPoint("RIGHT", l, "RIGHT", -52, 0)
  l.map = W.Button(l, "Map", 46, function(self)
    local line = self:GetParent()
    local s = line.source
    if s then showOnMap(line.title or "?", { s }, true) end
  end, 18)
  l.map:SetPoint("TOPRIGHT", 0, 0)
  l:SetScript("OnEnter", function(self)
    if self.itemId then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemId) else GameTooltip:AddLine(self.text:GetText() or "") end
      GameTooltip:Show()
    end
  end)
  l:SetScript("OnLeave", function() GameTooltip:Hide() end)
  l:SetScript("OnClick", function(self)
    if self.itemId then
      if IsShiftKeyDown() then
        local link = itemLink(self.itemId)
        if link and ns.ItemUI then ns.ItemUI.InsertLink(link) end
      elseif ns.ShowSourcesWindow and ns.HasSources and ns.HasSources(self.itemId) then
        ns.ShowSourcesWindow(self.itemId)
      end
    end
  end)
  d.pool[i] = l
  return l
end

local KIND_COLOR = {
  boss = "ff8040", drop = "ffd100", object = "ffd100", world = "bbbbbb", vendor = "40c0ff", quest = "ffff40",
  craft = "40ff80", container = "ffd100", trainer = "40ff80", recipe = "ffffff", starter = "bbbbbb", unknown = "999999",
}
local KIND_ICON = {
  trainer = "Interface\\Icons\\INV_Misc_Book_09", vendor = "Interface\\Icons\\INV_Misc_Coin_01",
  drop = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", boss = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
  quest = "Interface\\GossipFrame\\AvailableQuestIcon", object = "Interface\\Icons\\INV_Box_01",
  world = "Interface\\Icons\\INV_Misc_Bag_10", container = "Interface\\Icons\\INV_Box_01",
  starter = "Interface\\Icons\\INV_Misc_Note_01", unknown = "Interface\\Icons\\INV_Misc_QuestionMark",
}

--- The recipe item to track for a recipe (Classic-DB or seen in game), or nil.
function T.RecipeItem(key)
  local r = RDB().Get(key)
  if not r then return nil end
  if r.ri and r.ri[1] then return r.ri[1] end
  for _, s in ipairs(RDB().HowToLearn(key)) do
    if s.kind == "recipe" and s.item then return s.item end
  end
end

function T.ShowDetail()
  local d = T.detail
  if not d then return end
  local key = T.selected
  local r = key and RDB().Get(key)
  for _, l in ipairs(d.pool) do l:Hide() end
  d.icon:SetShown(r ~= nil)
  d.mapAll:SetShown(r ~= nil)
  d.track:SetShown(r ~= nil)
  d.link:SetShown(r ~= nil)
  d.empty:SetShown(r == nil)
  if not r then d.name:SetText(""); d.sub:SetText(""); return end

  d.icon.tex:SetTexture(recipeIcon(r))
  d.name:SetText("|cff" .. qualityColor(r.c) .. r.n .. "|r")
  local need = RDB().SkillOf(key)
  local bits = { RDB().ProfName(r.p) .. (need and (" " .. need) or "") }
  bits[#bits + 1] = RDB().Category(key)
  if r.cc then
    bits[#bits + 1] = "makes " .. (type(r.cc) == "table" and (r.cc[1] .. "-" .. r.cc[2]) or r.cc)
  end
  if RDB().IsKnown(key) then bits[#bits + 1] = "|cff40ff40known|r" end
  if r.new then bits[#bits + 1] = "|cff33ff99new in Forever|r" end
  d.sub:SetText(table.concat(bits, "   "))
  local ri = T.RecipeItem(key)
  d.track:SetEnabled(ri ~= nil and ns.Tracker ~= nil)
  d.track:SetText((ri and ns.IsTracked and ns.IsTracked(ri)) and "Untrack" or "Track")
  d.link:SetEnabled(r.c ~= nil)

  local y, n = 0, 0
  local function header(text)
    n = n + 1
    local l = Line(d, n)
    l.source, l.itemId, l.title = nil, nil, nil
    l.icon:Hide()
    l.map:Hide()
    l.text:ClearAllPoints()
    l.text:SetPoint("TOPLEFT", 0, -3)
    l.text:SetPoint("RIGHT", l, "RIGHT", -4, 0)
    l.text:SetText("|cffffd100" .. text .. "|r")
    l.detail:SetText("")
    l:SetHeight(18)
    l:ClearAllPoints()
    l:SetPoint("TOPLEFT", 0, -y)
    l:SetPoint("RIGHT", d.body, "RIGHT", 0, 0)
    l:Show()
    y = y + 20
  end
  local function line(text, opts)
    opts = opts or {}
    n = n + 1
    local l = Line(d, n)
    l.source, l.itemId, l.title = opts.source, opts.item, r.n
    l.icon:SetShown(opts.icon ~= nil)
    if opts.icon then l.icon:SetTexture(opts.icon) end
    l.text:ClearAllPoints()
    l.text:SetPoint("TOPLEFT", opts.icon and 20 or 6, -3)
    l.text:SetPoint("RIGHT", l, "RIGHT", -52, 0)
    l.text:SetText(text)
    local detail = opts.detail and table.concat(opts.detail, "\n") or ""
    l.detail:SetText(detail)
    l.map:SetShown(opts.source ~= nil and opts.source.loc ~= nil)
    local h = math.max(18, (l.text:GetStringHeight() or 12) + 6)
    if detail ~= "" then h = h + (l.detail:GetStringHeight() or 12) + 2 end
    l:SetHeight(h)
    l:ClearAllPoints()
    l:SetPoint("TOPLEFT", 0, -y)
    l:SetPoint("RIGHT", d.body, "RIGHT", 0, 0)
    l:Show()
    y = y + h + 2
  end

  -- reagents
  local reagents = RDB().Reagents(key)
  if #reagents > 0 then
    header("Reagents")
    for _, rg in ipairs(reagents) do
      local enough = rg.have >= rg.count
      line(string.format("%dx %s  |cff%s(you have %d)|r", rg.count, rg.name, enough and "40ff40" or "ff8080", rg.have),
        { icon = itemIcon(rg.id), item = rg.id })
    end
  end
  local extra = {}
  if r.tl then
    local names = {}
    for _, t in ipairs(r.tl) do names[#names + 1] = ns.SourceItemName(t) end
    extra[#extra + 1] = "Tools: " .. table.concat(names, ", ")
  end
  if r.fo then extra[#extra + 1] = "Needs: " .. r.fo end
  if #extra > 0 then line("|cffcccccc" .. table.concat(extra, "    ") .. "|r") end

  -- how to learn
  header("How to learn it")
  for _, s in ipairs(RDB().HowToLearn(key)) do
    local text = "|cff" .. (KIND_COLOR[s.kind] or "ffffff") .. s.text .. "|r"
    if s.chance then text = text .. "  |cffffffff" .. ns.FormatChance(s.chance) .. "|r" end
    local where = ns.Map and s.loc and ns.Map.SourceWhere(s)
    if where then text = text .. "  |cffaaaaaa" .. where .. "|r" end
    if s.learned then text = text .. "  |cff33ff99(seen on Forever)|r" end
    if s.recipeItem then text = "   " .. text end
    line(text, { icon = s.kind == "recipe" and itemIcon(s.item) or KIND_ICON[s.kind], source = s.loc and s or nil,
      detail = s.detail, item = s.kind == "recipe" and s.item or nil })
  end
  d.body:SetHeight(math.max(10, y))
  d.scroll:SetVerticalScroll(0)
end

function T.Select(key)
  T.selected = key
  if T.list then T.list:Refresh() end
  T.ShowDetail()
end

-------------------------------------------------------------------------------
-- filters
-------------------------------------------------------------------------------
local TAGS = { "trainer", "vendor", "drop", "quest", "starter", "unknown" }

function T.Run()
  if not T.panel then return end
  local f = F()
  for _, dd in ipairs({ T.profDrop, T.catDrop, T.tagDrop }) do dd:Refresh() end
  local keys = RDB().Filter({ prof = f.prof, cat = f.cat, tag = f.tag, text = f.text, min = f.min, max = f.max,
    canLearn = f.canLearn, hideKnown = f.hideKnown })
  T.list:SetKeys(keys)
  T.count:SetText(string.format("%d recipes", #keys))
  local still = false
  for _, k in ipairs(keys) do if k == T.selected then still = true break end end
  if not still then T.selected = keys[1] end
  T.ShowDetail()
  T.list:Refresh()
end

function T.OnDataChanged()
  if T.panel and T.panel:IsShown() then T.list:Refresh(); T.ShowDetail() end
end

local function defaultProfession()
  local mine = RDB().MyProfessions()
  for _, m in ipairs(mine) do
    for _, p in ipairs(RDB().PROF_ORDER) do if p == m.p and p ~= 186 and p ~= 182 and p ~= 393 then return p end end
  end
  return mine[1] and mine[1].p or 171
end

function T.Create(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints()
  T.panel = p
  local f = F()
  if f.prof == nil and not f.allProf then f.prof = defaultProfession() end

  local ok, box = pcall(CreateFrame, "EditBox", "ForeverItemsFinderRecipeSearch", p, "SearchBoxTemplate")
  if not ok or not box then box = CreateFrame("EditBox", nil, p, "InputBoxTemplate") end
  box:SetHeight(22)
  box:SetWidth(190)
  box:SetPoint("TOPLEFT", 18, -32)
  box:SetAutoFocus(false)
  local instr = rawget(box, "Instructions")
  if type(instr) == "table" then instr:SetText("Recipe or reagent name") end
  box:SetText(f.text or "")
  box:HookScript("OnTextChanged", function(self, user)
    if user or (self:GetText() or "") == "" then
      local t = self:GetText() or ""
      if t ~= (F().text or "") then F().text = t; T.Run() end
    end
  end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box:HookScript("OnEscapePressed", function(self) self:ClearFocus() end)
  T.box = box

  T.profDrop = W.Dropdown(p, 170, {
    options = function()
      local counts = RDB().ProfessionCounts()
      local out = {}
      for _, id in ipairs(RDB().PROF_ORDER) do
        if counts[id] then
          local mine = RDB().MySkill(id)
          out[#out + 1] = { text = RDB().ProfName(id) .. (mine and ("  |cff40ff40" .. mine .. "|r") or "")
            .. "  |cff999999" .. counts[id] .. "|r", value = id, icon = RDB().PROF_ICONS[id] }
        end
      end
      return out
    end,
    get = function() return F().prof end,
    set = function(v) F().prof = v; F().allProf = (v == nil) or nil; F().cat = nil; T.Run() end,
    any = "All professions", menuWidth = 200,
  })
  T.profDrop:SetPoint("LEFT", box, "RIGHT", 10, 0)

  T.catDrop = W.Dropdown(p, 160, {
    options = function()
      local out = {}
      for _, c in ipairs(RDB().Categories(F().prof)) do
        out[#out + 1] = { text = c.name .. "  |cff999999" .. c.count .. "|r", value = c.name }
      end
      return out
    end,
    get = function() return F().cat end,
    set = function(v) F().cat = v; T.Run() end,
    any = "All categories", menuWidth = 200,
  })
  T.catDrop:SetPoint("LEFT", T.profDrop, "RIGHT", 6, 0)

  T.tagDrop = W.Dropdown(p, 130, {
    options = function()
      local out = {}
      for _, t in ipairs(TAGS) do
        out[#out + 1] = { text = RDB().TAG_TEXT[t], value = t, color = RDB().TAG_COLOR[t] }
      end
      return out
    end,
    get = function() return F().tag end,
    set = function(v) F().tag = v; T.Run() end,
    any = "Learned anywhere",
  })
  T.tagDrop:SetPoint("LEFT", T.catDrop, "RIGHT", 6, 0)
  W.Tooltip(T.tagDrop, "Where the recipe is learned", { "Trainer, a recipe item sold by a vendor, dropped or given by a quest,",
    "a starter recipe, or unknown (new on Forever and not seen yet)." })

  -- second row
  local sl = W.Text(p, "GameFontNormalSmall", "Skill")
  sl:SetPoint("TOPLEFT", 20, -66)
  T.min = W.NumberBox(p, 36, "min", function(v) F().min = v; T.Run() end)
  T.min:SetPoint("LEFT", sl, "RIGHT", 10, 0)
  T.min:SetNumber(f.min)
  local dash = W.Text(p, "GameFontHighlightSmall", "to")
  dash:SetPoint("LEFT", T.min, "RIGHT", 6, 0)
  T.max = W.NumberBox(p, 36, "max", function(v) F().max = v; T.Run() end)
  T.max:SetPoint("LEFT", dash, "RIGHT", 8, 0)
  T.max:SetNumber(f.max)

  T.canLearn = W.Check(p, "Can learn now", function(self) F().canLearn = self:GetChecked() and true or nil; T.Run() end)
  T.canLearn:SetPoint("LEFT", T.max, "RIGHT", 12, 0)
  T.canLearn:SetChecked(f.canLearn)
  W.Tooltip(T.canLearn, "Can learn now", { "Only recipes you do not know yet and that your current skill allows.",
    "Skill and known recipes are read when you open your profession window." })
  T.hideKnown = W.Check(p, "Hide known", function(self) F().hideKnown = self:GetChecked() and true or nil; T.Run() end)
  T.hideKnown:SetPoint("LEFT", T.canLearn.label, "RIGHT", 12, 0)
  T.hideKnown:SetChecked(f.hideKnown)

  local reset = W.Button(p, "Reset", 70, function()
    local ui = F()
    ui.cat, ui.tag, ui.text, ui.min, ui.max, ui.canLearn, ui.hideKnown = nil, nil, "", nil, nil, nil, nil
    box:SetText("")
    T.min:SetNumber(nil)
    T.max:SetNumber(nil)
    T.canLearn:SetChecked(false)
    T.hideKnown:SetChecked(false)
    T.Run()
  end)
  reset:SetPoint("LEFT", T.hideKnown.label, "RIGHT", 12, 0)
  W.Tooltip(reset, "Reset the filters", { "Keeps the chosen profession." })

  T.count = W.Text(p, "GameFontDisableSmall", "", "RIGHT")
  T.count:SetPoint("TOPRIGHT", -20, -70)

  T.list = CreateList(p)
  T.list:SetPoint("TOPLEFT", 10, -88)
  T.list:SetPoint("BOTTOMLEFT", 10, 30)
  T.list:SetPoint("RIGHT", p, "CENTER", 40, 0)

  T.detail = CreateDetail(p)
  T.detail:SetPoint("TOPLEFT", T.list, "TOPRIGHT", 6, 0)
  T.detail:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -10, 30)

  p:SetScript("OnShow", function() pcall(RDB().ScanSkills); T.Run() end)
  return p
end

--- /fif recipes <text>: search all professions.
function T.Search(text)
  local f = F()
  f.text, f.prof, f.allProf, f.cat = text or "", nil, true, nil
  if T.box then T.box:SetText(f.text) end
  T.Run()
end
