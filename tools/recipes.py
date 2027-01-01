"""Profession recipes for ForeverItemsFinder/Data/Recipes.lua.

The list of recipes comes from the Blizzard Game Data API in the Forever namespace
(``data/sources_api.json``): that is what exists on WoW: Forever, including the recipes
Forever added and the vanilla recipes it reworked.  CMaNGOS Classic-DB (GPL-3.0) adds
what the API does not tell: required skill, trainers and their price, recipe items
(sold, dropped, quest rewards), quests that teach a recipe, tools and crafting stations.
A recipe the API has but Classic-DB does not know is new on Forever; the addon learns
its trainer or recipe item in game.
"""
from __future__ import annotations

import re
from collections import Counter, defaultdict

from normalize import INTERNAL_NAME

# Crafting station (spell focus id) -> name shown in the addon.
FOCUS_NAMES = {1: "Anvil", 3: "Forge", 4: "Cooking fire"}
# Capitals (continent, x, y): a creature faction whose members stand in only one side's
# capitals belongs to that side.  Used to tell Alliance and Horde trainers apart.
CAPITALS = {
    "A": [(0, -8913, 554), (0, -4981, -881), (1, 9947, 2482)],
    "H": [(1, 1629, -4373), (0, 1586, 239), (1, -1277, 124)],
}
CAPITAL_RADIUS = 700
RECIPE_PREFIX = re.compile(r"^(Recipe|Pattern|Plans|Formula|Schematic|Manual|Design|Technique|Guide)\s*:\s*", re.I)


def norm(s: str) -> str:
    return re.sub(r"[^a-z0-9]", "", (s or "").lower())


def faction_sides(ctpl: dict, spawns: dict) -> dict[int, str]:
    """Creature faction template id -> "A" / "H" (from where its members stand)."""
    count = defaultdict(Counter)
    r2 = CAPITAL_RADIUS ** 2
    for npc, pts in spawns.items():
        t = ctpl.get(npc)
        if not t:
            continue
        for m, x, y in pts[:3]:
            for side, caps in CAPITALS.items():
                if any(m == cm and (x - cx) ** 2 + (y - cy) ** 2 < r2 for cm, cx, cy in caps):
                    count[t["Faction"]][side] += 1
    out = {}
    for fac, c in count.items():
        if c["A"] >= 2 and c["H"] == 0:
            out[fac] = "A"
        elif c["H"] >= 2 and c["A"] == 0:
            out[fac] = "H"
    return out


