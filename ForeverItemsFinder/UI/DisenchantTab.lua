-- Disenchant tab: the cheapest items to buy or craft that disenchant into a chosen material,
-- priced by ForeverForge Auction and refreshed as its prices change.
local _, ns = ...
local W, IU = ns.W, ns.ItemUI

local T = {}
ns.DisenchantTab = T

local function DE() return ns.Disenchant end
local function F()
  local f = ns.db.disenchant
  if not f then f = { material = DE().NEXUS, minChance = 0.05 }; ns.db.disenchant = f end
  return f
end

local function matItem(id) return ns.GetItem(id) end
local function matName(id)
  local fn = C_Item and C_Item.GetItemInfo or GetItemInfo
  local name = fn and fn(id)
  local item = matItem(id)
  return name or (item and item.n) or ("item " .. id)
end
local function matColor(id)
  local item = matItem(id)
  return item and IU.Color(item) or "ffffff"
end

--- Copper as short text: "36g 45s", "4s 20c".
function T.Money(c)
  if not c then return "|cff999999?|r" end
  local sign = c < 0 and "-" or ""
  c = math.floor(math.abs(c) + 0.5)
  local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local function part(n, color, letter) return n .. "|cff" .. color .. letter .. "|r" end
  if g >= 1000 then return sign .. part(g, "ffd700", "g") end
  if g > 0 then return sign .. part(g, "ffd700", "g") .. " " .. part(s, "c7c7cf", "s") end
  if s > 0 then return sign .. part(s, "c7c7cf", "s") .. " " .. part(cc, "eda55f", "c") end
  return sign .. part(cc, "eda55f", "c")
end
local Money = T.Money

function T.Age(sec)
  if sec < 60 then return "now" end
  if sec < 3600 then return math.floor(sec / 60) .. "m" end
  if sec < 86400 then return math.floor(sec / 3600) .. "h" end
  return math.floor(sec / 86400) .. "d"
end

local function percent(chance)
  local p = chance * 100
  return (p == math.floor(p) and string.format("%d%%", p) or string.format("%.1f%%", p))
end
local function amount(r) return r.min == r.max and tostring(r.min) or (r.min .. " to " .. r.max) end

local function givesText(e)
  local r = e.hit or e.results[1]
  local text = percent(r.chance) .. " for " .. amount(r)
  if e.hit then return text end
  return "|cff" .. matColor(r.id) .. matName(r.id) .. "|r"
end

--- Price or craft cost: white for the cheaper way to get the item, grey for the other one.
local function costText(c, e)
  if c == e.cost then return "|cffffffff" .. Money(c) .. "|r" end
  return "|cff888888" .. Money(c):gsub("|r", "|cff888888") .. "|r"
end

--- Whole gold from 10g up, so a range fits its column.
local function shortMoney(c)
  if c >= 100000 then c = math.floor(c / 10000 + 0.5) * 10000; return (Money(c):gsub(" .*$", "")) end
  return Money(c)
end

--- Cost of one wanted material when the item gives it: "20g - 40g" for 1 to 2 from a 40g item.
--- The chance is left out of these numbers, so they are grey when the material is not certain.
function T.EachText(e)
  if not e.hit then return "" end
  local lo, hi = shortMoney(e.cost / e.hit.max), shortMoney(e.cost / e.hit.min)
  local text = lo == hi and lo or (lo .. " - " .. hi)
  local color = "|cff" .. (e.hit.chance < 1 and "999999" or "ffffff")
  return color .. text:gsub("|r", "|r" .. color) .. "|r"
end

local COLS = { -- right to left
  { key = "seen", width = 36, label = "Seen", sort = "t",
    text = function(e) return not e.t and "" or "|cffaaaaaa" .. T.Age(math.max(0, time() - e.t)) .. "|r" end },
  { key = "qty", width = 40, label = "Listed", sort = "qty", 
    text = function(e) return e.qty > 0 and tostring(e.qty) or "|cff888888none|r" end },
  { key = "profit", width = 76, label = "Profit", sort = "profit", text = function(e)
    if not e.profit then return Money(nil) end
    return (e.profit > 0 and "|cff40ff40+|r" or "") .. Money(e.profit)
  end },
  { key = "each", width = 110, label = "Per material", sort = "each", text = T.EachText },
  { key = "craft", width = 72, label = "Craft", sort = "craft", text = function(e)
    if e.craft then return costText(e.craft, e) end
    return e.recipe and Money(nil) or ""
  end },
  { key = "price", width = 72, label = "Price", sort = "price",
    text = function(e) return e.price and costText(e.price, e) or "" end },
  { key = "gives", width = 130, label = "Gives", align = "LEFT", text = givesText },
  { key = "ilvl", width = 36, label = "iLvl", sort = "ilvl", text = function(e) return tostring(e.item.il or 0) end },
}

