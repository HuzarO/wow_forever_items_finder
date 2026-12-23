-- Best gear tab: top items per slot for a class, spec and level.
local _, ns = ...
local W = ns.W

local B = {}
ns.BestTab = B

local function db() return ns.db end

function B.Run()
  if not B.panel then return end
  local classId, specIndex = db().class, db().spec or 1
  local level = tonumber(B.level:GetText() or "")
  B.classDrop:Refresh()
  B.specDrop:Refresh()
  B.perDrop:Refresh()
  local spec = ns.Specs[classId] and ns.Specs[classId][specIndex]
  if not spec then B.list:SetEntries({}); return end
  local entries = {}
  for _, g in ipairs(ns.BestGear(classId, specIndex, level, db().perSlot)) do
    entries[#entries + 1] = { header = g.group }
    for _, r in ipairs(g.items) do entries[#entries + 1] = r end
  end
  B.list:SetEntries(entries)
end

function B.UsePlayer()
  local _, _, classId = UnitClass("player")
  if db().class ~= classId then db().spec = 1 end
  db().class = ns.Classes[classId] and classId or db().class
  if B.level then B.level:SetNumber(UnitLevel("player") or 60) end
end

function B.Create(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints()
  B.panel = p

  local function label(text, anchor, x)
    local fs = W.Text(p, "GameFontNormalSmall", text)
    if anchor then fs:SetPoint("LEFT", anchor, "RIGHT", x or 12, 0) else fs:SetPoint("TOPLEFT", 18, -36) end
    return fs
  end

  local l1 = label("Class")
  B.classDrop = W.Dropdown(p, 120, {
    options = function()
      local out = {}
      for _, id in ipairs(ns.CLASS_ORDER) do
        local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[ns.CLASS_TOKENS[id]]
        out[#out + 1] = { text = ns.Classes[id].name, value = id, color = cc and cc.colorStr and cc.colorStr:sub(3) or nil }
      end
      return out
    end,
    get = function() return db().class end,
    set = function(v) if db().class ~= v then db().spec = 1 end; db().class = v; B.Run() end,
    placeholder = "Class",
  })
  B.classDrop:SetPoint("LEFT", l1, "RIGHT", 6, 0)

  local l2 = label("Spec", B.classDrop)
  B.specDrop = W.Dropdown(p, 130, {
    options = function()
      local out = {}
      for i, s in ipairs(ns.Specs[db().class] or {}) do out[#out + 1] = { text = s.name, value = i } end
      return out
    end,
    get = function() return db().spec end,
    set = function(v) db().spec = v; B.Run() end,
    placeholder = "Spec",
  })
  B.specDrop:SetPoint("LEFT", l2, "RIGHT", 6, 0)

  local l3 = label("Level", B.specDrop)
  B.level = W.NumberBox(p, 36, "60", function() B.Run() end)
  B.level:SetMaxLetters(2)
  B.level:SetPoint("LEFT", l3, "RIGHT", 10, 0)

  local l4 = label("Per slot", B.level)
  B.perDrop = W.Dropdown(p, 50, {
    options = function()
      local out = {}
      for i = 1, 10 do out[i] = { text = tostring(i), value = i } end
      return out
    end,
    get = function() return db().perSlot end,
    set = function(v) db().perSlot = v or 3; B.Run() end,
  })
  B.perDrop:SetPoint("LEFT", l4, "RIGHT", 6, 0)

  local me = W.Button(p, "My character", 110, function() B.UsePlayer(); B.Run() end)
  me:SetPoint("LEFT", B.perDrop, "RIGHT", 12, 0)
  W.Tooltip(me, "Use my character", { "Your class and level." })

  local hint = W.Text(p, "GameFontDisableSmall",
    "Top items per slot by weighted stats (weights live in Classes.lua). Click an item for details, Shift-click to link it in chat.")
  hint:SetPoint("TOPLEFT", 20, -66)

  B.list = ns.ResultList.Create(p, {
    onSelect = function(e) if e then ns.Detail.Show(e) else ns.Detail.Close() end end,
    valueColumn = function() return "Score" end,
    valueText = function(e) return e.score and string.format("|cffffd100%.1f|r", e.score) or "" end,
    emptyText = function() return "Pick a class and spec." end,
  })
  B.list:SetPoint("TOPLEFT", 10, -86)
  B.list:SetPoint("BOTTOMRIGHT", -10, 30)

  p:SetScript("OnShow", function() B.Run() end)
  return p
end
