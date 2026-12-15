-- Run: lua5.1 tests/test_addon.lua   (from the repo root)
local ns = {}
-- Item data comes from a small fixed fixture, not the generated real database.
for _, f in ipairs({ "ForeverItemsFinder/Core.lua", "tests/fixtures/Items.lua",
                     "ForeverItemsFinder/Classes.lua", "ForeverItemsFinder/Search.lua" }) do
  assert(loadfile(f))("ForeverItemsFinder", ns)
end

local failures, count = 0, 0
local function check(name, cond)
  count = count + 1
  if not cond then failures = failures + 1; print("FAIL: " .. name) end
end
local function ids(results)
  local t = {}
  for i, r in ipairs(results) do t[i] = r.id end
  return table.concat(t, ",")
end

-- name search
check("name", ids(ns.Search("hood")) == "90001")
check("name multi-word", ids(ns.Search("SASH whispers")) == "90002")

-- shadow damage includes generic spell damage, sorted by value
local r = ns.Search("shadow>=25")
check("shadow>=25 " .. ids(r), ids(r) == "90003,90002,90008,90001")
r = ns.Search("+shadow slot:head")
check("+shadow slot:head " .. ids(r), ids(r) == "90003,90008,90001")
check("shadow>30 " .. ids(ns.Search("shadow>30")), ids(ns.Search("shadow>30")) == "90003,90002,90008")

