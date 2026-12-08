"""Turn a raw ``/data/wow/item/{id}`` response into the compact record the addon uses."""
from __future__ import annotations

import re

from stats import add, parse_effect, stat_key

QUALITY = {"POOR": 0, "COMMON": 1, "UNCOMMON": 2, "RARE": 3, "EPIC": 4,
           "LEGENDARY": 5, "ARTIFACT": 6, "HEIRLOOM": 7}
EQUIP_CLASSES = (2, 4)  # Weapon, Armor
# Blizzard's internal NPC-weapon models, test and placeholder items: never obtainable.
INTERNAL_NAME = re.compile(
    r"^(Monster - |Deprecated\b|Test |QA|zz|\[PH\])|\((?:test|old|deprecated|ph)\)"
    r"|\bQATest\b|\bDEPRECATED\b", re.I)


def _loc(v, locale: str):
    """API strings are plain when a locale was requested, else {locale: text}."""
    if isinstance(v, dict):
        return v.get(locale) or v.get("en_US") or next(iter(v.values()), "")
    return v or ""


def normalize_item(raw: dict, locale: str = "en_US") -> dict | None:
    cls = (raw.get("item_class") or {}).get("id")
    if cls not in EQUIP_CLASSES:
        return None
    prev = raw.get("preview_item") or {}
    inv = (raw.get("inventory_type") or prev.get("inventory_type") or {}).get("type", "")
    if inv in ("", "NON_EQUIP"):
        return None
    if INTERNAL_NAME.search(_loc(raw.get("name") or prev.get("name"), "en_US")):
        return None

    stats: dict = {}
    for s in prev.get("stats") or []:
        if s.get("is_negated"):
            continue
        api_type = (s.get("type") or {}).get("type")
        if api_type:
            add(stats, {stat_key(api_type): s.get("value", 0)})
        else:
            # Some stats (e.g. "+10 to All Resistances") come without a type;
            # fall back to parsing their English display text.
            text = _loc((s.get("display") or {}).get("display_string"), "en_US")
            add(stats, parse_effect(text))
    for r in prev.get("resistances") or []:
        add(stats, {r["type"]["type"].lower() + "_resistance": r.get("value", 0)})

    effects = []
    for sp in prev.get("spells") or []:
        en = _loc(sp.get("description"), "en_US")
        if not en:
            continue
        effects.append(_loc(sp.get("description"), locale))
        add(stats, parse_effect(en))

    armor = (prev.get("armor") or {}).get("value")
    if armor:
        stats["armor"] = armor

    item = {
        "id": raw["id"],
        "name": _loc(raw.get("name") or prev.get("name"), locale),
        "q": QUALITY.get((raw.get("quality") or {}).get("type"), 1),
        "ilvl": raw.get("level") or 0,
        "req": raw.get("required_level") or 0,
        "cls": cls,
        "sub": (raw.get("item_subclass") or {}).get("id", 0),
        "slot": inv,
        "stats": stats,
    }
    weapon = prev.get("weapon")
    if weapon:
        dmg = weapon.get("damage") or {}
        item["wpn"] = {
            "min": dmg.get("min_value", 0),
            "max": dmg.get("max_value", 0),
            "speed": round((weapon.get("attack_speed") or {}).get("value", 0) / 1000, 2),
        }
        dps = (weapon.get("dps") or {}).get("value")
        if dps:
            stats["dps"] = round(dps, 1)
    classes = ((prev.get("requirements") or {}).get("playable_classes") or {}).get("links")
    if classes:
        item["classes"] = sorted(c["id"] for c in classes)
    if prev.get("binding"):
        item["bind"] = prev["binding"].get("type")
    if effects:
        item["fx"] = effects
    return item
