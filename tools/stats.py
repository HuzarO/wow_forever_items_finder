"""Normalisation of item stats and equip effects into flat stat keys.

The Blizzard API returns primary stats in ``preview_item.stats`` and most
"caster/hit/crit" bonuses as equip spells whose only machine-readable form is
the English description, e.g. ``Equip: Increases damage done by Shadow spells
and effects by up to 20.``  This module turns both into one ``{key: value}``
dict, so the addon can filter on e.g. ``spell_damage_shadow >= 10``.
"""
from __future__ import annotations

import re

# Display labels for every key the addon knows. Unknown API stat types are
# still exported (lower-cased) and labelled with the API's own name.
STAT_LABELS: dict[str, str] = {
    "strength": "Strength",
    "agility": "Agility",
    "stamina": "Stamina",
    "intellect": "Intellect",
    "spirit": "Spirit",
    "armor": "Armor",
    "bonus_armor": "Bonus Armor",
    "dps": "Weapon DPS",
    "fire_resistance": "Fire Resistance",
    "frost_resistance": "Frost Resistance",
    "nature_resistance": "Nature Resistance",
    "shadow_resistance": "Shadow Resistance",
    "arcane_resistance": "Arcane Resistance",
    "holy_resistance": "Holy Resistance",
    "all_resistance": "All Resistances",
    "spell_power": "Spell Power (damage + healing)",
    "spell_damage": "Spell Damage (all schools)",
    "spell_damage_arcane": "Arcane Spell Damage",
    "spell_damage_fire": "Fire Spell Damage",
    "spell_damage_frost": "Frost Spell Damage",
    "spell_damage_holy": "Holy Spell Damage",
    "spell_damage_nature": "Nature Spell Damage",
    "spell_damage_shadow": "Shadow Spell Damage",
    "healing": "Healing",
    "spell_hit": "Spell Hit %",
    "spell_crit": "Spell Crit %",
    "spell_penetration": "Spell Penetration",
    "hit": "Hit %",
    "crit": "Crit %",
    "attack_power": "Attack Power",
    "ranged_attack_power": "Ranged Attack Power",
    "feral_attack_power": "Feral Attack Power",
    "defense": "Defense",
    "dodge": "Dodge %",
    "parry": "Parry %",
    "block": "Block %",
    "block_value": "Block Value",
    "mp5": "Mana per 5 sec",
    "hp5": "Health per 5 sec",
    "haste": "Haste",
    "expertise": "Expertise",
    "health": "Health",
    "mana": "Mana",
    "mastery": "Mastery",
    "versatility": "Versatility",
    "crit_rating": "Crit Rating",
    "hit_rating": "Hit Rating",
}

# API stat type -> our key, when it differs from the lower-cased type.
_API_STAT_ALIASES = {
    "SPELL_POWER": "spell_power",
    "MANA_REGENERATION": "mp5",
    "HEALTH_REGENERATION": "hp5",
    "ATTACK_POWER": "attack_power",
    "RANGED_ATTACK_POWER": "ranged_attack_power",
    "DEFENSE_SKILL_RATING": "defense",
    "DODGE_RATING": "dodge",
    "PARRY_RATING": "parry",
    "BLOCK_RATING": "block",
    "CRIT_RATING": "crit_rating",
    "HIT_RATING": "hit_rating",
    "HASTE_RATING": "haste",
    "MASTERY_RATING": "mastery",
    "VERSATILITY": "versatility",
    "BONUS_ARMOR": "bonus_armor",
    "SPELL_PENETRATION": "spell_penetration",
    # Names used by the WoW: Forever namespace.
    "SPELL_DAMAGE_DONE": "spell_damage",
    "SPELL_HEALING_DONE": "healing",
    "EXTRA_ARMOR": "bonus_armor",
    "HEALTH_REGEN": "hp5",
    "MANA_REGEN": "mp5",
    "EXPERTISE_RATING": "expertise",
}

_SCHOOLS = ("arcane", "fire", "frost", "holy", "nature", "shadow")
_NUM = r"(\d+(?:\.\d+)?)"

# (regex, handler) - handler gets the match and returns {key: value}.
_EFFECT_PATTERNS: list[tuple[re.Pattern, callable]] = []


def _pat(regex: str):
    def deco(fn):
        _EFFECT_PATTERNS.append((re.compile(regex, re.I), fn))
        return fn
    return deco


