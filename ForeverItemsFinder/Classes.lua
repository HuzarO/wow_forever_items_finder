-- Class proficiencies and per-spec stat weights used by "best gear".
-- Weights are a starting point (per point of stat; % stats are per 1%), tune freely.
local _, ns = ...

local function set(...)
  local t = {}
  for i = 1, select("#", ...) do t[select(i, ...)] = true end
  return t
end

-- armor: armor subclass name -> minimum level to wear it (0 = always).
-- weapons: weapon subclass names the class can learn.
-- dualWield: can use WEAPONOFFHAND / one-handers in the off hand.
ns.Classes = {
  [1] = { name = "Warrior", armor = { cloth = 0, leather = 0, mail = 0, plate = 40, shield = 0 },
    weapons = set("axe1h", "axe2h", "mace1h", "mace2h", "sword1h", "sword2h", "polearm", "staff",
      "dagger", "fist", "bow", "crossbow", "gun", "thrown"), dualWield = true },
  [2] = { name = "Paladin", armor = { cloth = 0, leather = 0, mail = 0, plate = 40, shield = 0, libram = 0 },
    weapons = set("axe1h", "axe2h", "mace1h", "mace2h", "sword1h", "sword2h", "polearm") },
  [3] = { name = "Hunter", armor = { cloth = 0, leather = 0, mail = 40 },
    weapons = set("axe1h", "axe2h", "sword1h", "sword2h", "polearm", "staff", "dagger", "fist",
      "bow", "crossbow", "gun", "thrown"), dualWield = true },
  [4] = { name = "Rogue", armor = { cloth = 0, leather = 0 },
    weapons = set("dagger", "fist", "mace1h", "sword1h", "bow", "crossbow", "gun", "thrown"), dualWield = true },
  [5] = { name = "Priest", armor = { cloth = 0 }, weapons = set("dagger", "mace1h", "staff", "wand") },
  [7] = { name = "Shaman", armor = { cloth = 0, leather = 0, mail = 40, shield = 0, totem = 0 },
    weapons = set("axe1h", "axe2h", "mace1h", "mace2h", "dagger", "fist", "staff") },
  [8] = { name = "Mage", armor = { cloth = 0 }, weapons = set("dagger", "sword1h", "staff", "wand") },
  [9] = { name = "Warlock", armor = { cloth = 0 }, weapons = set("dagger", "sword1h", "staff", "wand") },
  [11] = { name = "Druid", armor = { cloth = 0, leather = 0, idol = 0 },
    weapons = set("dagger", "fist", "mace1h", "mace2h", "staff") },
}
ns.CLASS_ORDER = { 1, 2, 3, 4, 5, 7, 8, 9, 11 }

-- Shared weight blocks.
local function merge(...)
  local out = {}
  for i = 1, select("#", ...) do
    for k, v in pairs((select(i, ...))) do out[k] = v end
  end
  return out
end
local BASE = { armor = 0.01, stamina = 0.3 }
local MELEE = merge(BASE, { strength = 1, agility = 0.8, attack_power = 0.5, hit = 12, crit = 14, dps = 3 })
local HEALER = merge(BASE, { intellect = 1, healing = 0.6, spell_power = 0.6, mp5 = 1.5, spirit = 0.3,
  spell_crit = 6, stamina = 0.2 })
local function caster(schools)
  return merge(BASE, { spell_damage = 1, spell_power = 1, intellect = 0.5, spell_hit = 12, spell_crit = 9,
    mp5 = 0.8, spirit = 0.1 }, schools)
end
local TANK = merge(BASE, { stamina = 1, defense = 1.5, armor = 0.07, bonus_armor = 0.07, dodge = 12,
  parry = 12, block = 6, block_value = 0.3, strength = 0.4, agility = 0.6, hit = 6 })

ns.Specs = {
  [1] = {
    { name = "Arms", w = MELEE },
    { name = "Fury", w = MELEE },
    { name = "Protection", w = TANK },
  },
  [2] = {
    { name = "Holy", w = HEALER },
    { name = "Protection", w = merge(TANK, { spell_damage = 0.4, spell_damage_holy = 0.4, intellect = 0.2 }) },
    { name = "Retribution", w = merge(MELEE, { intellect = 0.3, crit = 12, spell_damage = 0.3,
      spell_damage_holy = 0.3, spell_power = 0.3 }) },
  },
  [3] = (function()
    local w = merge(BASE, { agility = 1, ranged_attack_power = 0.45, attack_power = 0.3, intellect = 0.3,
      hit = 14, crit = 14, ranged_dps = 2.5, dps = 0.3, mp5 = 0.5 })
    return { { name = "Beast Mastery", w = w }, { name = "Marksmanship", w = w }, { name = "Survival", w = w } }
  end)(),
  [4] = (function()
    local w = merge(BASE, { agility = 1, strength = 0.5, attack_power = 0.5, hit = 14, crit = 14, dps = 3 })
    return { { name = "Assassination", w = w }, { name = "Combat", w = w }, { name = "Subtlety", w = w } }
  end)(),
  [5] = {
    { name = "Discipline", w = HEALER },
    { name = "Holy", w = merge(HEALER, { spirit = 0.6 }) },
    { name = "Shadow", w = merge(caster({ spell_damage_shadow = 1 }), { stamina = 0.3, spirit = 0.3 }) },
  },
  [7] = {
    { name = "Elemental", w = caster({ spell_damage_nature = 0.9, spell_damage_fire = 0.4,
      spell_damage_frost = 0.3, mp5 = 1 }) },
    { name = "Enhancement", w = merge(MELEE, { agility = 0.7, crit = 12, hit = 12, intellect = 0.2 }) },
    { name = "Restoration", w = merge(HEALER, { mp5 = 2, spirit = 0.2 }) },
  },
  [8] = {
    { name = "Arcane", w = caster({ spell_damage_arcane = 1, spell_damage_frost = 0.6, spell_damage_fire = 0.3 }) },
    { name = "Fire", w = caster({ spell_damage_fire = 1 }) },
    { name = "Frost", w = caster({ spell_damage_frost = 1 }) },
  },
  [9] = {
    { name = "Affliction", w = merge(caster({ spell_damage_shadow = 1 }), { stamina = 0.5, spell_crit = 5 }) },
    { name = "Demonology", w = merge(caster({ spell_damage_shadow = 1, spell_damage_fire = 0.3 }), { stamina = 0.6 }) },
    { name = "Destruction", w = merge(caster({ spell_damage_shadow = 1, spell_damage_fire = 0.5 }), { stamina = 0.4,
      spell_crit = 10 }) },
  },
  [11] = {
    { name = "Balance", w = caster({ spell_damage_arcane = 0.7, spell_damage_nature = 0.7, mp5 = 1 }) },
    { name = "Feral (cat)", w = merge(BASE, { agility = 1, strength = 1.2, feral_attack_power = 0.5,
      attack_power = 0.5, hit = 12, crit = 12 }) },
    { name = "Feral (bear)", w = merge(TANK, { parry = 0, block = 0, block_value = 0, stamina = 1, agility = 0.8,
      strength = 0.5, feral_attack_power = 0.2 }) },
    { name = "Restoration", w = merge(HEALER, { spirit = 0.6 }) },
  },
}
