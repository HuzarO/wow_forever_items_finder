#!/usr/bin/env python3
"""Fetch item sources that the Blizzard Game Data API knows for WoW: Forever.

* Encounter Journal: dungeon and raid bosses and the items they drop (no drop chances).
* Professions: recipes, the item they craft and their reagents.

Blizzard does not document which of these endpoints the Forever namespace serves, so
``--probe`` first prints what answers.  Missing endpoints are skipped, not fatal.

Usage:
    export BLIZZARD_CLIENT_ID=...   BLIZZARD_CLIENT_SECRET=...
    python3 tools/fetch_sources.py --probe
    python3 tools/fetch_sources.py --out data/sources_api.json
    python3 tools/build_sources.py --classicdb <ClassicDB.sql.gz> --api data/sources_api.json
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fetch_items import Api, resolve_namespace  # noqa: E402

PROBES = [
    ("journal-expansion index", "/data/wow/journal-expansion/index"),
    ("journal-instance index", "/data/wow/journal-instance/index"),
    ("journal-encounter index", "/data/wow/journal-encounter/index"),
    ("profession index", "/data/wow/profession/index"),
    ("item 19019", "/data/wow/item/19019"),
    ("creature 11502", "/data/wow/creature/11502"),
    ("quest 783", "/data/wow/quest/783"),
]


def _name(v, locale="en_US"):
    if isinstance(v, dict):
        return v.get(locale) or v.get("en_US") or next(iter(v.values()), "")
    return v or ""


class Cached:
    def __init__(self, api: Api, ns: str, cache: Path, locale: str):
        self.api, self.ns, self.cache, self.locale = api, ns, cache, locale
        cache.mkdir(parents=True, exist_ok=True)

    def get(self, path: str):
        f = self.cache / (path.strip("/").replace("/", "_") + ".json")
        if f.exists():
            return json.loads(f.read_text())
        data = self.api.get(path, {"namespace": self.ns, "locale": self.locale})
        f.write_text(json.dumps(data))
        return data


def probe(c: Cached):
    for label, path in PROBES:
        data = c.get(path)
        if data is None:
            print(f"  {label:26s} -> not served (404/403)")
            continue
        keys = ", ".join(k for k in data.keys() if k != "_links")
        sizes = {k: len(v) for k, v in data.items() if isinstance(v, list)}
        print(f"  {label:26s} -> OK  keys: {keys}  lists: {sizes}")


def fetch_journal(c: Cached, workers: int):
    idx = c.get("/data/wow/journal-instance/index") or {}
    refs = idx.get("instances") or []
    print(f"journal: {len(refs)} instances", file=sys.stderr)
    with ThreadPoolExecutor(workers) as pool:
        raw = list(pool.map(lambda r: c.get(f"/data/wow/journal-instance/{r['id']}"), refs))
    instances, enc_ids = [], []
    for inst in raw:
        if not inst:
            continue
        instances.append({
            "id": inst["id"], "name": _name(inst.get("name"), c.locale),
            "map": (inst.get("map") or {}).get("id"),
            "zone": _name((inst.get("location") or {}).get("name"), c.locale),
            "type": (inst.get("category") or {}).get("type"),
            "min_level": inst.get("minimum_level"),
        })
        enc_ids += [(e["id"], inst["id"]) for e in inst.get("encounters") or []]
    print(f"journal: {len(enc_ids)} encounters", file=sys.stderr)
    with ThreadPoolExecutor(workers) as pool:
        raw = list(pool.map(lambda e: c.get(f"/data/wow/journal-encounter/{e[0]}"), enc_ids))
    encounters = []
    for (eid, iid), enc in zip(enc_ids, raw):
        if not enc:
            continue
        encounters.append({
            "id": eid, "instance": iid, "name": _name(enc.get("name"), c.locale),
            "items": [i["item"]["id"] for i in enc.get("items") or [] if i.get("item")],
            "creatures": [cr["id"] for cr in enc.get("creatures") or []],
        })
    return instances, encounters


def fetch_professions(c: Cached, workers: int):
    idx = c.get("/data/wow/profession/index") or {}
    recipes_refs = []
    for pref in idx.get("professions") or []:
        prof = c.get(f"/data/wow/profession/{pref['id']}") or {}
        pname = _name(prof.get("name"), c.locale)
        for tier in prof.get("skill_tiers") or []:
            t = c.get(f"/data/wow/profession/{pref['id']}/skill-tier/{tier['id']}") or {}
            for cat in t.get("categories") or []:
                for r in cat.get("recipes") or []:
                    recipes_refs.append((r["id"], pref["id"], pname, _name(tier.get("name"), c.locale)))
    print(f"professions: {len(recipes_refs)} recipes", file=sys.stderr)
    with ThreadPoolExecutor(workers) as pool:
        raw = list(pool.map(lambda r: c.get(f"/data/wow/recipe/{r[0]}"), recipes_refs))
    recipes = []
    for (rid, pid, pname, tier), r in zip(recipes_refs, raw):
        if not r:
            continue
        rec = {"id": rid, "name": _name(r.get("name"), c.locale), "skill": pid, "profession": pname, "tier": tier}
        desc = _name(r.get("description"), c.locale)
        if desc:  # enchants and other recipes that make no item say here what they do
            rec["description"] = desc
        for key, out in (("crafted_item", "item"), ("alliance_crafted_item", "item_a"), ("horde_crafted_item", "item_h")):
            if r.get(key):
                rec[out] = r[key]["id"]
        rec["reagents"] = [{"id": g["reagent"]["id"], "name": _name(g["reagent"].get("name"), c.locale),
                            "count": g.get("quantity", 1)} for g in r.get("reagents") or []]
        recipes.append(rec)
    return recipes


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--region", default="eu", choices=["eu", "us", "tw"])
    p.add_argument("--namespace", default=os.environ.get("BLIZZARD_NAMESPACE"))
    p.add_argument("--locale", default="en_US")
    p.add_argument("--out", default="data/sources_api.json")
    p.add_argument("--cache", default=".cache/sources")
    p.add_argument("--rate", type=float, default=50.0)
    p.add_argument("--workers", type=int, default=8)
    p.add_argument("--probe", action="store_true", help="only report which endpoints the namespace serves")
    a = p.parse_args(argv)

    cid, secret = os.environ.get("BLIZZARD_CLIENT_ID"), os.environ.get("BLIZZARD_CLIENT_SECRET")
    if not cid or not secret:
        sys.exit("Set BLIZZARD_CLIENT_ID and BLIZZARD_CLIENT_SECRET.")
    api = Api(a.region, cid, secret, a.rate)
    ns = resolve_namespace(api, a.namespace, None)
    c = Cached(api, ns, Path(a.cache) / ns, a.locale)
    if a.probe:
        print(f"Namespace {ns}:")
        probe(c)
        return
    instances, encounters = fetch_journal(c, a.workers)
    recipes = fetch_professions(c, a.workers)
    out = Path(a.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps({"namespace": ns, "generated": time.strftime("%Y-%m-%d"),
                               "instances": instances, "encounters": encounters, "recipes": recipes},
                              ensure_ascii=False, indent=0))
    n_items = len({i for e in encounters for i in e["items"]})
    print(f"Wrote {out}: {len(instances)} instances, {len(encounters)} encounters "
          f"({n_items} items), {len(recipes)} recipes", file=sys.stderr)


if __name__ == "__main__":
    main()
