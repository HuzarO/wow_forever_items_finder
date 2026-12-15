-- Search tab: search box (with the power-user text syntax), a filter sidebar,
-- sort controls and the result table.
local _, ns = ...
local W, IU = ns.W, ns.ItemUI

local S = {}
ns.SearchTab = S

local LIMIT = 1000
local SIDEBAR_W = 236
local MAX_STAT_ROWS = 6

local function F() return ns.db.filters end

function S.DefaultFilters()
  return { text = "", category = {}, slots = {}, armor = {}, weapon = {}, quality = {}, stats = {}, sort = "relevance" }
end

-------------------------------------------------------------------------------
-- option lists
-------------------------------------------------------------------------------
local CATEGORY_OPTIONS = {}
for _, c in ipairs(ns.CATEGORIES) do CATEGORY_OPTIONS[#CATEGORY_OPTIONS + 1] = { text = c.text, value = c.key } end

local SLOT_OPTIONS = {}
for _, g in ipairs(ns.SLOT_ORDER) do SLOT_OPTIONS[#SLOT_OPTIONS + 1] = { text = g, value = g } end
SLOT_OPTIONS[#SLOT_OPTIONS + 1] = { text = "Shirt", value = "Shirt" }
SLOT_OPTIONS[#SLOT_OPTIONS + 1] = { text = "Tabard", value = "Tabard" }

local ARMOR_OPTIONS = {}
for _, t in ipairs({ "cloth", "leather", "mail", "plate", "shield", "libram", "idol", "totem" }) do
  ARMOR_OPTIONS[#ARMOR_OPTIONS + 1] = { text = IU.TYPE_NAMES[t], value = t }
end

local WEAPON_OPTIONS = {}
for _, t in ipairs({ "sword1h", "sword2h", "axe1h", "axe2h", "mace1h", "mace2h", "dagger", "fist", "polearm",
  "staff", "bow", "crossbow", "gun", "thrown", "wand", "fishingpole" }) do
  local name = IU.TYPE_NAMES[t]
  if t:match("1h$") then name = name .. " (1H)" elseif t:match("2h$") then name = name .. " (2H)" end
  WEAPON_OPTIONS[#WEAPON_OPTIONS + 1] = { text = name, value = t }
end

local QUALITY_OPTIONS = {}
for q = 0, 7 do
  local n = ns.QUALITY_NAMES[q]
  QUALITY_OPTIONS[#QUALITY_OPTIONS + 1] = { text = n:sub(1, 1):upper() .. n:sub(2), value = q, color = ns.QUALITY_COLORS[q] }
end

local COMMON_STATS = {
  "stamina", "strength", "agility", "intellect", "spirit", "attack_power", "ranged_attack_power", "hit", "crit",
  "spell_power", "spell_damage", "healing", "spell_damage_shadow", "spell_damage_fire", "spell_damage_frost",
  "spell_damage_arcane", "spell_damage_nature", "spell_damage_holy", "spell_hit", "spell_crit", "mp5",
  "defense", "dodge", "parry", "block", "block_value", "armor", "dps",
}

local statOptions
local function StatOptions()
  if statOptions then return statOptions end
  statOptions = {}
  local seen = {}
  for _, k in ipairs(COMMON_STATS) do
    if not ns.StatLabels or ns.StatLabels[k] or k == "dps" or k == "spell_power" then
      statOptions[#statOptions + 1] = { text = IU.StatLabel(k), value = k }
      seen[k] = true
    end
  end
  local rest = {}
  for k, label in pairs(ns.StatLabels or {}) do
    if not seen[k] then rest[#rest + 1] = { text = label, value = k } end
  end
  table.sort(rest, function(a, b) return a.text < b.text end)
  if #rest > 0 then statOptions[#statOptions + 1] = { text = "Other", header = true } end
  for _, o in ipairs(rest) do statOptions[#statOptions + 1] = o end
  return statOptions
end

local CLASS_TOKENS = { [1] = "WARRIOR", [2] = "PALADIN", [3] = "HUNTER", [4] = "ROGUE", [5] = "PRIEST",
  [7] = "SHAMAN", [8] = "MAGE", [9] = "WARLOCK", [11] = "DRUID" }
ns.CLASS_TOKENS = CLASS_TOKENS

local function ClassOptions()
  local out = {}
  for _, id in ipairs(ns.CLASS_ORDER) do
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[CLASS_TOKENS[id]]
    out[#out + 1] = { text = ns.Classes[id].name, value = id, color = cc and cc.colorStr and cc.colorStr:sub(3) or nil }
  end
  return out
end

local function SpecOptions()
  local out = {}
  for i, s in ipairs(ns.Specs[F().classId] or {}) do out[#out + 1] = { text = s.name, value = i } end
  return out
end

-------------------------------------------------------------------------------
-- search
-------------------------------------------------------------------------------
local function ActiveFilterCount(f)
  local n = 0
  for _, k in ipairs({ "category", "slots", "armor", "weapon", "quality" }) do if next(f[k] or {}) then n = n + 1 end end
  for _, k in ipairs({ "lvlMin", "lvlMax", "ilvlMin", "ilvlMax", "classId", "specIndex" }) do if f[k] then n = n + 1 end end
  return n + #(f.stats or {})
end
S.ActiveFilterCount = ActiveFilterCount

local function ValueColumn(q)
  local key = q and q.sortUsed
  if key == "score" then return "Score", "score" end
  if key and key ~= "ilvl" and key ~= "lvl" and key ~= "name" and key ~= "quality" then
    return IU.StatLabel(key), key
  end
  if q and q.spec then return "Score", "score" end
  local st = q and q.stats and q.stats[1]
  if st then return IU.StatLabel(st.key), st.key end
  return nil, nil
end

function S.Run()
  if not S.panel then return end
  local f = F()
  S.UpdateReset()
  local opts = {
    text = f.text, category = f.category, slots = f.slots, armor = f.armor, weapon = f.weapon, quality = f.quality,
    lvlMin = f.lvlMin, lvlMax = f.lvlMax, ilvlMin = f.ilvlMin, ilvlMax = f.ilvlMax,
    classId = f.classId, specIndex = f.specIndex, stats = f.stats, sort = f.sort, asc = f.asc, limit = LIMIT,
  }
  if f.classId then opts.usableLevel = f.lvlMax end
  local nothing = ns.trim(f.text or "") == "" and ActiveFilterCount(f) == 0
  if nothing then
    S.lastQuery = nil
    S.list:SetEntries({})
    S.count:SetText("")
    S.status:SetText("")
    return
  end
  local results, q, total = ns.FilterSearch(opts)
  S.lastQuery = q
  local key = select(2, ValueColumn(q))
  for _, r in ipairs(results) do r.valueKey = key end
  S.list:SetEntries(results)
  S.count:SetText(total == 0 and "|cffff6060No items|r"
    or (total > LIMIT and string.format("Showing %d of |cffffffff%d|r items", LIMIT, total)
    or string.format("|cffffffff%d|r item%s", total, total == 1 and "" or "s")))
  if #q.errors > 0 then
    S.status:SetText("|cffff4040Not understood:|r " .. table.concat(q.errors, " "))
  else
    S.status:SetText("")
  end
  S.sortDrop:Refresh()
end

local pending = 0
function S.Schedule()
  pending = pending + 1
  local token = pending
  if C_Timer and C_Timer.After then
    C_Timer.After(0.2, function() if token == pending then S.Run() end end)
  else
    S.Run()
  end
end

-------------------------------------------------------------------------------
-- sidebar
-------------------------------------------------------------------------------
local controls = {}

local function RefreshControls()
  local f = F()
  for _, c in ipairs(controls) do if c.Refresh then c:Refresh() end end
  S.lvlMin:SetNumber(f.lvlMin); S.lvlMax:SetNumber(f.lvlMax)
  S.ilvlMin:SetNumber(f.ilvlMin); S.ilvlMax:SetNumber(f.ilvlMax)
  if S.box:GetText() ~= (f.text or "") then S.box:SetText(f.text or "") end
  S.RefreshStats()
  S.UpdateReset()
end

function S.UpdateReset()
  local n = ActiveFilterCount(F())
  S.reset:SetText(n > 0 and ("Reset (" .. n .. ")") or "Reset")
end

-- A discrete change (menu pick, add/remove stat, reset) searches right away; only typing is debounced.
-- The search runs before the controls are redrawn so a redraw problem can never block the results.
local function Changed()
  S.Run()
  local ok, err = pcall(RefreshControls)
  if not ok and geterrorhandler then geterrorhandler()(err) end
end

local function setter(key) return function(v) F()[key] = v; Changed() end end
local function getter(key) return function() return F()[key] end end

local function UseMyCharacter()
  local f = F()
  local _, token, classId = UnitClass("player")
  local level = UnitLevel("player")
  if f.classId ~= classId then f.specIndex = nil end
  f.classId = ns.Classes[classId] and classId or nil
  f.lvlMax = level
  Changed()
end

function S.RefreshStats()
  local f = F()
  for i, row in ipairs(S.statRows) do
    local st = f.stats[i]
    row:SetShown(st ~= nil)
    if st then
      row.drop:Refresh()
      row.min:SetNumber(st.min)
    end
  end
  local n = #f.stats
  S.addStat:ClearAllPoints()
  if n == 0 then
    S.addStat:SetPoint("TOPLEFT", S.statsHeader, "BOTTOMLEFT", 0, -8)
  else
    S.addStat:SetPoint("TOPLEFT", S.statRows[n], "BOTTOMLEFT", 0, -4)
  end
  S.addStat:SetEnabled(n < MAX_STAT_ROWS)
  S.sidebarBody:SetHeight(S.statsTop + 30 + n * 26 + 40)
end

local function StatRow(parent, i)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(SIDEBAR_W - 24, 22)
  row.drop = W.Dropdown(row, 132, {
    options = StatOptions,
    get = function() return F().stats[i] and F().stats[i].key end,
    set = function(v) if F().stats[i] and v then F().stats[i].key = v; Changed() end end,
    menuWidth = 190, perColumn = 24,
  })
  row.drop:SetPoint("LEFT", 0, 0)
  local ge = W.Text(row, "GameFontDisableSmall", ">=")
  ge:SetPoint("LEFT", row.drop, "RIGHT", 4, 0)
  row.min = W.NumberBox(row, 34, "any", function(n)
    if F().stats[i] then F().stats[i].min = n; S.Schedule() end
  end)
  row.min:SetPoint("LEFT", ge, "RIGHT", 6, 0)
  local x = W.IconButton(row, "Interface\\Buttons\\UI-StopButton", 14, function()
    table.remove(F().stats, i); Changed()
  end)
  x:SetPoint("LEFT", row.min, "RIGHT", 4, 0)
  W.Tooltip(x, "Remove this stat filter")
  W.Tooltip(row.min, "Minimum value", { "Leave empty to require any amount of this stat." })
  return row
end

local function CreateSidebar(p)
  local side = W.Panel(p, "Frame", 0.55)
  side:SetPoint("TOPLEFT", 10, -64)
  side:SetPoint("BOTTOMLEFT", 10, 30)
  side:SetWidth(SIDEBAR_W)

  local scroll = CreateFrame("ScrollFrame", nil, side)
  scroll:SetPoint("TOPLEFT", 8, -8)
  scroll:SetPoint("BOTTOMRIGHT", -6, 8)
  local body = CreateFrame("Frame", nil, scroll)
  body:SetSize(SIDEBAR_W - 14, 600)
  scroll:SetScrollChild(body)
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, delta)
    local max = math.max(0, (body:GetHeight() or 0) - (self:GetHeight() or 0))
    self:SetVerticalScroll(math.min(max, math.max(0, (self:GetVerticalScroll() or 0) - delta * 30)))
  end)
  S.sidebarBody = body

  local y = 0
  local function section(title)
    local h = W.Header(body, title)
    h:SetPoint("TOPLEFT", 0, y)
    y = y - 18
    return h
  end
  local function drop(title, width, cfg)
    section(title)
    local d = W.Dropdown(body, width or (SIDEBAR_W - 26), cfg)
    d:SetPoint("TOPLEFT", 0, y)
    controls[#controls + 1] = d
    y = y - 32
    return d
  end

  local cat = drop("Category", nil, { multi = true, any = "All items", options = function() return CATEGORY_OPTIONS end,
    get = getter("category"), set = setter("category"), menuWidth = 150 })
  W.Tooltip(cat, "Category", { "Every item in the game is searched: gear, consumables, bags, reagents,",
    "trade goods, recipes, quest items, keys and the rest. Pick categories to narrow it down.",
    "Slot, armor, weapon and stat filters only match gear." })
  drop("Slot", nil, { multi = true, any = "Any slot", options = function() return SLOT_OPTIONS end,
    get = getter("slots"), set = setter("slots"), menuWidth = 130 })
  drop("Armor type", nil, { multi = true, any = "Any armor", options = function() return ARMOR_OPTIONS end,
    get = getter("armor"), set = setter("armor") })
  drop("Weapon type", nil, { multi = true, any = "Any weapon", options = function() return WEAPON_OPTIONS end,
    get = getter("weapon"), set = setter("weapon"), menuWidth = 140, perColumn = 8 })
  drop("Quality", nil, { multi = true, any = "Any quality", options = function() return QUALITY_OPTIONS end,
    get = getter("quality"), set = setter("quality") })

  local function range(title, minKey, maxKey)
    section(title)
    local a = W.NumberBox(body, 44, "min", function(n) F()[minKey] = n; S.Schedule(); S.UpdateReset() end)
    a:SetPoint("TOPLEFT", 6, y)
    local dash = W.Text(body, "GameFontDisableSmall", "to")
    dash:SetPoint("LEFT", a, "RIGHT", 8, 0)
    local b = W.NumberBox(body, 44, "max", function(n) F()[maxKey] = n; S.Schedule(); S.UpdateReset() end)
    b:SetPoint("LEFT", dash, "RIGHT", 12, 0)
    y = y - 32
    return a, b
  end
  S.lvlMin, S.lvlMax = range("Required level", "lvlMin", "lvlMax")
  S.ilvlMin, S.ilvlMax = range("Item level", "ilvlMin", "ilvlMax")

  section("Class and spec")
  local cls = W.Dropdown(body, 104, { any = "Any class", options = ClassOptions, get = getter("classId"),
    set = function(v)
      if F().classId ~= v then F().specIndex = nil end
      F().classId = v
      Changed()
    end })
  cls:SetPoint("TOPLEFT", 0, y)
  controls[#controls + 1] = cls
  local spec = W.Dropdown(body, SIDEBAR_W - 26 - 108, { any = "Any spec", options = SpecOptions,
    get = getter("specIndex"), set = setter("specIndex") })
  spec:SetPoint("LEFT", cls, "RIGHT", 4, 0)
  controls[#controls + 1] = spec
  W.Tooltip(cls, "Class", { "Hides items this class cannot equip.",
    "With a maximum required level set, armor that needs a higher level (plate/mail at 40) is hidden too." })
  W.Tooltip(spec, "Spec", { "Adds a score column using the spec's stat weights (Classes.lua) and sorts by it." })
  y = y - 26
  local me = W.Button(body, "Use my character", SIDEBAR_W - 26, UseMyCharacter, 20)
  me:SetPoint("TOPLEFT", 0, y)
  W.Tooltip(me, "Use my character", { "Sets class to yours and the maximum required level to your level." })
  y = y - 32

  S.statsTop = -y
  S.statsHeader = section("Stats")
  S.statRows = {}
  for i = 1, MAX_STAT_ROWS do
    local row = StatRow(body, i)
    row:SetPoint("TOPLEFT", 0, y - (i - 1) * 26)
    S.statRows[i] = row
  end
  S.addStat = W.Button(body, "+ Add stat filter", SIDEBAR_W - 26, function(self)
    W.ShowMenu(self, StatOptions(), function(key)
      table.insert(F().stats, { key = key })
      Changed()
    end, { width = 190, perColumn = 24 })
  end, 20)
  return side
end

-------------------------------------------------------------------------------
-- tab
-------------------------------------------------------------------------------
local HELP = {
  "Words match the item name.  All filters combine.",
  " ",
  "|cffffd100+shadow|r  item has the stat",
  "|cffffd100shadow>=10  sta>5  hit>=1  dps>40|r",
  "|cffffd100lvl<=40  ilvl>=60  q>=rare  q:epic|r",
  "|cffffd100slot:head  slot:2h  slot:ring  slot:offhand|r",
  "|cffffd100type:cloth  type:sword1h  type:staff|r",
  "|cffffd100type:consumable  type:quest  type:recipe  type:tradegoods|r",
  "|cffffd100class:mage  fx:proc  sort:sp|r",
  " ",
  "Stats: str agi sta int spi sp dmg heal shadow fire frost arcane nature holy",
  "hit crit spellhit spellcrit ap rap def dodge parry block mp5 hp5 armor dps fr nr sr ar",
  " ",
  "Rows: click = details, Shift-click = link, Ctrl-click = preview, right-click = menu.",
}

function S.Create(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints()
  S.panel = p

  -- search box
  local ok, box = pcall(CreateFrame, "EditBox", "ForeverItemsFinderSearchBox", p, "SearchBoxTemplate")
  if not ok or not box then box = CreateFrame("EditBox", nil, p, "InputBoxTemplate") end
  box:SetHeight(22)
  box:SetPoint("TOPLEFT", 18, -32)
  box:SetPoint("RIGHT", p, "RIGHT", -230, 0)
  box:SetAutoFocus(false)
  local instr = rawget(box, "Instructions")
  if type(instr) == "table" then instr:SetText("Search any item, e.g.  robe   or   shadow>=20 slot:head") end
  box:HookScript("OnTextChanged", function(self, user)
    if user or (self:GetText() or "") == "" then
      local t = self:GetText() or ""
      if t ~= F().text then F().text = t; S.Schedule() end
    end
  end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus(); S.Run() end)
  box:HookScript("OnEscapePressed", function(self) self:ClearFocus() end)
  S.box = box

  local help = W.Button(p, "?", 24, nil)
  help:SetPoint("LEFT", box, "RIGHT", 6, 0)
  W.Tooltip(help, "Search syntax (power users)", HELP)

  local clear = W.Button(p, "Clear", 80, function()
    F().text = ""
    box:SetText("")
    box:ClearFocus()
    S.Run()
  end)
  clear:SetPoint("LEFT", help, "RIGHT", 4, 0)
  W.Tooltip(clear, "Clear the search text", { "Filters stay as they are." })

  S.reset = W.Button(p, "Reset", 100, function()
    ns.db.filters = S.DefaultFilters()
    RefreshControls()
    S.Run()
  end)
  S.reset:SetPoint("LEFT", clear, "RIGHT", 4, 0)
  W.Tooltip(S.reset, "Reset all filters", { "Clears the search text, every filter and the sort order." })

  CreateSidebar(p)

  -- sort bar
  local sortLabel = W.Text(p, "GameFontNormalSmall", "Sort by")
  sortLabel:SetPoint("TOPLEFT", SIDEBAR_W + 20, -70)
  S.sortDrop = W.Dropdown(p, 140, {
    options = function()
      local out = {}
      for _, s in ipairs(ns.SORT_KEYS) do out[#out + 1] = { text = s.text, value = s.key } end
      out[#out + 1] = { text = "Stat", header = true }
      for i = 1, math.min(#StatOptions(), 30) do
        local o = StatOptions()[i]
        if not o.header then out[#out + 1] = o end
      end
      return out
    end,
    get = function() return F().sort or "relevance" end,
    set = function(v) F().sort = v or "relevance"; F().asc = nil; Changed() end,
    menuWidth = 170, perColumn = 20,
  })
  S.sortDrop:SetPoint("LEFT", sortLabel, "RIGHT", 6, 0)
  controls[#controls + 1] = S.sortDrop
  -- Scroll-bar arrow buttons: the arrow art is centered in the texture, unlike inline text arrows.
  local dir = CreateFrame("Button", nil, p)
  dir:SetSize(24, 24)
  dir:SetScript("OnClick", function()
    local q = S.lastQuery
    local asc = q and q.ascUsed or false
    F().asc = not asc
    S.Run()
  end)
  dir:SetPoint("LEFT", S.sortDrop, "RIGHT", 2, 0)
  function dir:SetAscending(asc)
    local base = asc and "Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-" or "Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-"
    self:SetNormalTexture(base .. "Up")
    self:SetPushedTexture(base .. "Down")
    self:SetDisabledTexture(base .. "Disabled")
    self:SetHighlightTexture(base .. "Highlight", "ADD")
  end
  dir:SetAscending(false)
  W.Tooltip(dir, "Reverse sort order")
  S.dir = dir

  S.count = W.Text(p, "GameFontNormalSmall", nil, "RIGHT")
  S.count:SetPoint("RIGHT", p, "RIGHT", -16, 0)
  S.count:SetPoint("TOP", sortLabel, "TOP", 0, 0)

  S.list = ns.ResultList.Create(p, {
    onSelect = function(e) if e then ns.Detail.Show(e) else ns.Detail.Close() end end,
    onSort = function(key)
      local q = S.lastQuery
      if q and q.sortUsed == key then F().asc = not q.ascUsed else F().sort = key; F().asc = nil end
      Changed()
    end,
    sortKey = function() return S.lastQuery and S.lastQuery.sortUsed end,
    sortAsc = function() return S.lastQuery and S.lastQuery.ascUsed end,
    valueColumn = function() return ValueColumn(S.lastQuery) end,
    valueText = function(e)
      local key = e.valueKey
      if not key then return "" end
      if key == "score" then return e.score and string.format("|cffffd100%.1f|r", e.score) or "" end
      local v = ns.StatValue(e.item, key)
      return "|cff1eff00" .. (math.floor(v) == v and tostring(v) or string.format("%.1f", v)) .. "|r"
    end,
    emptyText = function()
      if S.lastQuery then return "No items match.  Loosen a filter or press Reset." end
      return "Type a name or pick filters on the left.  Every item in the game is searched, not only gear.\n\n|cff888888Example: Slot Head, Armor Cloth, Stats Shadow Spell Damage at least 20.|r"
    end,
  })
  S.list:SetPoint("TOPLEFT", SIDEBAR_W + 16, -86)
  S.list:SetPoint("BOTTOMRIGHT", -10, 30)

  S.status = W.Text(p, "GameFontDisableSmall", nil, "RIGHT")
  S.status:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -28, 12)

  p:SetScript("OnShow", function() RefreshControls(); S.Run() end)
  RefreshControls()
  return p
end

--- Update the direction arrow on the sort button after each run.
local origRun = S.Run
function S.Run()
  origRun()
  if S.dir then
    local asc = S.lastQuery and S.lastQuery.ascUsed
    S.dir:SetAscending(asc)
  end
end

--- Set the text query from outside (slash command).
function S.SetText(text)
  F().text = text or ""
  if S.box then S.box:SetText(F().text) end
  S.Run()
end
