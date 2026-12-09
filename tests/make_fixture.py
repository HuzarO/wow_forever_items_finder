"""Writes tests/fixtures/raw_items.json: hand-made items shaped like /data/wow/item/{id}
responses (all-locale form). Values are illustrative, NOT real game data."""
import json
from pathlib import Path

def loc(s): return {"en_US": s, "de_DE": s + " (de)"}

def item(id, name, q, lvl, req, cls, sub, inv, stats=(), spells=(), armor=None, weapon=None, classes=None):
    prev = {"item": {"id": id}, "name": loc(name), "quality": {"type": q},
            "item_class": {"id": cls}, "item_subclass": {"id": sub}, "inventory_type": {"type": inv},
            "binding": {"type": "ON_ACQUIRE"},
            "stats": [{"type": {"type": t, "name": loc(t.title())}, "value": v} for t, v in stats],
            "spells": [{"spell": {"id": 1000 + i}, "description": loc(d)} for i, d in enumerate(spells)]}
    if armor: prev["armor"] = {"value": armor}
    if weapon:
        mn, mx, spd = weapon
        prev["weapon"] = {"damage": {"min_value": mn, "max_value": mx}, "attack_speed": {"value": spd},
                          "dps": {"value": (mn + mx) / 2 / (spd / 1000)}}
    if classes: prev["requirements"] = {"playable_classes": {"links": [{"id": c} for c in classes]}}
    return {"id": id, "name": loc(name), "quality": {"type": q}, "level": lvl, "required_level": req,
            "item_class": {"id": cls}, "item_subclass": {"id": sub}, "inventory_type": {"type": inv},
            "preview_item": prev}

ITEMS = [
    item(90001, "Shadowweave Hood", "RARE", 58, 53, 4, 1, "HEAD", [("STAMINA", 10), ("INTELLECT", 14)],
         ["Equip: Increases damage done by Shadow spells and effects by up to 25."], armor=70),
    item(90002, "Sash of Whispers", "EPIC", 63, 60, 4, 1, "WAIST", [("STAMINA", 9)],
         ["Equip: Increases damage done by Shadow spells and effects by up to 33."], armor=60),
    item(90003, "Circlet of the Mind", "EPIC", 76, 60, 4, 1, "HEAD", [("STAMINA", 15), ("INTELLECT", 24), ("SPIRIT", 9)],
         ["Equip: Improves your chance to get a critical strike with spells by 2%.",
          "Equip: Increases damage and healing done by magical spells and effects by up to 35."], armor=100),
    item(90004, "Helm of Fury", "EPIC", 66, 60, 4, 4, "HEAD", [("STRENGTH", 17), ("STAMINA", 40)],
         ["Equip: Increased Defense +11.", "Equip: Increases your chance to block attacks with a shield by 1%."], armor=700),
    item(90005, "Quick Strike Band", "EPIC", 67, 60, 4, 0, "FINGER", [("STRENGTH", 8), ("STAMINA", 5)],
         ["Equip: +30 Attack Power.", "Equip: Improves your chance to get a critical strike by 1%."]),
    item(90006, "Stormcaller Blade", "LEGENDARY", 80, 60, 2, 7, "WEAPON", [("AGILITY", 5), ("STAMINA", 8)],
         ["Chance on hit: Blasts your enemy with lightning."], weapon=(44, 115, 1900)),
    item(90007, "Novice Shortbow", "COMMON", 5, 1, 2, 2, "RANGED", [], [], weapon=(3, 6, 2300)),
    item(90008, "Skullcap of the Damned", "EPIC", 66, 60, 4, 1, "HEAD", [("STAMINA", 20), ("INTELLECT", 16)],
         ["Equip: Increases damage and healing done by magical spells and effects by up to 32."],
         armor=80, classes=[9]),
    item(90009, "Bulwark of Embers", "EPIC", 75, 60, 4, 6, "SHIELD", [("STAMINA", 18)],
         ["Equip: Increases the block value of your shield by 30."], armor=3000),
    item(90010, "Lightforged Mace", "RARE", 45, 40, 2, 4, "WEAPONMAINHAND", [("INTELLECT", 8), ("SPELL_POWER", 22)],
         ["Equip: Restores 4 mana per 5 sec."], weapon=(30, 60, 2400)),
    item(90011, "Initiate Robe", "UNCOMMON", 12, 7, 4, 1, "ROBE", [("INTELLECT", 3), ("SPIRIT", 2)], [], armor=20),
    item(90012, "Ravager Axe", "EPIC", 70, 60, 2, 1, "TWOHWEAPON", [("STRENGTH", 25), ("STAMINA", 15)],
         ["Equip: Improves your chance to hit by 1%."], weapon=(150, 250, 3600)),
    item(90013, "Mail of the Hunt", "RARE", 50, 45, 4, 3, "CHEST", [("AGILITY", 20), ("STAMINA", 10)],
         ["Equip: +24 ranged Attack Power."], armor=400),
    {"id": 90014, "name": loc("Healing Potion"), "quality": {"type": "COMMON"}, "level": 25, "required_level": 15,
     "item_class": {"id": 0}, "item_subclass": {"id": 1}, "inventory_type": {"type": "NON_EQUIP"}, "preview_item": {}},
]

if __name__ == "__main__":
    import sys
    here = Path(__file__).resolve().parent
    sys.path.insert(0, str(here.parent / "tools"))
    from normalize import normalize_item
    (here / "fixtures" / "raw_items.json").write_text(json.dumps(ITEMS, indent=1))
    items = [x for x in (normalize_item(r) for r in ITEMS) if x]
    sample = {"namespace": "SAMPLE DATA - run tools/fetch_items.py", "region": "eu",
              "generated": "sample", "items": items}
    (here / "fixtures" / "sample_items.json").write_text(json.dumps(sample, indent=1))
    print("wrote fixtures")