-- numeric filters
check("q:legendary", ids(ns.Search("q:legendary")) == "90006")
check("q>=epic lvl<=40 none", #ns.Search("q>=epic lvl<=40") == 0)
check("lvl<=10", ids(ns.Search("lvl<=10")) == "90011,90007")
check("type:plate", ids(ns.Search("type:plate")) == "90004")
check("fx:lightning", ids(ns.Search("fx:lightning")) == "90006")
check("hit>=1 " .. ids(ns.Search("hit>=1")), ids(ns.Search("hit>=1")) == "90012")
check("mp5", ids(ns.Search("+mp5")) == "90010")

-- errors reported
local _, q = ns.Search("bogus>=3 slot:nowhere")
check("errors", #q.errors == 2)

-- usability
local I = ns.Items
check("mage cloth", ns.CanUse(I[90001], 8, 60))
check("mage no plate", not ns.CanUse(I[90004], 8, 60))
check("warrior plate at 40", ns.CanUse(I[90004], 1, 60))
check("warrior no plate at 39 (level gate)", not ns.CanUse({ c = 4, sc = 4, sl = "HEAD", rl = 1 }, 1, 39))
check("required level", not ns.CanUse(I[90001], 5, 50))
check("class restricted item", ns.CanUse(I[90008], 9, 60) and not ns.CanUse(I[90008], 8, 60))
check("rogue no shield", not ns.CanUse(I[90009], 4, 60))
check("priest no 2h axe", not ns.CanUse(I[90012], 5, 60))
check("ring for everyone", ns.CanUse(I[90005], 5, 60))
check("hunter mail at 45", ns.CanUse(I[90013], 3, 45) and not ns.CanUse(I[90013], 3, 39))
check("class: filter", ids(ns.Search("class:rogue slot:head")) == "90003,90001")

-- best gear
local function groupOf(res, name)
  for _, g in ipairs(res) do if g.group == name then return g end end
end
local shadow = ns.BestGear(5, 3, 60, 3) -- Shadow priest
local head = groupOf(shadow, "Head")
check("shadow priest head top = circlet", head and head.items[1].id == 90003)
check("shadow priest no warlock-only item", head and #head.items == 2)
check("shadow priest no plate", head and head.items[2].id == 90001)
local warr = ns.BestGear(1, 2, 60, 3) -- Fury warrior
check("fury 2h", groupOf(warr, "Two-Hand") and groupOf(warr, "Two-Hand").items[1].id == 90012)
check("fury head = plate helm", groupOf(warr, "Head").items[1].id == 90004)
local low = ns.BestGear(8, 2, 10, 3) -- level 10 fire mage
check("low level: only robe", #low == 1 and low[1].group == "Chest" and low[1].items[1].id == 90011)
check("spec count", #ns.Specs[11] == 4 and #ns.Specs[1] == 3)
for _, classId in ipairs(ns.CLASS_ORDER) do
  check("class has specs " .. classId, ns.Specs[classId] and #ns.Specs[classId] >= 3)
end

-- structured filters (filter panel)
local F = ns.FilterSearch
check("filter slot Head", ids(F({ slots = { Head = true } })) == "90003,90004,90008,90001")
check("filter slot + armor cloth", ids(F({ slots = { Head = true }, armor = { cloth = true } })) == "90003,90008,90001")
check("filter armor/weapon types OR", ids(F({ armor = { plate = true }, weapon = { axe2h = true } })) == "90012,90004")
check("filter quality set", ids(F({ quality = { [5] = true, [1] = true } })) == "90006,90007")
check("filter level range", ids(F({ lvlMin = 7, lvlMax = 45 })) == "90013,90010,90011")
check("filter ilvl range", ids(F({ ilvlMin = 70, ilvlMax = 76 })) == "90003,90009,90012")
check("filter stat min", ids(F({ stats = { { key = "spell_damage_shadow", min = 34 } } })) == "90003")
check("filter stat any", ids(F({ stats = { { key = "mp5" } } })) == "90010")
check("filter + text", ids(F({ text = "shadow>=25", slots = { Waist = true } })) == "90002")
check("filter sort name asc", ids(F({ slots = { Head = true }, sort = "name" })) == "90003,90004,90001,90008")
check("filter sort ilvl asc", ids(F({ slots = { Head = true }, sort = "ilvl", asc = true })) == "90001,90004,90008,90003")
check("filter sort quality", F({ sort = "quality" })[1].id == 90006)
local sr, sq = F({ slots = { Head = true }, classId = 5, specIndex = 3, usableLevel = 60 })
check("filter class+spec score sort " .. ids(sr), ids(sr) == "90003,90001" and sq.sortUsed == "score" and sr[1].score > 0)
check("filter class without level", ids(F({ classId = 1, slots = { Head = true }, sort = "ilvl" })) == "90003,90004,90001")
local lr, _, total = F({ limit = 2 })
check("filter limit + total", #lr == 2 and total == 13)
check("filter shirt group", ns.SlotSetForGroups({ Shirt = true }).BODY == true)

-- every item, not only gear (Data/OtherItems.lua)
assert(loadfile("tests/fixtures/OtherItems.lua"))("ForeverItemsFinder", ns)
check("potion by name", ids(ns.Search("healing potion")) == "96001")
check("gear and quest item by name " .. ids(ns.Search("hood")), ids(ns.Search("hood")) == "90001,96003")
check("gear id never listed twice", #ns.Search("duplicate") == 0 and ns.GetItem(90001).n ~= "Duplicate of a gear id")
check("type:quest", ids(ns.Search("type:quest")) == "96003")
check("category filter", ids(F({ category = { consumable = true } })) == "96001,96005")
check("category filter + text", ids(F({ text = "hood", category = { armor = true } })) == "90001")
check("category weapon", ids(F({ category = { weapon = true }, sort = "ilvl" })) == ids(F({ weapon = { axe1h = true, axe2h = true,
  bow = true, dagger = true, fist = true, gun = true, mace1h = true, mace2h = true, polearm = true, staff = true,
  sword1h = true, sword2h = true, crossbow = true, wand = true, thrown = true, fishingpole = true, misc = true } })))
check("slot filter only gear", ids(F({ text = "hood", slots = { Head = true } })) == "90001")
check("class tome", ns.CanUse(ns.OtherItems[96004], 8, 60) and not ns.CanUse(ns.OtherItems[96004], 1, 60))
check("item categories", ns.ItemCategory(ns.OtherItems[96002]) == "container" and ns.ItemCategory(I[90004]) == "armor")
local _, _, all = F({ quality = { [1] = true } })
check("other items counted", all == 1 + 5)
ns.ItemKnown = function(id) return id ~= 96005 end   -- the client does not know this one
check("unknown classic item hidden", ids(F({ category = { consumable = true } })) == "96001")
ns.ItemKnown = nil

print(string.format("%d/%d checks passed", count - failures, count))
os.exit(failures == 0 and 0 or 1)
