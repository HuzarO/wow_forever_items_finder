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