def classic_info(tables: dict, spells: dict, item_tpl: dict, ctpl: dict, spawns: dict,
                 learn_to_craft: dict) -> dict:
    """What Classic-DB knows about each craft spell (keyed by the craft spell id)."""
    info: dict[int, dict] = {}

    def rec(sid):
        r = info.get(sid)
        if r is None:
            r = info[sid] = {"trainers": {}, "items": [], "quests": []}
        return r

    # trainers: direct rows per creature, and shared templates referenced by creatures
    by_tpl = defaultdict(list)
    for r in tables["npc_trainer_template"]:
        by_tpl[r["entry"]].append(r)
    rows = [(r["entry"], r) for r in tables["npc_trainer"]]
    for npc, t in ctpl.items():
        for r in by_tpl.get(t.get("TrainerTemplateId") or 0, []):
            rows.append((npc, r))
    for npc, r in rows:
        if not r["reqskill"] or npc not in spawns:
            continue
        sid = learn_to_craft.get(r["spell"], r["spell"])
        x = rec(sid)
        x["skill"] = r["reqskill"]
        x["rank"] = min(x.get("rank", 999), r["reqskillvalue"] or 0)
        x["cost"] = min(x.get("cost", 1 << 40), r["spellcost"] or 0)
        x["trainers"][npc] = True
    # recipe items
    for it in item_tpl.values():
        if it["class"] != 9 or INTERNAL_NAME.search(it["name"]) or "DEPRECATED" in it["name"].upper():
            continue
        for k in (1, 2):
            sid = learn_to_craft.get(it[f"spellid_{k}"], it[f"spellid_{k}"])
            if sid and sid in spells:
                x = rec(sid)
                x["items"].append(it["entry"])
                if it["RequiredSkill"]:
                    x.setdefault("skill", it["RequiredSkill"])
                if it["RequiredSkillRank"]:
                    x["rank"] = min(x.get("rank", 999), it["RequiredSkillRank"])
    # quests that teach a recipe
    for q in tables["quest_template"]:
        for k in ("RewSpell", "RewSpellCast"):
            if q[k]:
                sid = learn_to_craft.get(q[k], q[k])
                if sid in spells:
                    rec(sid)["quests"].append(q["entry"])
    # the craft itself
    for sid, s in spells.items():
        effects = [s[f"Effect{e}"] for e in (1, 2, 3)]
        if 24 not in effects and 53 not in effects:
            continue
        x = info.get(sid)
        if x is None:  # a starter recipe (known with the profession) or not a profession craft
            x = {"trainers": {}, "items": [], "quests": [], "starter": True}
        for e in (1, 2, 3):
            if s[f"Effect{e}"] == 24 and s[f"EffectItemType{e}"]:
                x["item"] = s[f"EffectItemType{e}"]
                base, dice = s[f"EffectBasePoints{e}"] or 0, s[f"EffectDieSides{e}"] or 0
                x["count"] = (base + 1, base + dice) if dice > 1 else (base + 1, base + 1)
                break
        x["name"] = s["SpellName"]
        x["reagents"] = [(s[f"Reagent{k}"], s[f"ReagentCount{k}"]) for k in range(1, 9) if (s[f"Reagent{k}"] or 0) > 0]
        x["tools"] = [s[k] for k in ("Totem1", "Totem2") if s[k]]
        if s["RequiresSpellFocus"]:
            x["focus"] = s["RequiresSpellFocus"]
        info[sid] = x
    return {sid: x for sid, x in info.items() if "name" in x}


def focus_names(gtpl: dict) -> dict[int, str]:
    names = defaultdict(Counter)
    for g in gtpl.values():
        if g["type"] == 8 and g["data0"] and g["name"]:
            names[g["data0"]][g["name"]] += 1
    out = {k: c.most_common(1)[0][0] for k, c in names.items()}
    out.update(FOCUS_NAMES)
    return out


