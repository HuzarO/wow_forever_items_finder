#!/usr/bin/env python3
"""Build ForeverItemsFinder/Data/Sources.lua: where each item in data/items.json comes from.

Inputs (each optional, at least one needed):

* ``--classicdb`` : CMaNGOS Classic-DB dump (``Full_DB/ClassicDB_*.sql.gz`` from
  https://github.com/cmangos/classic-db, GPL-3.0).  Gives vanilla 1.12 creature drops
  with drop chances, chests, vendors, quest rewards, crafting recipes and spawn points.
  Forever keeps the Classic Era item ids for old content, so this covers old items.
  It knows nothing about items added by Forever, and Forever may have changed drops.
* ``--api`` : ``data/sources_api.json`` from ``tools/fetch_sources.py`` (Blizzard Game Data
  API, Forever namespace): dungeon/raid boss loot from the Encounter Journal and
  profession recipes, if the Forever namespace serves them.  Covers new Forever items.

Usage:
    python3 tools/build_sources.py --classicdb ../classic-db/Full_DB/ClassicDB_1_12_1_z2815.sql.gz \
        [--api data/sources_api.json]
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_lua import lua_val  # noqa: E402

PROFESSIONS = {
    164: "Blacksmithing", 165: "Leatherworking", 171: "Alchemy", 197: "Tailoring",
    202: "Engineering", 333: "Enchanting", 185: "Cooking", 129: "First Aid",
    186: "Mining", 356: "Fishing", 393: "Skinning", 182: "Herbalism",
}
# item_template class 9 (Recipe) subclass -> skill line.
RECIPE_SUBCLASS_SKILL = {1: 165, 2: 197, 3: 202, 4: 164, 5: 185, 6: 171, 7: 129, 8: 333, 9: 356}

# Instance map id -> (name, is_raid, continent map, world x, world y).
# The position is just outside the entrance, taken from the exit area triggers in Classic-DB
# (areatrigger_teleport) or its game_tele table.  Forever-only instances are not known here.
INSTANCES = {
    33: ("Shadowfang Keep", False, 0, -233.0, 1567.5),
    34: ("The Stockade", False, 0, -8766.1, 845.5),
    36: ("The Deadmines", False, 0, -11208.7, 1675.9),
    43: ("Wailing Caverns", False, 1, -738.5, -2217.8),
    47: ("Razorfen Kraul", False, 1, -4463.3, -1664.3),
    48: ("Blackfathom Deeps", False, 1, 4246.7, 743.4),
    70: ("Uldaman", False, 0, -6066.3, -2954.6),
    90: ("Gnomeregan", False, 0, -5162.6, 927.8),
    109: ("Sunken Temple", False, 0, -10176.6, -3995.4),
    129: ("Razorfen Downs", False, 1, -4659.6, -2524.2),
    189: ("Scarlet Monastery", False, 0, 2915.3, -801.6),
    209: ("Zul'Farrak", False, 1, -6795.6, -2890.7),
    229: ("Blackrock Spire", False, 0, -7524.7, -1228.4),
    230: ("Blackrock Depths", False, 0, -7178.4, -922.2),
    249: ("Onyxia's Lair", True, 1, -4750.4, -3754.4),
    289: ("Scholomance", False, 0, 1273.9, -2553.1),
    309: ("Zul'Gurub", True, 0, -11916.2, -1206.9),
    329: ("Stratholme", False, 0, 3352.9, -3379.0),
    349: ("Maraudon", False, 1, -1182.8, 2877.4),
    389: ("Ragefire Chasm", False, 1, 1815.0, -4419.2),
    409: ("Molten Core", True, 0, -7508.3, -1039.7),
    429: ("Dire Maul", False, 1, -3829.7, 1250.5),
    469: ("Blackwing Lair", True, 0, -7524.7, -1228.4),
    509: ("Ruins of Ahn'Qiraj", True, 1, -8415.7, 1502.4),
    531: ("Temple of Ahn'Qiraj", True, 1, -8239.0, 1993.3),
    533: ("Naxxramas", True, 0, 3125.0, -3748.0),
}

MAX_SPAWNS = 5          # spawn points kept per creature/object (spread out)
MAX_DROPS = 8           # creature/object sources kept per item, best chance first
WORLD_DROP_MOBS = 25    # an item dropped this widely through shared loot tables is a "world drop"
WORLD_POOL_ITEMS = 40   # a shared loot table with this many items is a random world-drop pool
MIN_CHANCE = 0.01       # %; rarer named-creature drops are noise
MAT_DROPS = 6           # crafting materials: best creatures listed even when it is a world drop
MAX_NODE_SPAWNS = 8     # herb and ore nodes: points kept per continent


def _norm_name(s: str) -> str:
    return re.sub(r"[^a-z0-9]", "", (s or "").lower())


def _round_chance(c: float) -> float:
    if c >= 10:
        return round(c)
    if c >= 1:
        return round(c, 1)
    return round(c, 2)


def spread(points, k=MAX_SPAWNS):
    """Pick up to k points that are far from each other (farthest-point sampling)."""
    pts = sorted(set(points))
    if len(pts) <= k:
        return pts
    chosen = [pts[0]]
    while len(chosen) < k:
        best = max(pts, key=lambda p: min((p[0] - c[0]) ** 2 + (p[1] - c[1]) ** 2 for c in chosen))
        chosen.append(best)
    return chosen


class LootResolver:
    """Expands CMaNGOS loot templates (groups and references) into item -> chance (%)."""

    def __init__(self, tables: dict[str, list[dict]]):
        self.t = {}
        for name, rows in tables.items():
            d = defaultdict(list)
            for r in rows:
                d[r["entry"]].append(r)
            self.t[name] = d
        self._cache = {}

    def resolve(self, table: str, entry: int, depth: int = 0) -> dict[int, tuple[float, bool]]:
        """item -> (chance %, came through a shared reference table)."""
        key = (table, entry)
        if key in self._cache:
            return self._cache[key]
        out: dict[int, tuple[float, bool]] = {}

        def add(item, chance, via_ref):
            old = out.get(item)
            if old is None or chance > old[0]:
                out[item] = (chance, via_ref or (old[1] if old else False))

        rows = self.t[table].get(entry, [])
        groups = defaultdict(list)
        for r in rows:
            groups[r["groupid"] or 0].append(r)
        for gid, grp in groups.items():
            explicit = sum(abs(r["ChanceOrQuestChance"] or 0) for r in grp)
            zeros = [r for r in grp if not r["ChanceOrQuestChance"]]
            share = max(0.0, 100.0 - explicit) / len(zeros) if (gid and zeros) else 0.0
            for r in grp:
                c = abs(r["ChanceOrQuestChance"] or 0) or (share if gid else 100.0)
                ref = r["mincountOrRef"] or 0
                if ref < 0:
                    if depth > 4:
                        continue
                    inner = self.resolve("reference_loot_template", -ref, depth + 1)
                    # big shared tables are the random "world drop" pools
                    big = len(inner) >= WORLD_POOL_ITEMS
                    for it, (ic, iref) in inner.items():
                        add(it, c * ic / 100.0, big or iref)
                else:
                    add(r["item"], c, False)
        self._cache[key] = out
        return out


from normalize import INTERNAL_NAME  # noqa: E402


def from_classicdb(path: str, wanted: dict[int, str], extra: dict | None = None,
                   api_recipes: list | None = None, items_json: dict | None = None):
    """With api_recipes, also builds the recipe tables (returned as a 7th value)."""
    from classicdb import read_tables

    tables = read_tables(path, {
        "creature_template", "creature", "creature_loot_template", "reference_loot_template",
        "gameobject_template", "gameobject", "gameobject_loot_template", "item_loot_template",
        "npc_vendor", "npc_vendor_template", "quest_template", "creature_questrelation",
        "gameobject_questrelation", "item_template", "spell_template", "npc_trainer",
        "npc_trainer_template", "skinning_loot_template", "fishing_loot_template",
    })
    print({k: len(v) for k, v in tables.items()}, file=sys.stderr)

    item_tpl = {r["entry"]: r for r in tables["item_template"]}
    # Only trust the emulator data for ids that still name the same item on Forever.
    same = {i for i, n in wanted.items() if i in item_tpl and _norm_name(item_tpl[i]["name"]) == _norm_name(n)}
    renamed = sorted(i for i in wanted if i in item_tpl and i not in same)
    # Ids the API does not serve (see --extra-items): trust Classic-DB for its armor and weapons;
    # the addon checks the name in game before showing them.
    for i in list(extra or {}):
        t = item_tpl.get(i)
        if t is None:
            continue
        if (int(t["class"]) in (2, 4) and int(t.get("InventoryType") or 0) > 0
                and not INTERNAL_NAME.search(t["name"]) and not t["name"].startswith("Deprecated")):
            extra[i] = t["name"]
            same.add(i)
        else:
            del extra[i]
    print(f"Classic-DB: {len(same)} of {len(wanted)} item ids match by name, "
          f"{len(renamed)} renamed on Forever (skipped), "
          f"{len(wanted) - len(same) - len(renamed)} unknown (new on Forever)", file=sys.stderr)

    loot = LootResolver({k: tables[k] for k in (
        "creature_loot_template", "reference_loot_template", "gameobject_loot_template", "item_loot_template",
        "skinning_loot_template", "fishing_loot_template")})

    sources: dict[int, list] = defaultdict(list)
    used_npcs, used_objs, used_quests, used_items = set(), set(), set(), set()
    crafts = {}

    # --- creature drops -----------------------------------------------------
    ctpl = {r["Entry"]: r for r in tables["creature_template"]}
    spawns = defaultdict(list)
    for r in tables["creature"]:
        spawns[r["id"]].append((r["map"], r["position_x"], r["position_y"]))

    # --- profession recipes (Recipes.lua) -------------------------------------
    recipe_data = None
    if api_recipes is not None:
        import recipes as R
        r_spells = {r["Id"]: r for r in tables["spell_template"]}
        r_learn = {}
        for sid, sp in r_spells.items():
            for e in (1, 2, 3):
                if sp[f"Effect{e}"] == 36 and sp[f"EffectTriggerSpell{e}"]:
                    r_learn[sid] = sp[f"EffectTriggerSpell{e}"]
        info = R.classic_info(tables, r_spells, item_tpl, ctpl, spawns, r_learn)
        gtpl0 = {r["entry"]: r for r in tables["gameobject_template"]}
        recipe_data = R.build(api_recipes, info, item_tpl, items_json or {}, ctpl,
                              R.faction_sides(ctpl, spawns), R.focus_names(gtpl0))
        recipe_data["materials_set"] = set()
        recipe_data["prices"] = R.recipe_item_prices(item_tpl, recipe_data["recipe_items"])
        for rid in recipe_data["recipe_items"]:
            same.add(rid)
            used_items.add(rid)
        used_npcs.update(recipe_data["npcs"])
    # crafting materials (reagents, tools, crafted goods): sources for them too
    materials = set()
    if recipe_data:
        for mid, mname in recipe_data["materials"].items():
            t = item_tpl.get(mid)
            if not t or INTERNAL_NAME.search(t["name"]):
                continue
            if mname and _norm_name(mname) != _norm_name(t["name"]):
                continue
            if mid not in same:
                materials.add(mid)
                recipe_data["materials_set"].add(mid)
            same.add(mid)
            used_items.add(mid)

    drops = defaultdict(list)  # item -> [(chance, npc, via_ref)]
    for npc, t in ctpl.items():
        lid = t.get("LootId") or 0
        if not lid:
            continue
        for item, (chance, via_ref) in loot.resolve("creature_loot_template", lid).items():
            if item in same:
                drops[item].append((chance, npc, via_ref))

    for item, lst in drops.items():
        ref_mobs = [x for x in lst if x[2]]
        direct = sorted((x for x in lst if not x[2]), reverse=True)
        if len(ref_mobs) >= WORLD_DROP_MOBS:
            lv = [ctpl[n]["MinLevel"] for _, n, _ in ref_mobs] + [ctpl[n]["MaxLevel"] for _, n, _ in ref_mobs]
            sources[item].append(["w", len(ref_mobs), min(lv), max(lv)])
        else:
            direct = sorted(lst, reverse=True)
        for chance, npc, _ in direct[:MAX_DROPS]:
            if chance < MIN_CHANCE and len(direct) > 1:
                continue
            sources[item].append(["d", npc, _round_chance(chance)])
            used_npcs.add(npc)
        if item in materials and len(lst) >= WORLD_DROP_MOBS:
            # cloth and the like: a summary, and the mobs that drop it most and spawn in many places
            if len(ref_mobs) < WORLD_DROP_MOBS:
                lv = [ctpl[n]["MinLevel"] for _, n, _ in lst] + [ctpl[n]["MaxLevel"] for _, n, _ in lst]
                sources[item].append(["w", len(lst), min(lv), max(lv)])
            have = {n for _, n, _ in direct[:MAX_DROPS]}
            best = sorted((x for x in lst if x[1] not in have and len(spawns.get(x[1], [])) >= 3),
                          key=lambda x: (-round(x[0], -1), -len(spawns[x[1]])))
            for chance, npc, _ in best[:MAT_DROPS]:
                sources[item].append(["d", npc, _round_chance(chance)])
                used_npcs.add(npc)

    # --- skinning ------------------------------------------------------------------
    if materials:
        skins = defaultdict(list)
        for npc, t in ctpl.items():
            lid = t.get("SkinningLootId") or 0
            if not lid or npc not in spawns:
                continue
            for item, (chance, _) in loot.resolve("skinning_loot_template", lid).items():
                if item in same:
                    skins[item].append((chance, npc))
        for item, lst in skins.items():
            lv = [ctpl[n]["MinLevel"] for _, n in lst] + [ctpl[n]["MaxLevel"] for _, n in lst]
            sources[item].append(["sk", len(lst), min(lv), max(lv)])
            for chance, npc in sorted(lst, key=lambda x: (-round(x[0]), -len(spawns[x[1]])))[:4]:
                sources[item].append(["k", npc, _round_chance(chance)])
                used_npcs.add(npc)

    # --- fishing (zones named in the Classic-DB comments) -----------------------------
    if materials and tables.get("fishing_loot_template"):
        fish = defaultdict(set)
        for r in tables["fishing_loot_template"]:
            zones = [z.strip() for z in re.findall(r"([A-Z][A-Za-z' ]+?)\s*\(\d+\)", r.get("comments") or "")]
            for item, _ in loot.resolve("fishing_loot_template", r["entry"]).items():
                if item in same:
                    fish[item].update(z for z in zones if z and z != "Zone Area")
        for item, zones in fish.items():
            sources[item].append(["f", ", ".join(sorted(zones)[:6])])

    # --- chests and other objects --------------------------------------------
    gtpl = {r["entry"]: r for r in tables["gameobject_template"]}
    gspawns = defaultdict(list)
    for r in tables["gameobject"]:
        gspawns[r["id"]].append((r["map"], r["position_x"], r["position_y"]))
    odrops = defaultdict(list)
    node_objs = set()
    for go, t in gtpl.items():
        if t["type"] != 3 or not t["data1"] or go not in gspawns:
            continue
        table = loot.resolve("gameobject_loot_template", t["data1"])
        if len(table) >= WORLD_POOL_ITEMS:  # random treasure chest
            continue
        for item, (chance, pool) in table.items():
            if item in same and not pool:
                odrops[item].append((chance, go))
                if item in materials:
                    node_objs.add(go)
    merged = set()
    for item, lst in odrops.items():
        if item in materials:
            # one line per kind of node: "Peacebloom" exists as several object ids
            by_name = defaultdict(list)
            for chance, go in lst:
                by_name[gtpl[go]["name"]].append((chance, go))
            lst = []
            for group in by_name.values():
                group.sort(key=lambda x: x[1])
                canon = group[0][1]
                for _, go in group[1:]:
                    if (canon, go) not in merged:
                        merged.add((canon, go))
                        gspawns[canon] = gspawns[canon] + gspawns[go]
                lst.append((max(c for c, _ in group), canon))
        if len(lst) > MAX_DROPS * 3:  # generic treasure chests everywhere
            continue
        for chance, go in sorted(lst, reverse=True)[:MAX_DROPS]:
            sources[item].append(["o", go, _round_chance(chance)])
            used_objs.add(go)

    # --- containers (bags, lockboxes, clams) ---------------------------------
    containers = defaultdict(list)
    for entry in {r["entry"] for r in tables["item_loot_template"]}:
        for item, (chance, _) in loot.resolve("item_loot_template", entry).items():
            if item in same:
                containers[item].append((chance, entry))
    for item, lst in containers.items():
        for chance, box in sorted(lst, reverse=True)[:4]:
            sources[item].append(["i", box, _round_chance(chance)])
            used_items.add(box)

    # --- vendors ---------------------------------------------------------------
    vtpl = defaultdict(list)
    for r in tables["npc_vendor_template"]:
        vtpl[r["entry"]].append(r)
    vendors = defaultdict(set)
    for r in tables["npc_vendor"]:
        vendors[r["item"]].add((r["entry"], r["maxcount"] or 0))
    for npc, t in ctpl.items():
        for r in vtpl.get(t.get("VendorTemplateId") or 0, []):
            vendors[r["item"]].add((npc, r["maxcount"] or 0))
    if recipe_data:
        recipe_data["vendor_prices"] = R.vendor_prices(item_tpl, recipe_data["materials_set"], vendors)
    for item, lst in vendors.items():
        if item not in same:
            continue
        for npc, limited in sorted(lst)[:MAX_DROPS]:
            if npc not in spawns:
                continue
            sources[item].append(["v", npc, 1 if limited else 0])
            used_npcs.add(npc)

    # --- quest rewards ---------------------------------------------------------
    quests = {}
    for q in tables["quest_template"]:
        rewards = [(q[f"RewItemId{i}"], 0) for i in range(1, 5)] + [(q[f"RewChoiceItemId{i}"], 1) for i in range(1, 7)]
        for item, choice in rewards:
            if item in same:
                sources[item].append(["q", q["entry"], choice])
                used_quests.add(q["entry"])
                quests[q["entry"]] = q
    if recipe_data:
        qtpl = {q["entry"]: q for q in tables["quest_template"]}
        for qid in recipe_data["quests"]:
            if qid in qtpl:
                used_quests.add(qid)
                quests[qid] = qtpl[qid]
    givers = defaultdict(lambda: {"npc": [], "obj": []})
    for r in tables["creature_questrelation"]:
        if r["quest"] in used_quests and r["id"] in spawns:
            givers[r["quest"]]["npc"].append(r["id"])
            used_npcs.add(r["id"])
    for r in tables["gameobject_questrelation"]:
        if r["quest"] in used_quests and r["id"] in gspawns:
            givers[r["quest"]]["obj"].append(r["id"])
            used_objs.add(r["id"])

    # --- crafting --------------------------------------------------------------
    spells = {r["Id"]: r for r in tables["spell_template"]}
    learn_to_craft = {}
    for sid, s in spells.items():
        for e in (1, 2, 3):
            if s[f"Effect{e}"] == 36 and s[f"EffectTriggerSpell{e}"]:
                learn_to_craft[sid] = s[f"EffectTriggerSpell{e}"]
    skill_of, rank_of, trainable = {}, {}, set()
    for r in tables["npc_trainer"] + tables["npc_trainer_template"]:
        sid = learn_to_craft.get(r["spell"], r["spell"])
        if r["reqskill"]:
            skill_of.setdefault(sid, r["reqskill"])
            rank_of[sid] = min(rank_of.get(sid, 999), r["reqskillvalue"] or 0)
            trainable.add(sid)
    recipe_of = defaultdict(list)
    for it in item_tpl.values():
        if it["class"] != 9:
            continue
        for k in (1, 2):
            sid = learn_to_craft.get(it[f"spellid_{k}"], it[f"spellid_{k}"])
            if sid and sid in spells:
                recipe_of[sid].append(it["entry"])
                skill_of.setdefault(sid, it["RequiredSkill"] or RECIPE_SUBCLASS_SKILL.get(it["subclass"], 0))
                rank_of.setdefault(sid, it["RequiredSkillRank"] or 0)
    for sid, s in spells.items():
        for e in (1, 2, 3):
            if s[f"Effect{e}"] != 24:
                continue
            item = s[f"EffectItemType{e}"]
            if item in same and sid not in skill_of and recipe_data and sid in recipe_data["recipes"]:
                skill_of[sid] = recipe_data["recipes"][sid]["p"]  # starter recipe, known with the profession
                rank_of.setdefault(sid, recipe_data["recipes"][sid].get("s", 1))
            if item not in same or sid not in skill_of:
                continue
            reagents = []
            for k in range(1, 9):
                if s[f"Reagent{k}"] and s[f"Reagent{k}"] > 0:
                    reagents += [s[f"Reagent{k}"], s[f"ReagentCount{k}"]]
                    used_items.add(s[f"Reagent{k}"])
            rec = {"n": s["SpellName"], "p": skill_of[sid], "s": rank_of.get(sid, 0), "r": reagents}
            if recipe_of.get(sid):
                rec["rc"] = sorted(recipe_of[sid])[0]
                used_items.add(rec["rc"])
                # the recipe item has its own sources (drop/vendor); add them for the UI
                for rid in recipe_of[sid]:
                    if rid not in same:
                        same.add(rid)
            if sid in trainable:
                rec["t"] = 1
            crafts[sid] = rec
            sources[item].append(["c", sid])

    # recipes: find where the recipe items themselves come from (vendors and drops)
    recipe_items = {c["rc"] for c in crafts.values() if "rc" in c}
    for rid in recipe_items:
        if rid in sources:
            continue
        lst = sorted(drops.get(rid, []), reverse=True)
        if not lst:
            for npc, t in ctpl.items():
                lid = t.get("LootId") or 0
                if lid:
                    hit = loot.resolve("creature_loot_template", lid).get(rid)
                    if hit:
                        lst.append((hit[0], npc, hit[1]))
            lst.sort(reverse=True)
        if len([x for x in lst if x[2]]) >= WORLD_DROP_MOBS:
            ref = [x for x in lst if x[2]]
            lv = [ctpl[n]["MinLevel"] for _, n, _ in ref] + [ctpl[n]["MaxLevel"] for _, n, _ in ref]
            sources[rid].append(["w", len(ref), min(lv), max(lv)])
            lst = [x for x in lst if not x[2]]
        for chance, npc, _ in lst[:4]:
            sources[rid].append(["d", npc, _round_chance(chance)])
            used_npcs.add(npc)
        for npc, limited in sorted(vendors.get(rid, []))[:4]:
            if npc in spawns:
                sources[rid].append(["v", npc, 1 if limited else 0])
                used_npcs.add(npc)

    # --- referenced entities -----------------------------------------------------
    def place(points):
        if not points:
            return None
        maps = Counter(p[0] for p in points)
        m = maps.most_common(1)[0][0]
        if m not in (0, 1):
            return {"m": m}
        pts = spread([(round(x), round(y)) for mm, x, y in points if mm == m])
        return {"m": m, "p": [v for p in pts for v in p]}

    npcs = {}
    for n in sorted(used_npcs):
        t = ctpl.get(n)
        if not t:
            continue
        rec = {"n": t["Name"], "l": [t["MinLevel"], t["MaxLevel"]]}
        if t["Rank"]:
            rec["r"] = t["Rank"]
        if t.get("SubName"):
            rec["t"] = t["SubName"]
        if recipe_data and n in recipe_data["sides"]:
            rec["f"] = recipe_data["sides"][n]
        pl = place(spawns.get(n))
        if pl:
            rec.update(pl)
        npcs[n] = rec
    def place_node(points):
        # herb and ore nodes grow on both continents: keep points on each
        out = {}
        by_map = defaultdict(list)
        for mm, x, y in points or []:
            if mm in (0, 1):
                by_map[mm].append((round(x), round(y)))
        for i, (mm, pts) in enumerate(sorted(by_map.items(), key=lambda kv: -len(kv[1]))):
            sp = spread(pts, MAX_NODE_SPAWNS)
            suffix = "" if i == 0 else "2"
            out["m" + suffix] = mm
            out["p" + suffix] = [v for p in sp for v in p]
        return out or place(points)

    objects = {}
    for o in sorted(used_objs):
        t = gtpl.get(o)
        if not t:
            continue
        rec = {"n": t["name"]}
        if o in node_objs:
            loot_names = {_norm_name(item_tpl[i]["name"]) for i in
                          loot.resolve("gameobject_loot_template", t["data1"]) if i in item_tpl}
            if re.search(r"(Vein|Deposit)$", t["name"]):
                rec["g"] = "ore"
            elif _norm_name(t["name"]) in loot_names:
                rec["g"] = "herb"
        pl = place_node(gspawns.get(o)) if o in node_objs else place(gspawns.get(o))
        if pl:
            rec.update(pl)
        objects[o] = rec
    qout = {}
    for qid in sorted(used_quests):
        q = quests[qid]
        rec = {"n": q["Title"], "l": q["QuestLevel"] or q["MinLevel"] or 0}
        races = q["RequiredRaces"] or 0
        if races and races & ~0x4D == 0:
            rec["f"] = "A"
        elif races and races & ~0xB2 == 0:
            rec["f"] = "H"
        if givers[qid]["npc"]:
            rec["g"] = sorted(givers[qid]["npc"])[:4]
        if givers[qid]["obj"]:
            rec["go"] = sorted(givers[qid]["obj"])[:2]
        qout[qid] = rec
    names = {i: item_tpl[i]["name"] for i in sorted(used_items) if i in item_tpl}
    if recipe_data is not None:
        return sources, npcs, objects, qout, crafts, names, recipe_data
    return sources, npcs, objects, qout, crafts, names


def from_api(path: str, wanted: dict[int, str]):
    """Merge data/sources_api.json (journal loot and professions from the Forever namespace)."""
    data = json.loads(Path(path).read_text())
    sources = defaultdict(list)
    encounters, crafts, names = {}, {}, {}
    instances = {i["id"]: i for i in data.get("instances", [])}
    for enc in data.get("encounters", []):
        inst = instances.get(enc.get("instance"), {})
        hit = False
        for item in enc.get("items", []):
            if item in wanted:
                sources[item].append(["b", enc["id"]])
                hit = True
        if hit:
            rec = {"n": enc["name"], "i": inst.get("name", "?")}
            if inst.get("map"):
                rec["m"] = inst["map"]
            if inst.get("type") == "RAID":
                rec["raid"] = 1
            encounters[enc["id"]] = rec
    for r in data.get("recipes", []):
        if "[DNT]" in (r.get("profession") or "") or "[DNT]" in (r.get("name") or ""):
            continue
        made = [i for i in (r.get("item"), r.get("item_a"), r.get("item_h")) if i]
        hit = [i for i in made if i in wanted]
        if not hit:
            continue
        sid = -r["id"]  # negative: Blizzard recipe id, not a spell id
        reagents = []
        for rg in r.get("reagents", []):
            reagents += [rg["id"], rg["count"]]
            names[rg["id"]] = rg.get("name", "")
        crafts[sid] = {"n": r["name"], "p": r.get("skill", 0), "pn": r.get("profession", ""), "r": reagents}
        if r.get("tier"):
            crafts[sid]["tier"] = r["tier"]
        for i in hit:
            sources[i].append(["c", sid])
    return sources, encounters, crafts, names


SYNTH_ENCOUNTER = 9000000   # ids for loot tables without a DungeonEncounterID (trash, rares)
MIN_MEASURED = 20           # looted corpses on Forever before a measured chance replaces Classic-DB's


def from_dcf(path: str, wanted: dict[int, str], data: dict):
    """Boss loot from data/loot_dcf.json (Dungeon Crawler Forever, GPL-3.0; AtlasLoot Forever facts)."""
    dcf = json.loads(Path(path).read_text())
    for k, v in dcf["instances"].items():
        rec = data["Instances"].setdefault(int(k), {"n": v["n"], "raid": v["raid"]})
        if v.get("e"):
            rec["e"] = v["e"]
    enc_ids, synth = {}, SYNTH_ENCOUNTER
    for key in sorted(dcf["encounters"]):
        if key.isdigit():
            enc_ids[key] = int(key)
        else:
            synth += 1
            enc_ids[key] = synth
    npc_names = {i: _norm_name(n.get("n", "")) for i, n in data["SourceNpcs"].items()}
    added = 0
    for iid, recs in dcf["items"].items():
        item = int(iid)
        if item not in wanted:
            continue
        have = {npc_names.get(s[1]) for s in data["Sources"].get(item, []) if s[0] == "d"}
        for rec in recs:
            enc = dcf["encounters"][rec[0]]
            if _norm_name(enc["n"]) in have:
                continue  # Classic-DB already has this boss with its spawn position
            eid = enc_ids[rec[0]]
            inst = data["Instances"].get(enc["m"], {})
            data["SourceEncounters"][eid] = {
                "n": "Trash mobs" if enc["n"].lower() == "trash" else enc["n"],
                "i": inst.get("n", "?"), "m": enc["m"], **({"raid": 1} if inst.get("raid") else {})}
            src = ["b", eid, rec[1] or 0]
            if len(rec) > 2:
                src.append(1)  # added by WoW: Forever
            data["Sources"][item].append(src)
            added += 1
    data["info"]["loot"] = dcf.get("imported", "")
    print(f"  boss loot: {added} item sources from {path}", file=sys.stderr)


def from_droptables(path: str, wanted: dict[int, str], data: dict):
    """Drop chances measured on WoW: Forever (Forever Drop Tables contributors, CC BY-SA 4.0)."""
    dt = json.loads(Path(path).read_text())
    replaced = added = 0
    for iid, recs in dt["items"].items():
        item = int(iid)
        if item not in wanted:
            continue
        srcs = data["Sources"][item]
        for npc, chance, corpses in recs:
            chance = _round_chance(chance)
            old = next((s for s in srcs if s[0] == "d" and s[1] == npc), None)
            if old:
                if corpses >= MIN_MEASURED:
                    old[2] = chance
                    del old[3:]
                    old.append(corpses)
                    replaced += 1
                continue
            if npc not in data["SourceNpcs"]:
                n = dt["npcs"].get(str(npc))
                if not n:
                    continue
                data["SourceNpcs"][npc] = n
            srcs.append(["d", npc, chance, corpses])
            added += 1
    data["info"]["droptables"] = dt.get("imported", "")
    print(f"  Forever Drop Tables: {replaced} chances replaced, {added} new drops", file=sys.stderr)


def build_lua(data: dict) -> str:
    lines = [
        "-- Generated by tools/build_sources.py. Do not edit by hand.",
        "-- Vanilla drop/vendor/quest/crafting data derived from CMaNGOS Classic-DB",
        "-- (https://github.com/cmangos/classic-db), GPL-3.0. See Data/LICENSE-classic-db.txt.",
        "-- Boss loot from Dungeon Crawler Forever (GPL-3.0, facts from AtlasLoot Forever); drop chances",
        "-- measured on WoW: Forever by Forever Drop Tables contributors",
        "-- (https://github.com/valcheffnet/DropTables), CC BY-SA 4.0. See Data/LICENSE-data.txt.",
        "local _, ns = ...",
        "ns.SourceInfo = " + lua_val(data["info"]),
        "ns.Professions = " + lua_val(PROFESSIONS),
        "ns.Instances = " + lua_val(dict(sorted(data["Instances"].items()))),
    ]
    for key in ("SourceNpcs", "SourceObjects", "SourceQuests", "SourceCrafts", "SourceEncounters",
                "SourceItemNames"):
        lines.append(f"ns.{key} = {{}}")
        tbl = data[key]
        ids = sorted(tbl)
        for start in range(0, len(ids), 1500):
            lines.append(f"do local T = ns.{key}")
            lines.extend(f"T[{i}]={lua_val(tbl[i])}" for i in ids[start:start + 1500])
            lines.append("end")
    lines.append("-- items the Web API does not serve: loaded from the game client by ItemCache.lua;")
    lines.append("-- a string is the Classic-DB name the item must still have")
    lines.append("ns.ExtraItems = " + lua_val(data.get("ExtraItems", {})))
    lines.append("ns.Sources = {}")
    ids = sorted(data["Sources"])
    for start in range(0, len(ids), 1500):
        lines.append("do local S = ns.Sources")
        lines.extend(f"S[{i}]={lua_val(data['Sources'][i])}" for i in ids[start:start + 1500])
        lines.append("end")
    return "\n".join(lines) + "\n"


def build_recipes_lua(rd: dict) -> str:
    lines = [
        "-- Generated by tools/build_sources.py --recipes-out. Do not edit by hand.",
        "-- Recipe list, reagents and crafted items: Blizzard Game Data API (WoW: Forever namespace).",
        "-- Skill levels, trainers, recipe items and quests derived from CMaNGOS Classic-DB",
        "-- (https://github.com/cmangos/classic-db), GPL-3.0. See Data/LICENSE-classic-db.txt.",
        "-- Fields: n name, p profession skill line, c crafted item, cc count, r reagents {id,count,...},",
        "-- s required skill, t trainer group (ns.RecipeTrainers), tc trainer cost (copper),",
        "-- ri recipe items, q quests, st starter recipe, tl tools, fo crafting station,",
        "-- ic {itemClass, subClass} of the crafted item, new = not in Classic-DB (added by Forever),",
        "-- d what the recipe does (API description, e.g. the effect of an enchant).",
        "local _, ns = ...",
        "ns.RecipeInfo = " + lua_val(rd["info"]),
        "ns.RecipeTrainers = " + lua_val({i + 1: g for i, g in enumerate(rd["groups"])}),
        "ns.RecipeItemPrices = " + lua_val(dict(sorted(rd["prices"].items()))),
        "-- Copper per piece of reagents that vendors sell without a stock limit.",
        "ns.VendorPrices = " + lua_val(rd.get("vendor_prices", {})),
        "ns.Recipes = {}",
    ]
    ids = sorted(rd["recipes"])
    for start in range(0, len(ids), 1000):
        lines.append("do local R = ns.Recipes")
        lines.extend(f"R[{i}]={lua_val(rd['recipes'][i])}" for i in ids[start:start + 1000])
        lines.append("end")
    return "\n".join(lines) + "\n"


ORDER = {"b": 0, "d": 1, "o": 2, "q": 3, "c": 4, "v": 5, "i": 6, "w": 7, "sk": 8, "k": 9, "f": 10}
# crafting materials: gathering and buying first, then crafting, mob drops last
MAT_ORDER = {"o": 0, "sk": 1, "k": 2, "f": 3, "v": 4, "c": 5, "w": 6, "d": 7, "b": 8, "q": 9, "i": 10}


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--items", default="data/items.json")
    p.add_argument("--classicdb", help="path to ClassicDB_*.sql(.gz)")
    p.add_argument("--api", help="data/sources_api.json from fetch_sources.py")
    p.add_argument("--loot-dcf", help="data/loot_dcf.json from import_loot.py")
    p.add_argument("--droptables", help="data/droptables.json from import_loot.py")
    p.add_argument("--extra-items", help="data/extra_item_ids.txt: ids the API does not serve; their "
                   "sources are kept and the addon loads the items from the game client")
    p.add_argument("--out", default="ForeverItemsFinder/Data/Sources.lua")
    p.add_argument("--recipes-out", help="also write the recipe database (needs --classicdb and --api), "
                   "e.g. ForeverItemsFinder/Data/Recipes.lua")
    a = p.parse_args(argv)
    if not a.classicdb and not a.api:
        p.error("give --classicdb and/or --api")
    if a.recipes_out and not (a.classicdb and a.api):
        p.error("--recipes-out needs --classicdb and --api")

    items_list = json.loads(Path(a.items).read_text())["items"]
    wanted = {it["id"]: it["name"] for it in items_list}
    extra: dict[int, object] = {}
    if a.extra_items:
        for line in Path(a.extra_items).read_text().splitlines():
            line = line.split("#", 1)[0].strip()
            if line.isdigit() and int(line) not in wanted:
                extra[int(line)] = True  # True: Forever-only id, name unknown here
    data = {"Sources": defaultdict(list), "SourceNpcs": {}, "SourceObjects": {}, "SourceQuests": {},
            "SourceCrafts": {}, "SourceEncounters": {}, "SourceItemNames": {},
            "info": {"classicdb": "", "api": ""},
            "Instances": {k: {"n": v[0], "raid": v[1], "m": v[2], "x": v[3], "y": v[4]}
                          for k, v in INSTANCES.items()}}
    recipe_data = None
    if a.classicdb:
        api_recipes = json.loads(Path(a.api).read_text()).get("recipes", []) if a.recipes_out else None
        res = from_classicdb(a.classicdb, wanted, extra, api_recipes, {it["id"]: it for it in items_list})
        s, npcs, objs, quests, crafts, names = res[:6]
        if a.recipes_out:
            recipe_data = res[6]
        for k, v in s.items():
            data["Sources"][k] += v
        data["SourceNpcs"], data["SourceObjects"], data["SourceQuests"] = npcs, objs, quests
        data["SourceCrafts"].update(crafts)
        data["SourceItemNames"].update(names)
        data["info"]["classicdb"] = Path(a.classicdb).name.split(".")[0]
    known = dict(wanted)
    wanted = {**wanted, **{i: (n if isinstance(n, str) else "") for i, n in extra.items()}}
    if a.api:
        s, encs, crafts, names = from_api(a.api, wanted)
        for k, v in s.items():
            data["Sources"][k] = v + data["Sources"][k]  # Forever's own data first
        data["SourceEncounters"] = encs
        data["SourceCrafts"].update(crafts)
        for k, v in names.items():
            data["SourceItemNames"].setdefault(k, v)
        data["info"]["api"] = json.loads(Path(a.api).read_text()).get("namespace", "?")
    if a.droptables:
        from_droptables(a.droptables, wanted, data)
    if a.loot_dcf:
        from_dcf(a.loot_dcf, wanted, data)
    # An item crafted in both: keep Forever's recipe (reagents may be reworked) and take the
    # skill level, recipe item and trainer flag from Classic-DB.
    for k, v in data["Sources"].items():
        api = [x for x in v if x[0] == "c" and x[1] < 0]
        old = [x for x in v if x[0] == "c" and x[1] > 0]
        if api and old:
            new, c = data["SourceCrafts"][api[0][1]], data["SourceCrafts"][old[0][1]]
            for key in ("s", "rc", "t"):
                if key in c:
                    new.setdefault(key, c[key])
            data["Sources"][k] = [x for x in v if not (x[0] == "c" and x[1] > 0)]
    used_crafts = {x[1] for v in data["Sources"].values() for x in v if x[0] == "c"}
    data["SourceCrafts"] = {k: c for k, c in data["SourceCrafts"].items() if k in used_crafts}
    mats = recipe_data["materials_set"] if recipe_data else set()
    for k, v in data["Sources"].items():
        seen, uniq, drops = set(), [], 0
        order = MAT_ORDER if k in mats else ORDER
        if k in mats and any(x[0] in ("o", "v", "sk", "c", "f") for x in v):
            v = [x for x in v if not (x[0] == "d" and len(x) > 2 and x[2] < 1)]
        for src in sorted(v, key=lambda s: (order.get(s[0], 9), -(s[2] if s[0] in ("b", "d", "o") and len(s) > 2 else 0))):
            key = tuple(src[:2])
            if key not in seen:
                seen.add(key)
                if src[0] == "d":
                    drops += 1
                    if drops > MAX_DROPS + (MAT_DROPS if k in mats else 2):
                        continue
                uniq.append(src)
        data["Sources"][k] = uniq
    data["Sources"] = dict(data["Sources"])
    data["ExtraItems"] = {i: extra[i] for i in sorted(extra) if data["Sources"].get(i)}
    for i in [i for i in data["Sources"] if i in extra and i not in data["ExtraItems"]]:
        del data["Sources"][i]
    wanted = known
    covered = sum(1 for i in wanted if i in data["Sources"])
    data["info"]["items"] = covered
    if recipe_data:
        for k, v in recipe_data["names"].items():
            data["SourceItemNames"].setdefault(k, v)
        recipe_data["info"] = {"api": data["info"]["api"], "classicdb": data["info"]["classicdb"],
                               "count": len(recipe_data["recipes"])}
        Path(a.recipes_out).write_text(build_recipes_lua(recipe_data), encoding="utf-8")
        print(f"Wrote {a.recipes_out}", file=sys.stderr)
    Path(a.out).write_text(build_lua(data), encoding="utf-8")
    kinds = Counter(s[0] for v in data["Sources"].values() for s in v)
    print(f"Wrote {a.out}: sources for {covered} of {len(wanted)} items "
          f"(+{len(data['ExtraItems'])} items to load in game); "
          f"{len(data['SourceNpcs'])} npcs, {len(data['SourceObjects'])} objects, "
          f"{len(data['SourceQuests'])} quests, {len(data['SourceCrafts'])} crafts; kinds {dict(kinds)}",
          file=sys.stderr)


if __name__ == "__main__":
    main()