@_pat(r"increases damage and healing done by magical spells and effects by up to " + _NUM)
def _spell_power(m):
    v = _n(m.group(1))
    return {"spell_damage": v, "healing": v}


@_pat(r"increases damage done by (arcane|fire|frost|holy|nature|shadow) spells and effects by up to " + _NUM)
def _school_damage(m):
    return {"spell_damage_" + m.group(1).lower(): _n(m.group(2))}


@_pat(r"increases (?:the )?damage done by magical spells and effects by up to " + _NUM)
def _spell_damage_only(m):
    return {"spell_damage": _n(m.group(1))}


@_pat(r"increases healing done by (?:magical )?spells and effects by up to " + _NUM)
def _healing(m):
    return {"healing": _n(m.group(1))}


@_pat(r"improves your chance to hit with spells by " + _NUM + "%")
def _spell_hit(m):
    return {"spell_hit": _n(m.group(1))}


@_pat(r"improves your chance to get a critical strike with spells by " + _NUM + "%")
def _spell_crit(m):
    return {"spell_crit": _n(m.group(1))}


@_pat(r"improves your chance to hit by " + _NUM + "%")
def _hit(m):
    return {"hit": _n(m.group(1))}


@_pat(r"improves your chance to get a critical strike by " + _NUM + "%")
def _crit(m):
    return {"crit": _n(m.group(1))}


@_pat(r"\+" + _NUM + r" ranged attack power")
def _rap(m):
    return {"ranged_attack_power": _n(m.group(1))}


@_pat(r"\+" + _NUM + r" attack power in cat, bear,")
def _feral_ap(m):
    return {"feral_attack_power": _n(m.group(1))}


@_pat(r"^(?:equip: )?\+" + _NUM + r" attack power\.?$")
def _ap(m):
    return {"attack_power": _n(m.group(1))}


@_pat(r"increased defense \+" + _NUM)
def _defense(m):
    return {"defense": _n(m.group(1))}


@_pat(r"increases your chance to dodge an attack by " + _NUM + "%")
def _dodge(m):
    return {"dodge": _n(m.group(1))}


@_pat(r"increases your chance to parry an attack by " + _NUM + "%")
def _parry(m):
    return {"parry": _n(m.group(1))}


@_pat(r"increases your chance to block attacks with a shield by " + _NUM + "%")
def _block(m):
    return {"block": _n(m.group(1))}


@_pat(r"increases the block value of your shield by " + _NUM)
def _block_value(m):
    return {"block_value": _n(m.group(1))}


@_pat(r"restores " + _NUM + r" mana per 5 sec")
def _mp5(m):
    return {"mp5": _n(m.group(1))}


@_pat(r"restores " + _NUM + r" health per 5 sec")
def _hp5(m):
    return {"hp5": _n(m.group(1))}


@_pat(r"^\+" + _NUM + r" (?:to )?all resistances")
def _all_res(m):
    return {"all_resistance": _n(m.group(1))}


@_pat(r"decreases the magical resistances of your spell targets by " + _NUM)
def _spen(m):
    return {"spell_penetration": _n(m.group(1))}


def _n(s: str):
    f = float(s)
    return int(f) if f.is_integer() else f


_SCHOOL_DAMAGE_DONE = re.compile(r"BONUS_STAT_(ARCANE|FIRE|FROST|HOLY|NATURE|SHADOW)_DAMAGE_DONE")


def stat_key(api_type: str) -> str:
    # The Forever API sends some types with a trailing comma ("..._SKILL,").
    api_type = re.sub(r"[^A-Z0-9_]", "", api_type.upper())
    if api_type in _API_STAT_ALIASES:
        return _API_STAT_ALIASES[api_type]
    m = _SCHOOL_DAMAGE_DONE.fullmatch(api_type)
    if m:
        return "spell_damage_" + m.group(1).lower()
    return api_type.lower()


def parse_effect(text: str) -> dict:
    """Return stat bonuses found in one equip-effect description."""
    clean = text.strip()
    out: dict = {}
    for rx, fn in _EFFECT_PATTERNS:
        m = rx.search(clean)
        if m:
            for k, v in fn(m).items():
                out[k] = out.get(k, 0) + v
            break  # one effect line == one bonus
    return out


def add(stats: dict, extra: dict) -> None:
    for k, v in extra.items():
        stats[k] = stats.get(k, 0) + v
