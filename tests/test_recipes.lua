-- Recipe browser: data lookup, categories, how to learn, filters, in-game learning and the
-- Recipes tab, against a stub WoW API with fixture data. Run: lua5.1 tests/test_recipes.lua
local texts = {}
local function newObject(kind)
  local o = { kind = kind, shown = true, scripts = {}, hooks = {} }
  return setmetatable(o, { __index = function(t, k)
    if not k:match("^%u") or k == "TitleText" or k == "Instructions" then return nil end
    if k == "SetScript" then return function(self, ev, fn) self.scripts[ev] = fn end end
    if k == "GetScript" then return function(self, ev) return self.scripts[ev] end end
    if k == "HookScript" then return function(self, ev, fn) self.hooks[ev] = fn end end
    if k == "SetText" then return function(self, v) self.text = v; texts[#texts + 1] = v end end
    if k == "GetText" then return function(self) return rawget(self, "text") end end
    if k == "SetChecked" then return function(self, v) self.checked = v end end
    if k == "GetChecked" then return function(self) return rawget(self, "checked") end end
    if k == "Show" then return function(self)
      local was = self.shown; self.shown = true
      if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end end
    if k == "Hide" then return function(self)
      local was = self.shown; self.shown = false
      if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end end
    if k == "SetShown" then return function(self, v) if v then self:Show() else self:Hide() end end end
    if k == "IsShown" or k == "IsVisible" then return function(self) return self.shown end end
    if k == "GetName" then return function(self) return rawget(self, "name") end end
    if k == "GetParent" then return function(self) return rawget(self, "parent") or UIParent end end
    if k == "GetHeight" or k == "GetWidth" or k == "GetRight" then return function() return 400 end end
    if k == "GetStringHeight" then return function() return 12 end end
    if k == "CreateFontString" or k == "CreateTexture" then return function() return newObject(k) end end
    return function() end
  end })
end
local allFrames = {}
CreateFrame = function(kind, name, parent)
  local f = newObject(kind); f.name = name; f.parent = parent; f.shown = true; allFrames[#allFrames + 1] = f; return f
end
UIParent, GameTooltip, UISpecialFrames, SlashCmdList = newObject("UIParent"), newObject("Tooltip"), {}, {}
UnitClass = function() return "Priest", "PRIEST", 5 end
UnitLevel = function() return 60 end
UnitName = function(u) if u == "npc" then return "Trainer Tess" end return "Bart" end
UnitGUID = function(u) if u == "npc" then return "Creature-0-1-2-3-777-0001" end end
GetRealmName = function() return "Realm" end
UnitFactionGroup = function() return "Alliance" end
UnitPosition = function() return -8800, 600, 0, 0 end  -- server x, y, z, continent (Stormwind)
IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown = function() return false end, function() return false end, function() return false end
C_Timer = { After = function(_, fn) fn() end }
ItemRefTooltip = newObject("Tooltip")
strsplit = function(sep, s) local t = {} for p in string.gmatch(s, "([^" .. sep .. "]+)") do t[#t + 1] = p end return unpack(t) end
hooksecurefunc = function() end
HandleModifiedItemClick = function() end
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(self) return self.x, self.y end } end
Enum = { UIMapType = { Continent = 2, Zone = 3 } }
C_Map = {
  GetMapPosFromWorldPos = function(c, v, o) return o or 1429, CreateVector2D(0.4, 0.6) end,
  GetMapInfo = function(id) return { mapID = id, mapType = 3, name = "Elwynn Forest" } end,
  GetBestMapForUnit = function() return 1429 end,
  GetPlayerMapPosition = function() return CreateVector2D(0.5, 0.5) end,
}
local bag = { [300] = 5, [301] = 0 }
C_Item = { GetItemCount = function(id) return bag[id] or 0 end, GetItemIconByID = function() return 1 end,
  GetItemNameByID = function(id) return "item" .. id end,
  GetItemInfoInstant = function(id)
    if id == 279269 then return id, "Armor", "Cloth", "INVTYPE_CLOAK", 1, 4, 1 end
    if id == 555 or id == 200 then return id, "Recipe", "Tailoring", "", 1, 9, 2 end
    return nil
  end }
WorldMapFrame = newObject("WorldMapFrame")
WorldMapFrame.shown = false
WorldMapFrame.ScrollContainer = { GetCanvasScale = function() return 1 end }
WorldMapFrame.canvas = newObject("Canvas")
WorldMapFrame.GetCanvas = function(self) return self.canvas end
WorldMapFrame.GetMapID = function(self) return self.mapId end
WorldMapFrame.SetMapID = function(self, m) self.mapId = m end
ToggleWorldMap = function() WorldMapFrame.shown = true end

local ns = {}
for line in io.lines("ForeverItemsFinder/ForeverItemsFinder_Forever.toc") do
  local path = line:match("^([%w_\\]+%.lua)%s*$")
  if path then
    path = path:gsub("\\", "/")
    if path == "Data/Items.lua" then path = "../tests/fixtures/Items.lua" end
    if path == "Data/Sources.lua" then path = "../tests/fixtures/Sources.lua" end
    if path == "Data/Recipes.lua" then path = "../tests/fixtures/Recipes.lua" end
    if not path:find("^Libs/") then assert(loadfile("ForeverItemsFinder/" .. path))("ForeverItemsFinder", ns) end
  end
end
for _, f in ipairs(allFrames) do
  if f.scripts.OnEvent then
    f.scripts.OnEvent(f, "ADDON_LOADED", "ForeverItemsFinder")
    f.scripts.OnEvent(f, "PLAYER_LOGIN")
  end
end

local n = 0
local function check(cond, msg) n = n + 1; assert(cond, msg) end
local R = ns.RecipeDB

-- lookup and categories
check(R.Count() == 5)
check(R.Find(90001) == 3001, "find by crafted item")
check(R.Find(nil, "fel cape") == -58900, "find by name")
check(R.Find(nil, nil, 2963) == 2963, "find by spell id")
check(R.Category(3001) == "Cloth armor")
check(R.Category(-58900) == "Cloth armor", "category from the game client")
check(R.Category(2963) == "Cloth")
check(R.Category(7000) == "Enchant bracer")
check(R.Money(12000) == "1g 20s" and R.Money(0) == "0c" and R.Money(105) == "1s 5c")
check(R.StripPrefix("Pattern: Fel Cape") == "fel cape")

-- how to learn
local function kinds(list) local k = {} for _, s in ipairs(list) do k[#k + 1] = s.kind end return table.concat(k, ",") end
check(kinds(R.HowToLearn(2963)) == "starter")
local tr = R.HowToLearn(3001)
check(kinds(tr) == "trainer,trainer", "two trainers: " .. kinds(tr))
check(tr[1].text:find("Merchant Mo", 1, true) and tr[1].text:find("1g 20s", 1, true), "closest trainer first, with cost")
check(tr[1].loc and tr[1].loc.world, "trainer has a map location")
local ri = R.HowToLearn(502)
check(ri[1].kind == "recipe" and ri[1].text:find("Pattern: Sash", 1, true) and ri[1].text:find("15s", 1, true))
check(ri[2].kind == "drop" and ri[2].recipeItem == 200, "recipe item's own sources follow")
check(kinds(R.HowToLearn(7000)) == "quest")
check(kinds(R.HowToLearn(-58900)) == "unknown", "new Forever recipe without data")
check(R.LearnSummary(3001):find("Trainer", 1, true))
check(R.LearnSummary(502):find("Drop", 1, true))

-- reagents with bag counts
local rg = R.Reagents(502)
check(#rg == 2 and rg[1].name == "Bolt of Silk" and rg[1].count == 4 and rg[1].have == 5)

-- filters
local function keys(f) return table.concat(R.Filter(f), ",") end
check(keys({ prof = 197 }) == "2963,3001,502,-58900", "sorted by skill, unknown skill last: " .. keys({ prof = 197 }))
check(keys({ prof = 197, cat = "Cloth armor" }) == "3001,502,-58900")
check(keys({ text = "silk" }) == "2963,7000,3001,502,-58900", "reagent names match too: " .. keys({ text = "silk" }))
check(keys({ tag = "trainer" }) == "3001")
check(keys({ tag = "unknown" }) == "-58900")
check(keys({ prof = 197, min = 100, max = 140 }) == "3001")
check(#R.Categories(197) == 2)

-- in game: profession window, skill, trainer, recipe item seen at a vendor
GetNumTradeSkills = function() return 3 end
local skills = { { "Tailoring", "header" }, { "Silk Hood", "easy", "|cffffffff|Hitem:90001::|h[Silk Hood]|h|r" },
  { "Bolt of Silk", "trivial", "|Hitem:300|h[Bolt of Silk]|h" } }
GetTradeSkillInfo = function(i) return skills[i][1], skills[i][2] end
GetTradeSkillItemLink = function(i) return skills[i][3] end
GetTradeSkillLine = function() return "Tailoring", 135, 150 end
check(R.ScanTradeSkill() == 2)
check(R.IsKnown(3001) and R.IsKnown(2963) and not R.IsKnown(502))
check(R.MySkill(197) == 135)
check(keys({ prof = 197, canLearn = true }) == "", "502 needs 150, 3001 and 2963 known")
GetTradeSkillLine = function() return "Tailoring", 150, 150 end
R.ScanTradeSkill()
check(keys({ prof = 197, canLearn = true }) == "502")
check(keys({ prof = 197, hideKnown = true }) == "502,-58900")

GetNumTrainerServices = function() return 2 end
GetTrainerServiceInfo = function(i) if i == 1 then return "Tailoring", nil, "header" end return "Fel Cape", nil, "available" end
GetTrainerServiceItemLink = function() return "|Hitem:279269|h[Fel Cape]|h" end
GetTrainerServiceSkillReq = function() return "Tailoring", 260 end
GetTrainerServiceCost = function() return 50000 end
check(R.ScanTrainer() == 1)
local fel = R.HowToLearn(-58900)
check(fel[1].kind == "trainer" and fel[1].learned and fel[1].text:find("Trainer Tess", 1, true) and fel[1].text:find("skill 260", 1, true),
  "trainer seen on Forever")
check(R.LearnSummary(-58900):find("Trainer", 1, true))

-- a recipe item for a new recipe, seen at a vendor, is matched by name
ns.Recipes[-60000] = { n = "Void Robe", p = 197, r = {}, new = 1 }
R.ResetIndex()
GetMerchantNumItems = function() return 1 end
GetMerchantItemID = function() return 555 end
GetMerchantItemLink = function() return "|cff1eff00|Hitem:555::|h[Pattern: Void Robe]|h|r" end
GetMerchantItemCostInfo = function() return 0 end
for _, f in ipairs(allFrames) do if f.scripts.OnEvent then f.scripts.OnEvent(f, "MERCHANT_SHOW") end end
check(ForeverItemsFinderDB.learned.names[555] == "Pattern: Void Robe", "recipe item name remembered")
local void = R.HowToLearn(-60000)
check(void[1].kind == "recipe" and void[1].item == 555 and void[2] and void[2].kind == "vendor", kinds(void))

-- the Recipes tab
local function button(label)
  for _, f in ipairs(allFrames) do
    local t = rawget(f, "text")
    if t == label or (type(t) == "table" and rawget(t, "text") == label) then return f end
  end
end
SlashCmdList.FOREVERITEMSFINDER("")
local tab = button("Recipes")
check(tab, "Recipes tab button")
tab.scripts.OnClick()
local T = ns.RecipesTab
check(T.panel.shown and ForeverItemsFinderDB.tab == "recipes")
check(ForeverItemsFinderDB.recipes.ui.prof == 197, "starts on the player's profession")
check(#T.list.keys == 5, "tailoring recipes listed: " .. #T.list.keys)
local row = T.list.rows[2]
row.scripts.OnClick(row, "LeftButton")
check(T.selected == 3001)
local sawReagent, sawTrainer = false, false
for _, l in ipairs(T.detail.pool) do
  local t = l.shown and rawget(l.text, "text") or ""
  if t:find("3x Bolt of Silk", 1, true) then sawReagent = true end
  if t:find("Trainer: Merchant Mo", 1, true) then sawTrainer = true; l.map.scripts.OnClick(l.map) end
end
check(sawReagent and sawTrainer, "detail shows reagents and trainers")
check(WorldMapFrame.shown, "Map button opens the world map")
T.detail.mapAll.scripts.OnClick(T.detail.mapAll)
T.Select(502)
T.detail.track.scripts.OnClick(T.detail.track)
check(ns.IsRecipeTracked(502), "Track adds the recipe itself to the tracker")
T.detail.track.scripts.OnClick(T.detail.track)
check(not ns.IsRecipeTracked(502), "second click untracks it")
T.Select(3001)
T.detail.track.scripts.OnClick(T.detail.track)
check(ns.IsRecipeTracked(3001), "trainer-only recipes can be tracked too")
ns.Tracker.Refresh()
ns.Tracker.Untrack(ns.Tracker.RecipeId(3001))
SlashCmdList.FOREVERITEMSFINDER("recipes enchant")
check(#T.list.keys == 1 and T.list.keys[1] == 7000, "/fif recipes searches all professions")
T.profDrop.scripts.OnClick(T.profDrop)
T.catDrop.scripts.OnClick(T.catDrop)
button("Reset").scripts.OnClick()

-- what a recipe does: API description, profession window, client spell description
local requested
C_Spell = {
  GetSpellDescription = function(id) if id == 7000 then return "Permanently enchant bracers to increase Stamina by 1. " end return "" end,
  RequestLoadSpellData = function(id) requested = id end,
}
check(R.Effect(7000) == "Permanently enchant bracers to increase Stamina by 1.", "vanilla enchant effect from the client")
check(R.Effect(2963) == nil and requested == 2963, "missing spell data is requested")
ns.Recipes[-54406] = { n = "Enchant Weapon - Insight", p = 333, r = { 301, 4 }, new = 1,
  d = "Permanently enchant a weapon to increase Intellect by 6." }
R.ResetIndex()
check(R.Effect(-54406):find("Intellect by 6", 1, true), "API description")
check(keys({ text = "intellect" }) == "-54406", "search finds enchants by what they do")
T.Select(-54406)
local sawHeader, sawEffect = false, false
for _, l in ipairs(T.detail.pool) do
  local t = l.shown and rawget(l.text, "text") or ""
  if t:find("Effect", 1, true) then sawHeader = true end
  if t:find("Intellect by 6", 1, true) then sawEffect = true end
end
check(sawHeader and sawEffect, "detail shows the enchant effect")
ns.Recipes[-54406].d = nil
check(R.Effect(-54406) == nil)
C_TradeSkillUI = {
  GetAllRecipeIDs = function() return { 99001 } end,
  GetRecipeInfo = function() return { name = "Enchant Weapon - Insight", learned = false } end,
  GetRecipeDescription = function() return "Permanently enchant a weapon to increase Intellect by 7." end,
}
R.ScanTradeSkill()
check(R.Effect(-54406) == "Permanently enchant a weapon to increase Intellect by 7.", "effect read from the profession window")
check(not R.IsKnown(-54406), "seeing a recipe does not mark it known")
C_TradeSkillUI, C_Spell = nil, nil
ns.Recipes[-54406] = nil
R.Store().effects[-54406] = nil
R.ResetIndex()

-- materials: sources (gathering on both continents, skinning, fishing), categories, tags, filters
check(R.Material(301) and #R.Material(301).uses == 3, "Silkweed used by three recipes")
check(R.UsedIn(301)[1] == 2963, "lowest skill first")
check(R.MaterialCategory(301) == "Herbs", "herb node makes it a herb")
check(R.MaterialCategory(300) == "Cloth")
local tags = table.concat(R.MaterialTags(301), ",")
check(tags == "herb,skin,fish,vendor", tags)
check(table.concat(R.MaterialTags(300), ",") == "craft", "Bolt of Silk is crafted")
check(table.concat(R.FilterMaterials({}), ",") == "999001,300,301" or #R.FilterMaterials({}) >= 2)
check(table.concat(R.FilterMaterials({ tag = "herb" }), ",") == "301")
check(table.concat(R.FilterMaterials({ prof = 333 }), ",") == "301")
local src = ns.GetSources(301)
check(src[1].kind == "gather" and src[1].text == "Herb: Silkweed")
check(#ns.Map.SourcePoints(src[1]) == 2, "node points on both continents")
check(src[2].kind == "skin" and src[3].kind == "skin" and src[3].loc and src[4].kind == "fishing")
check(ns.FindItem("silkweed") == 301, "/fif where finds materials by name")

-- Materials tab, and the reagent link from a recipe
local mtab = button("Materials")
check(mtab, "Materials tab button")
T.Select(3001)
local reagentLine
for _, l in ipairs(T.detail.pool) do
  if l.shown and (rawget(l.text, "text") or ""):find("Bolt of Silk", 1, true) then reagentLine = l end
end
reagentLine.scripts.OnClick(reagentLine)
local Mt = ns.MaterialsTab
check(ForeverItemsFinderDB.tab == "materials" and Mt.selected == 300, "reagent opens the material")
Mt.Select(301)
local sawHerb, usedLine = false
for _, l in ipairs(Mt.detail.pool) do
  local t = l.shown and rawget(l.text, "text") or ""
  if t:find("Herb: Silkweed", 1, true) then sawHerb = true; l.map.scripts.OnClick(l.map) end
  if t:find("Bolt of Silk", 1, true) and l.onClick then usedLine = l end
end
check(sawHerb, "material detail lists the herb node")
usedLine.scripts.OnClick(usedLine)
check(ForeverItemsFinderDB.tab == "recipes" and T.selected == 2963, "used-in line opens the recipe")
SlashCmdList.FOREVERITEMSFINDER("mats silk")
check(ForeverItemsFinderDB.tab == "materials" and #Mt.list.keys == 2, "/fif mats searches")
Mt.catDrop.scripts.OnClick(Mt.catDrop)
Mt.detail.mapAll.scripts.OnClick(Mt.detail.mapAll)
Mt.detail.track.scripts.OnClick(Mt.detail.track)
-- reagent cost at ForeverForge's auction prices
local function detailText()
  local out = {}
  for _, l in ipairs(T.detail.pool) do
    if l.shown then out[#out + 1] = (rawget(l.text, "text") or "") .. "\n" .. (rawget(l.detail, "text") or "") end
  end
  return (table.concat(out, "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function has(s) return detailText():find(s, 1, true) end
ns.ShowTab("recipes")
T.Select(502)
check(not has("Total cost") and not has("ForeverForge"), "no cost without ForeverForge")
time = function() return 100000 end
local on, later = {}, {}
C_Timer.After = function(_, fn) later[#later + 1] = fn end
local book = { items = { ["300"] = { low = 1250, qty = 9, t = 92000 } } }
ForeverForgeAuction = { Market = { Book = function() return book end }, On = function(_, name, fn) on[name] = fn end }
local cost = R.Cost(502, book)
check(cost.total == 5000 and cost.rest == 0 and cost.priced == 1 and #cost.missing == 1 and cost.oldest == 92000)
T.Select(502)
check(has("50s 0c (12s 50c each)"), "reagent shows its price: " .. detailText())
check(has("Total cost:  50s 0c + missing prices") and has("Without 1x Silkweed (no price)"), detailText())
check(has("You already have everything that is priced here") and has("Oldest auction price seen 2h ago"))
-- new prices redraw the open recipe once per burst; the Disenchant tab keeps listening too
local deRuns = 0
ns.Disenchant.OnPrices(function() deRuns = deRuns + 1 end)
book.items["301"] = { low = 20000, qty = 1, t = 99990 }
bag[300] = 1
on.MARKET_UPDATED(); on.BROWSE_UPDATED()
check(#later == 1 and deRuns == 2)
later[1]()
check(has("Total cost:  2g 50s") and not has("missing prices"), detailText())
check(has("What you still need to buy: 2g 37s"), "3 bolts and 1 silkweed: " .. detailText())
-- a vendor with unlimited stock beats a dearer auction; the price seen in game replaces the data
ns.VendorPrices = { [301] = 300 }
check(R.UnitPrice(301, book) == 300 and R.Cost(502, book).total == 5300)
GetMerchantItemID = function() return 301 end
GetMerchantItemInfo = function() return "Silkweed", 1, 1000, 5, -1, true, true, false end
for _, f in ipairs(allFrames) do if f.scripts.OnEvent then f.scripts.OnEvent(f, "MERCHANT_SHOW") end end
check(R.UnitPrice(301, book) == 200, "1000 for a stack of 5")
GetMerchantItemInfo = function() return "Silkweed", 1, 50, 1, 3, true, true, false end
for _, f in ipairs(allFrames) do if f.scripts.OnEvent then f.scripts.OnEvent(f, "MERCHANT_SHOW") end end
check(R.UnitPrice(301, book) == 200, "limited stock is ignored")
T.Select(502)
check(has("1x Silkweed  (you have 0)  2s 0c (vendor)"), detailText())
-- cost of an item through its cheapest recipe
check(select(2, R.CraftCost(90002, book)) == 5200 and R.CraftCost(90002, book) == 502)
check(R.CraftCost(90002, book, true) == nil and R.CraftCost(90001, book, true) == 3001, "only known recipes")
ns.Recipes[-60001] = { n = "Sash by two", p = 197, c = 90002, r = { 300, 4 }, cc = 2 }
R.ResetIndex()
check(R.CraftCost(90002, book) == -60001 and select(2, R.CraftCost(90002, book)) == 2500, "per item made")
ns.Recipes[-60001] = nil
R.ResetIndex()
ns.VendorPrices, ForeverItemsFinderDB.learned.prices = nil, nil
book.items = {}
T.Select(502)
check(has("No prices for these reagents yet") and not has("Total cost"))
ForeverForgeAuction.Market.Book = function() error("x") end
T.Select(502)
check(has("cannot read the prices") and has("4x Bolt of Silk"))
ForeverForgeAuction = nil
print(n .. "/" .. n .. " recipe checks passed")