local function tooltip(owner, e)
  IU.ShowTooltip(owner, e.id)
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("Disenchants into")
  for _, r in ipairs(e.results) do
    local p = T.prices and T.prices[r.id]
    GameTooltip:AddDoubleLine(string.format("|cff%s%s|r  %s, %s", matColor(r.id), matName(r.id), amount(r), percent(r.chance)),
      p and (Money(p) .. " each") or "no price", 1, 1, 1, 1, 1, 1)
  end
  GameTooltip:AddDoubleLine("Average sale after the 5% cut", Money(e.value), 1, 0.82, 0, 1, 1, 1)
  if e.hit then
    GameTooltip:AddDoubleLine("Average cost per " .. matName(e.hit.id) .. (e.hit.chance < 1 and ", chance included" or ""),
      Money(e.each), 1, 0.82, 0, 1, 1, 1)
  end
  local book = e.recipe and DE().Book()
  if book then
    local R = ns.RecipeDB
    local r, skill = R.Get(e.recipe), R.SkillOf(e.recipe)
    local cost, reagents = R.Cost(e.recipe, book)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Crafted with " .. R.ProfName(r.p) .. (skill and (" " .. skill) or "")
      .. (R.IsKnown(e.recipe) and "  |cff40ff40known|r" or ""))
    for _, rg in ipairs(reagents) do
      GameTooltip:AddDoubleLine(rg.count .. "x " .. rg.name .. (rg.vendor and "  |cff40c0ff(vendor)|r" or ""),
        rg.cost and Money(rg.cost) or "no price", 1, 1, 1, 1, 1, 1)
    end
    if cost.oldest then
      local age = T.Age(math.max(0, time() - cost.oldest))
      GameTooltip:AddLine("Oldest auction price seen " .. (age == "now" and "just now" or age .. " ago"), 0.6, 0.6, 0.6)
    end
  end
  GameTooltip:Show()
end