def build(api_recipes: list[dict], classic: dict, item_tpl: dict, items_json: dict[int, dict],
          ctpl: dict, sides: dict, focus: dict) -> dict:
    """Merge the API recipe list with Classic-DB.  Returns the tables for Recipes.lua."""
    by_item = defaultdict(list)
    by_name = defaultdict(list)
    for sid, x in classic.items():
        if x.get("item"):
            by_item[x["item"]].append(sid)
        by_name[norm(x["name"])].append(sid)

    def pick(cands, prof):
        good = [s for s in cands if classic[s].get("skill") == prof]
        if not good:  # starter recipes and quest rewards carry no skill line
            good = [s for s in cands if not classic[s].get("skill")]
        if not good:
            return None
        # prefer the one you can actually learn, then the lowest spell id
        return sorted(good, key=lambda s: (not (classic[s]["trainers"] or classic[s]["items"]), s))[0]

    recipes, groups, group_ids = {}, [], {}
    materials: dict[int, str | None] = {}  # reagents, tools and crafted items -> API name if known
    used_npcs, used_quests, recipe_items, names = set(), set(), set(), {}
    stats = Counter()
    seen_spell = set()
    for r in api_recipes:
        if "[DNT]" in (r.get("profession") or "") or "[DNT]" in (r.get("name") or ""):
            continue
        prof = r.get("skill") or 0
        made = r.get("item")
        sid = None
        if made and by_item.get(made):
            sid = pick(by_item[made], prof)
        if sid is None:
            sid = pick(by_name.get(norm(r["name"]), []), prof)
        if sid in seen_spell:
            sid = None
        x = classic.get(sid) if sid else None
        key = sid if sid else -r["id"]
        out = {"n": r["name"], "p": prof}
        if made:
            out["c"] = made
        if r.get("description"):
            out["d"] = " ".join(r["description"].split())
        reagents = []
        for rg in r.get("reagents", []):
            reagents += [rg["id"], rg["count"]]
            if rg.get("name"):
                names[rg["id"]] = rg["name"]
            materials[rg["id"]] = rg.get("name")
        out["r"] = reagents
        if x:
            seen_spell.add(sid)
            stats["matched"] += 1
            if x.get("rank"):
                out["s"] = x["rank"]
            elif x.get("starter"):
                out["s"] = 1
            if x.get("count") and x["count"] != (1, 1) and x.get("item") == made:
                out["cc"] = list(x["count"]) if x["count"][0] != x["count"][1] else x["count"][0]
            if made and x.get("item") == made:
                materials.setdefault(made, None)
            if x.get("tools"):
                out["tl"] = x["tools"]
                for t in x["tools"]:
                    materials.setdefault(t, None)
                for t in x["tools"]:
                    if t in item_tpl:
                        names[t] = item_tpl[t]["name"]
            if x.get("focus") and focus.get(x["focus"]):
                out["fo"] = focus[x["focus"]]
            if x["trainers"]:
                tr = tuple(sorted(x["trainers"]))
                if tr not in group_ids:
                    group_ids[tr] = len(groups) + 1
                    groups.append(list(tr))
                out["t"] = group_ids[tr]
                out["tc"] = x.get("cost", 0)
                used_npcs.update(tr)
                stats["trainer"] += 1
            if x["items"]:
                out["ri"] = sorted(set(x["items"]))
                recipe_items.update(out["ri"])
                stats["recipe item"] += 1
            if x["quests"]:
                out["q"] = sorted(set(x["quests"]))[:4]
                used_quests.update(out["q"])
                stats["quest"] += 1
            if x.get("starter") and not (x["trainers"] or x["items"] or x["quests"]):
                out["st"] = 1
                stats["starter"] += 1
        else:
            out["new"] = 1
            stats["new on Forever"] += 1
        # category hint for items the game client may not have cached yet
        if made:
            it = item_tpl.get(made)
            j = items_json.get(made)
            if j and "cls" in j:
                out["ic"] = [j["cls"], j.get("sub", 0)]
            elif it:
                out["ic"] = [it["class"], it["subclass"]]
        recipes[key] = out
    trainers = {}
    for npc in used_npcs:
        t = ctpl.get(npc)
        side = t and sides.get(t["Faction"])
        if side:
            trainers[npc] = side
    print(f"  recipes: {len(recipes)} ({dict(stats)}), {len(groups)} trainer groups, "
          f"{len(used_npcs)} trainers, {len(recipe_items)} recipe items", flush=True)
    return {"recipes": recipes, "groups": groups, "npcs": used_npcs, "quests": used_quests,
            "recipe_items": recipe_items, "names": names, "sides": trainers, "materials": materials}


def vendor_prices(item_tpl: dict, materials: set, vendors: dict) -> dict:
    """Copper per piece of each reagent that some vendor sells without a stock limit."""
    out = {}
    for i in sorted(materials):
        t = item_tpl.get(i)
        if t and t["BuyPrice"] and any(not limited for _, limited in vendors.get(i, ())):
            each = t["BuyPrice"] / (t.get("BuyCount") or 1)
            out[i] = int(each) if each == int(each) else round(each, 2)
    return out


def recipe_item_prices(item_tpl: dict, recipe_items: set) -> dict[int, int]:
    return {i: item_tpl[i]["BuyPrice"] for i in recipe_items if i in item_tpl and item_tpl[i]["BuyPrice"]}
