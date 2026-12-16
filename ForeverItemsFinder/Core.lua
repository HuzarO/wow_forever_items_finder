-- ForeverItemsFinder: shared constants. Pure Lua, no WoW API calls at load time.
local _, ns = ...

ns.QUALITY_NAMES = { [0] = "poor", "common", "uncommon", "rare", "epic", "legendary", "artifact", "heirloom" }
ns.QUALITY_COLORS = {
  [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff",
}

-- item_class 2 = Weapon, 4 = Armor; subclass ids follow the client's ItemSubClass enums.
ns.WEAPON_TYPES = {
  [0] = "axe1h", [1] = "axe2h", [2] = "bow", [3] = "gun", [4] = "mace1h", [5] = "mace2h",
  [6] = "polearm", [7] = "sword1h", [8] = "sword2h", [10] = "staff", [13] = "fist",
  [14] = "misc", [15] = "dagger", [16] = "thrown", [18] = "crossbow", [19] = "wand", [20] = "fishingpole",
}
ns.ARMOR_TYPES = {
  [0] = "misc", [1] = "cloth", [2] = "leather", [3] = "mail", [4] = "plate",
  [6] = "shield", [7] = "libram", [8] = "idol", [9] = "totem",
}

-- inventory_type from the API -> equipment group shown in "best gear".
ns.SLOT_GROUP = {
  HEAD = "Head", NECK = "Neck", SHOULDER = "Shoulder", CLOAK = "Back",
  CHEST = "Chest", ROBE = "Chest", WRIST = "Wrist", HAND = "Hands", WAIST = "Waist",
  LEGS = "Legs", FEET = "Feet", FINGER = "Finger", TRINKET = "Trinket",
  TWOHWEAPON = "Two-Hand", WEAPON = "One-Hand", WEAPONMAINHAND = "Main Hand",
  WEAPONOFFHAND = "Off Hand", SHIELD = "Off Hand", HOLDABLE = "Off Hand",
  RANGED = "Ranged", RANGEDRIGHT = "Ranged", THROWN = "Ranged", RELIC = "Relic",
}
ns.SLOT_ORDER = {
  "Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands", "Waist", "Legs", "Feet",
  "Finger", "Trinket", "Two-Hand", "Main Hand", "One-Hand", "Off Hand", "Ranged", "Relic",
}
-- Words accepted by "slot:" in the search box.
ns.SLOT_ALIASES = {
  head = { HEAD = true }, neck = { NECK = true }, shoulder = { SHOULDER = true },
  back = { CLOAK = true }, cloak = { CLOAK = true }, chest = { CHEST = true, ROBE = true },
  wrist = { WRIST = true }, hands = { HAND = true }, hand = { HAND = true }, waist = { WAIST = true },
  belt = { WAIST = true }, legs = { LEGS = true }, feet = { FEET = true }, boots = { FEET = true },
  finger = { FINGER = true }, ring = { FINGER = true }, trinket = { TRINKET = true },
  ["2h"] = { TWOHWEAPON = true }, ["1h"] = { WEAPON = true, WEAPONMAINHAND = true, WEAPONOFFHAND = true },
  mainhand = { WEAPON = true, WEAPONMAINHAND = true, TWOHWEAPON = true },
  offhand = { WEAPON = true, WEAPONOFFHAND = true, SHIELD = true, HOLDABLE = true },
  shield = { SHIELD = true }, ranged = { RANGED = true, RANGEDRIGHT = true, THROWN = true },
  relic = { RELIC = true }, shirt = { BODY = true }, tabard = { TABARD = true },
}

-- Short names usable in the search box, e.g. "shadow>=10" or "+mp5".
ns.STAT_ALIASES = {
  str = "strength", agi = "agility", sta = "stamina", stam = "stamina", int = "intellect", spi = "spirit",
  sp = "spell_power", dmg = "spell_damage", spelldmg = "spell_damage", heal = "healing", healing = "healing",
  shadow = "spell_damage_shadow", fire = "spell_damage_fire", frost = "spell_damage_frost",
  arcane = "spell_damage_arcane", nature = "spell_damage_nature", holy = "spell_damage_holy",
  hit = "hit", crit = "crit", spellhit = "spell_hit", spellcrit = "spell_crit",
  ap = "attack_power", rap = "ranged_attack_power", feralap = "feral_attack_power",
  def = "defense", defense = "defense", dodge = "dodge", parry = "parry", block = "block",
  blockvalue = "block_value", mp5 = "mp5", hp5 = "hp5", armor = "armor", dps = "dps",
  fr = "fire_resistance", frr = "frost_resistance", nr = "nature_resistance",
  sr = "shadow_resistance", ar = "arcane_resistance",
}

ns.CLASS_ALIASES = {
  warrior = 1, paladin = 2, hunter = 3, rogue = 4, priest = 5, shaman = 7, mage = 8, warlock = 9, druid = 11,
}


-- Item categories (item_class ids) for the "Category" filter and "type:" in the search box.
-- Gear lives in ns.Items; everything else in ns.OtherItems (Data/OtherItems.lua and the client).
ns.CATEGORIES = {
  { key = "weapon", text = "Weapons", classes = { 2 } },
  { key = "armor", text = "Armor", classes = { 4 } },
  { key = "consumable", text = "Consumables", classes = { 0 } },
  { key = "container", text = "Bags", classes = { 1 } },
  { key = "reagent", text = "Reagents", classes = { 5 } },
  { key = "tradegoods", text = "Trade goods", classes = { 7 } },
  { key = "recipe", text = "Recipes and tomes", classes = { 9 } },
  { key = "projectile", text = "Ammo", classes = { 6 } },
  { key = "quiver", text = "Quivers and pouches", classes = { 11 } },
  { key = "gem", text = "Gems", classes = { 3 } },
  { key = "quest", text = "Quest items", classes = { 12 } },
  { key = "key", text = "Keys", classes = { 13 } },
  { key = "misc", text = "Miscellaneous", classes = { 15 } },
}
ns.CATEGORY_OF_CLASS = {}
for _, cat in ipairs(ns.CATEGORIES) do
  for _, c in ipairs(cat.classes) do ns.CATEGORY_OF_CLASS[c] = cat.key end
end

-- Fallback names for item subclasses of the non-gear classes; the game's own names
-- (C_Item.GetItemSubClassInfo) are used when the client offers them.
ns.SUBCLASS_NAMES = {
  [0] = { [0] = "Consumable", "Potion", "Elixir", "Flask", "Scroll", "Food & Drink", "Item Enhancement",
          "Bandage", "Other" },
  [1] = { [0] = "Bag", "Soul Bag", "Herb Bag", "Enchanting Bag", "Engineering Bag" },
  [3] = { [0] = "Gem" },
  [5] = { [0] = "Reagent" },
  [6] = { [2] = "Arrow", [3] = "Bullet" },
  [7] = { [0] = "Trade Goods", "Parts", "Explosives", "Devices", "Jewelcrafting", "Cloth", "Leather",
          "Metal & Stone", "Cooking", "Herb", "Elemental", "Other", "Enchanting" },
  [9] = { [0] = "Book", "Leatherworking", "Tailoring", "Engineering", "Blacksmithing", "Cooking",
          "Alchemy", "First Aid", "Enchanting", "Fishing" },
  [11] = { [2] = "Quiver", [3] = "Ammo Pouch" },
  [12] = { [0] = "Quest" },
  [13] = { [0] = "Key", "Lockpick" },
  [15] = { [0] = "Junk", "Reagent", "Pet", "Holiday", "Other", "Mount" },
}