local function statusText(book, n)
  local parts = {}
  local f = F()
  if f.material then
    parts[#parts + 1] = "|cff" .. matColor(f.material) .. matName(f.material) .. "|r on the AH: "
      .. (T.prices[f.material] and Money(T.prices[f.material]) or "no price")
  end
  local scan = DE().LastScan(book)
  parts[#parts + 1] = scan and ("last full scan " .. T.Age(math.max(0, time() - scan)):gsub("^now$", "just now")
    :gsub("([mhd])$", "%1 ago")) or "no full scan yet"
  parts[#parts + 1] = n .. " items"
  return table.concat(parts, "     ")
end

function T.Run(keepOffset)
  if not T.panel then return end
  DE().OnPrices(T.PricesChanged)
  local f = F()
  for _, d in ipairs(T.drops) do d:Refresh() end
  T.profitable:SetChecked(f.profitable and true or false)
  local book, why = DE().Book()
  T.problem = why
  if not book then
    T.count:SetText("")
    T.list:SetEntries({})
    return
  end
  local list
  list, T.prices = DE().Deals(book, f)
  T.count:SetText(statusText(book, #list))
  T.list:SetEntries(list, keepOffset)
end

--- ForeverForge has new prices: redraw at most every five seconds, and only while the tab is open.
local queued = false
function T.PricesChanged()
  if queued or not (T.panel and T.panel:IsVisible()) then return end
  queued = true
  C_Timer.After(5, function()
    queued = false
    if T.panel:IsVisible() then T.Run(true) end
  end)
end

local function materialOptions()
  local book = DE().Book()
  local out = {}
  for _, group in ipairs(DE().MATERIALS) do
    out[#out + 1] = { text = group.text, header = true }
    for _, id in ipairs(group.ids) do
      local p = book and DE().MaterialPrice(book, id)
      out[#out + 1] = { value = id, icon = IU.Icon(id),
        text = "|cff" .. matColor(id) .. matName(id) .. "|r" .. (p and ("  " .. Money(p)) or "") }
    end
  end
  return out
end

function T.Create(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints()
  T.panel, T.drops, T.prices = p, {}, {}

  local prev
  local function drop(width, key, any, options, extra)
    local cfg = { any = any, options = type(options) == "function" and options or function() return options end,
      get = function() return F()[key] end,
      set = function(v)
        F()[key] = v
        if key == "material" then F().sort, F().asc = nil, nil end
        T.Run()
      end }
    for k, v in pairs(extra or {}) do cfg[k] = v end
    local d = W.Dropdown(p, width, cfg)
    if prev then d:SetPoint("LEFT", prev, "RIGHT", 6, 0) else d:SetPoint("TOPLEFT", 18, -32) end
    T.drops[#T.drops + 1] = d
    prev = d
    return d
  end

  drop(200, "material", "Any material, best profit", materialOptions, { menuWidth = 230, perColumn = 15 })
  local q = {}
  for _, i in ipairs({ 2, 3, 4 }) do
    local name = ns.QUALITY_NAMES[i]
    q[#q + 1] = { value = i, text = name:sub(1, 1):upper() .. name:sub(2), color = ns.QUALITY_COLORS[i] }
  end
  drop(100, "quality", "Any quality", q)
  drop(105, "kind", "Armor, weapons", { { value = 4, text = "Armor" }, { value = 2, text = "Weapons" } })
  local chance = drop(105, "minChance", "Any chance", { { value = 0.05, text = "5% or more" },
    { value = 0.2, text = "20% or more" }, { value = 0.75, text = "75% or more" }, { value = 1, text = "Always" } })
  W.Tooltip(chance, "Chance for the material", { "Rare items from item level 56 have a 0.5% chance for a Nexus Crystal.",
    "\"5% or more\" hides those." })
  local seen = drop(115, "days", "Last full scan", { { value = 1, text = "Last 24 hours" }, { value = 3, text = "Last 3 days" },
    { value = "any", text = "Any time" } })
  W.Tooltip(seen, "How old a price may be", { "\"Last full scan\" lists what was still on the auction house then or was seen later.",
    "Older prices are often for auctions that have been sold." })

  local from = drop(130, "from", "Buy or craft", { { value = "ah", text = "Auctions only" },
    { value = "craft", text = "Anything craftable" }, { value = "unlisted", text = "Craftable, not listed" },
    { value = "known", text = "Recipes I know" } })
  W.Tooltip(from, "How to get the item", { "\"Craftable, not listed\" shows items that nobody sells right now.",
    "\"Recipes I know\" needs your profession window opened once on this character." })

  T.profitable = W.Check(p, "Profit only", function(self)
    F().profitable = self:GetChecked() and true or nil
    T.Run()
  end)
  T.profitable:SetPoint("TOPLEFT", 18, -60)
  W.Tooltip(T.profitable, "Profit only", { "Only items that cost less to buy or craft than their materials sell for on average, after the 5% cut." })

  T.count = W.Text(p, "GameFontHighlightSmall")
  T.count:SetPoint("LEFT", T.profitable.label, "RIGHT", 14, 0)
  local hint = W.Text(p, "GameFontDisableSmall", "Shift-click searches the auction house", "RIGHT")
  hint:SetPoint("TOPRIGHT", -20, -66)

  T.list = ns.ResultList.Create(p, {
    columns = COLS,
    onEnter = tooltip,
    onSelect = function(e) if e then ns.Detail.Show(e) else ns.Detail.Close() end end,
    sortKey = function() return F().sort or (F().material and "each" or "profit") end,
    sortAsc = function()
      if F().asc ~= nil then return F().asc end
      return DE().LOW_FIRST[T.list.cfg.sortKey()] or false
    end,
    onSort = function(key)
      if T.list.cfg.sortKey() == key then F().asc = not T.list.cfg.sortAsc() else F().sort, F().asc = key, nil end
      T.Run()
    end,
    emptyText = function()
      if T.problem == "missing" then
        return "This tab reads auction prices from ForeverForge Auction. Install and enable it, then scan the auction house."
      elseif T.problem then
        return "Gearscout cannot read the prices of this ForeverForge Auction version."
      end
      return "Nothing matches. Try other filters, or open the auction house so ForeverForge can scan it."
    end,
  })
  T.list:SetPoint("TOPLEFT", 10, -84)
  T.list:SetPoint("BOTTOMRIGHT", -10, 30)

  p:SetScript("OnShow", function() T.Run() end)
  if C_Timer.NewTicker then
    -- keeps the ages right, and catches prices ForeverForge changes without telling anyone
    C_Timer.NewTicker(30, function() if p:IsVisible() then T.Run(true) end end)
  end
  return p
end
