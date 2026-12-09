#!/usr/bin/env python3
"""Import open boss-loot and measured drop data made for WoW: Forever.

* ``--dcf PATH``  a clone of https://github.com/perweum/dungeon-crawler-forever (GPL-3.0).
  Reads addon/DungeonCrawlerForever/Data/Loot.lua (boss loot of every dungeon and raid,
  Forever's new dungeons and Forever additions included; its facts come from AtlasLoot
  Forever), Dungeons.lua (names, raid flag, DungeonEncounterIDs) and Entrances.lua
  (entrance positions on the world map).  Writes data/loot_dcf.json.
* ``--droptables PATH``  a clone of https://github.com/valcheffnet/DropTables.  Reads
  data/shared.json: drop counts measured on WoW: Forever by its players, under
  CC BY-SA 4.0 ("Forever Drop Tables contributors").  Writes data/droptables.json.

Only facts (ids, names, numbers, positions) are taken; no code.  build_sources.py
reads the two JSON files with --loot-dcf / --droptables.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import time
from pathlib import Path

CONTINENTS = {947, 1414, 1415, 1945, 113}
MIN_CORPSES = 5      # opened corpses needed before a measured chance is kept
MAX_POINTS = 5


def _lua_tables(text: str, start: str):
    """Yield (key, body) for each top level ``[key] = { ... }`` entry after ``start``."""
    i = text.index(start) + len(start)
    depth, key, buf = 0, None, []
    for m in re.finditer(r"\[(\d+)\]\s*=\s*\{|\{|\}", text[i:]):
        tok = m.group(0)
        if depth == 0 and m.group(1):
            key, s0 = int(m.group(1)), i + m.end()
            depth = 1
        elif tok == "{" and depth:
            depth += 1
        elif tok == "}":
            if depth == 0:
                return
            depth -= 1
            if depth == 0:
                yield key, text[s0:i + m.start()]


def import_dcf(root: Path) -> dict:
    data = root / "addon/DungeonCrawlerForever/Data"
    dungeons, bosses = {}, {}
    text = (data / "Dungeons.lua").read_text(encoding="utf-8")
    for inst, body in _lua_tables(text, "ns.Dungeons = {"):
        name = re.search(r'name = "((?:[^"\\]|\\.)*)"', body).group(1)
        raid = re.search(r"raid = (true|false)", body).group(1) == "true"
        dungeons[inst] = {"n": name, "raid": raid}
        for bid, bname in re.findall(r'\{ id = (\d+), name = "((?:[^"\\]|\\.)*)"', body):
            bosses.setdefault((inst, bname.lower()), int(bid))
    text = (data / "Entrances.lua").read_text(encoding="utf-8")
    for ui, body in _lua_tables(text, "ns.Entrances = {"):
        for inst, x, y in re.findall(r"instance = (\d+),(?: wing = \d+,)? x = ([\d.]+), y = ([\d.]+)", body):
            d = dungeons.get(int(inst))
            if not d:
                continue
            # prefer a zone map over a continent map, and the zone where it sits most centrally
            cand = [ui, float(x), float(y)]
            rank = (ui in CONTINENTS, (cand[1] - 0.5) ** 2 + (cand[2] - 0.5) ** 2)
            if "e" not in d or rank < d["_rank"]:
                d["e"], d["_rank"] = cand, rank
    text = (data / "Loot.lua").read_text(encoding="utf-8")
    items: dict[str, list] = {}
    encounters = {}
    inst = None
    for line in text.splitlines():
        m = re.match(r"\s*\[(\d+)\] = \{", line)
        if m:
            inst = int(m.group(1))
            continue
        m = re.match(r'\s*\["((?:[^"\\]|\\.)*)"\] = \{(.*)\},?\s*$', line)
        if not m or inst is None:
            continue
        boss = m.group(1)
        if boss.lower() == "trash":
            enc = f"{inst}:trash"
        else:
            enc = str(bosses.get((inst, boss.lower()), f"{inst}:{boss}"))
        encounters[enc] = {"n": boss, "m": inst}
        for iid, forever, pct in re.findall(r"\{(\d+),([01])(?:,([\d.]+))?\}", m.group(2)):
            rec = [enc, float(pct) if pct else None]
            if forever == "1":
                rec.append(1)
            items.setdefault(iid, []).append(rec)
    head = subprocess_head(root)
    return {"source": "Dungeon Crawler Forever (https://github.com/perweum/dungeon-crawler-forever), "
                      "GPL-3.0; loot facts from AtlasLoot Forever",
            "commit": head, "imported": time.strftime("%Y-%m-%d"),
            "instances": {str(k): {kk: vv for kk, vv in v.items() if kk != "_rank"}
                          for k, v in sorted(dungeons.items())},
            "encounters": encounters, "items": items}


def subprocess_head(root: Path) -> str:
    try:
        import subprocess
        return subprocess.run(["git", "-C", str(root), "rev-parse", "HEAD"], capture_output=True,
                              text=True, check=True).stdout.strip()
    except Exception:
        return ""


def import_droptables(root: Path) -> dict:
    shared = json.loads((root / "data/shared.json").read_text(encoding="utf-8"))
    items: dict[str, list] = {}
    npcs = {}
    for nid, mob in shared["mobs"].items():
        kills = lootable = opened = 0
        drops: dict[str, int] = {}
        for b in (mob.get("buckets") or {}).values():
            kills += b.get("kills", 0)
            lootable += b.get("lootable", 0)
            opened += b.get("opened", 0)
            for iid, v in (b.get("items") or {}).items():
                drops[iid] = drops.get(iid, 0) + v.get("drops", 0)
        if opened < MIN_CORPSES or kills <= 0:
            continue
        hit = False
        for iid, n in drops.items():
            if n <= 0:
                continue
            chance = min(1.0, lootable / kills) * n / opened * 100
            items.setdefault(iid, []).append([int(nid), round(chance, 2 if chance >= 1 else 3), opened])
            hit = True
        if not hit:
            continue
        rec = {"n": mob.get("name") or f"NPC {nid}"}
        if mob.get("minLevel"):
            rec["l"] = [mob["minLevel"], mob.get("maxLevel", mob["minLevel"])]
        spots = mob.get("spots") or {}
        if spots:
            ui, cells = max(spots.items(), key=lambda kv: sum(kv[1].values()))
            best = sorted(cells.items(), key=lambda kv: -kv[1])[:MAX_POINTS]
            rec["u"] = [[int(ui), round((int(c) // 50 + 0.5) / 50, 3), round((int(c) % 50 + 0.5) / 50, 3)]
                        for c, _ in best]
        elif mob.get("maps"):
            rec["ui"] = int(max(mob["maps"].items(), key=lambda kv: kv[1])[0])
        npcs[nid] = rec
    return {"source": "Forever Drop Tables contributors, https://github.com/valcheffnet/DropTables",
            "license": "CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/)",
            "imports": [{k: i.get(k) for k in ("name", "url", "license", "copyright")}
                        for i in shared.get("imports", [])],
            "built": shared.get("built"), "submissions": shared.get("submissions"),
            "imported": time.strftime("%Y-%m-%d"), "npcs": npcs, "items": items}


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--dcf")
    p.add_argument("--droptables")
    p.add_argument("--out-dir", default="data")
    a = p.parse_args(argv)
    if a.dcf:
        d = import_dcf(Path(a.dcf))
        Path(a.out_dir, "loot_dcf.json").write_text(json.dumps(d, ensure_ascii=False, separators=(",", ":")))
        print(f"loot_dcf.json: {len(d['instances'])} instances, {len(d['encounters'])} bosses, "
              f"{len(d['items'])} items", file=sys.stderr)
    if a.droptables:
        d = import_droptables(Path(a.droptables))
        Path(a.out_dir, "droptables.json").write_text(json.dumps(d, ensure_ascii=False, separators=(",", ":")))
        print(f"droptables.json: {len(d['npcs'])} mobs, {len(d['items'])} items", file=sys.stderr)


if __name__ == "__main__":
    main()
