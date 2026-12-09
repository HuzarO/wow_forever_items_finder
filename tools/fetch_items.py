#!/usr/bin/env python3
"""Download every armor and weapon of WoW: Forever from the Blizzard Game Data API.

Usage:
    export BLIZZARD_CLIENT_ID=...   BLIZZARD_CLIENT_SECRET=...
    python3 tools/fetch_items.py --region eu --out data/items.json

Only the Python standard library is needed.  Responses are cached in
``--cache`` (default ``.cache/items``) so an interrupted run resumes cheaply.

The Forever namespaces are not documented by Blizzard.  This script tries, in
order: ``--namespace`` / ``BLIZZARD_NAMESPACE`` if given, ``static-forever-<region>``,
then a versioned ``static-<build>-forever-<region>`` discovered from links in
the API's own responses (or ``--probe-character realm/name``).
"""
from __future__ import annotations

import argparse
import base64
import json
import os
import re
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from normalize import normalize_item  # noqa: E402

USER_AGENT = "ForeverItemsFinder-fetcher/0.1"
ITEM_CLASSES = {2: "Weapon", 4: "Armor"}
VERSIONED_NS = re.compile(r"static-[0-9][0-9._]*-forever-[a-z]{2}")


class Api:
    def __init__(self, region: str, client_id: str, secret: str, rate: float):
        self.region = region
        self.host = f"https://{region}.api.blizzard.com"
        self._cid, self._secret = client_id, secret
        self._token = None
        self._lock = threading.Lock()
        self._min_interval = 1.0 / rate
        self._last = 0.0

    def token(self) -> str:
        if self._token is None:
            auth = base64.b64encode(f"{self._cid}:{self._secret}".encode()).decode()
            req = urllib.request.Request(
                "https://oauth.battle.net/token",
                data=b"grant_type=client_credentials",
                headers={"Authorization": f"Basic {auth}", "User-Agent": USER_AGENT},
            )
            with urllib.request.urlopen(req, timeout=30) as r:
                self._token = json.load(r)["access_token"]
        return self._token

    def _throttle(self):
        with self._lock:
            wait = self._last + self._min_interval - time.monotonic()
            if wait > 0:
                time.sleep(wait)
            self._last = time.monotonic()

    def get(self, path: str, params: dict | None = None):
        """GET a path; returns parsed JSON or None on 404/403."""
        url = self.host + path
        if params:
            url += "?" + urllib.parse.urlencode(params, safe="[],|")
        for attempt in range(6):
            self._throttle()
            req = urllib.request.Request(
                url, headers={"Authorization": f"Bearer {self.token()}", "User-Agent": USER_AGENT}
            )
            try:
                with urllib.request.urlopen(req, timeout=30) as r:
                    return json.load(r)
            except urllib.error.HTTPError as e:
                if e.code in (403, 404):
                    return None
                if e.code == 401:
                    self._token = None
                elif e.code not in (429, 500, 502, 503, 504):
                    raise
            except (urllib.error.URLError, TimeoutError):
                pass
            time.sleep(min(30, 2 ** attempt))
        raise RuntimeError(f"giving up on {url}")


def resolve_namespace(api: Api, explicit: str | None, probe_character: str | None) -> str:
    region = api.region
    if explicit:
        return explicit
    candidates = [f"static-forever-{region}"]

    # Look for a versioned static namespace inside links the API hands out.
    def scan(obj):
        found = VERSIONED_NS.findall(json.dumps(obj)) if obj else []
        return [f for f in found if f.endswith("-" + region)]

    probes = [
        ("/data/wow/realm/index", f"dynamic-forever-{region}"),
        ("/data/wow/connected-realm/index", f"dynamic-forever-{region}"),
    ]
    if probe_character:
        realm, name = probe_character.lower().split("/", 1)
        probes.insert(0, (f"/profile/wow/character/{realm}/{name}/equipment", f"profile-forever-{region}"))
        probes.insert(1, (f"/profile/wow/character/{realm}/{name}", f"profile-forever-{region}"))
    for path, ns in probes:
        for f in scan(api.get(path, {"namespace": ns, "locale": "en_US"})):
            if f not in candidates:
                candidates.append(f)

    for ns in candidates:
        # Thunderfury exists in every era; a cheap probe that the namespace serves items.
        if api.get("/data/wow/item/19019", {"namespace": ns, "locale": "en_US"}):
            print(f"Using namespace {ns}", file=sys.stderr)
            return ns
        print(f"Namespace {ns} does not serve items", file=sys.stderr)
    sys.exit(
        "Could not find a working Forever static namespace. Pass one with --namespace "
        "(e.g. static-1.60.1_70399-forever-eu) or --probe-character realm/name."
    )


def list_item_ids(api: Api, ns: str, class_id: int) -> list[int]:
    """Walk item search ordered by id, 1000 per page, using an id range cursor."""
    ids: list[int] = []
    last = 0
    while True:
        res = api.get(
            "/data/wow/search/item",
            {
                "namespace": ns,
                "item_class.id": class_id,
                "id": f"[{last + 1},]",
                "orderby": "id",
                "_pageSize": 1000,
                "_page": 1,
            },
        )
        results = (res or {}).get("results") or []
        if not results:
            break
        page_ids = [r["data"]["id"] for r in results]
        ids.extend(page_ids)
        last = max(page_ids)
        print(f"  class {class_id}: {len(ids)} ids (up to {last})", file=sys.stderr)
        if len(results) < 1000:
            break
    return ids


def fetch_item(api: Api, ns: str, item_id: int, cache: Path):
    f = cache / f"{item_id}.json"
    if f.exists():
        return json.loads(f.read_text())
    data = api.get(f"/data/wow/item/{item_id}", {"namespace": ns})  # all locales
    if data is not None:
        f.write_text(json.dumps(data))
    return data


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--region", default="eu", choices=["eu", "us", "tw"])
    p.add_argument("--namespace", default=os.environ.get("BLIZZARD_NAMESPACE"))
    p.add_argument("--probe-character", help="realm-slug/name of any Forever character, to discover the namespace")
    p.add_argument("--locale", default="en_US", help="locale for item names in the addon")
    p.add_argument("--out", default="data/items.json")
    p.add_argument("--cache", default=".cache/items")
    p.add_argument("--rate", type=float, default=50.0, help="max requests per second (Blizzard limit is 100)")
    p.add_argument("--workers", type=int, default=8)
    p.add_argument("--limit", type=int, default=0, help="only fetch the first N items (for testing)")
    p.add_argument("--extra-ids", action="append", default=[],
                   help="file with more item ids to fetch (one per line, # comments). The API's item "
                        "search misses many Forever items that /item/{id} still serves.")
    a = p.parse_args(argv)

    cid, secret = os.environ.get("BLIZZARD_CLIENT_ID"), os.environ.get("BLIZZARD_CLIENT_SECRET")
    if not cid or not secret:
        sys.exit("Set BLIZZARD_CLIENT_ID and BLIZZARD_CLIENT_SECRET (create a client at https://develop.battle.net/access/clients).")

    api = Api(a.region, cid, secret, a.rate)
    ns = resolve_namespace(api, a.namespace, a.probe_character)

    ids: list[int] = []
    for class_id, label in ITEM_CLASSES.items():
        print(f"Listing {label} items...", file=sys.stderr)
        ids += list_item_ids(api, ns, class_id)
    found = len(set(ids))
    for path in a.extra_ids:
        for line in Path(path).read_text().splitlines():
            line = line.split("#", 1)[0].strip()
            if line.isdigit():
                ids.append(int(line))
    ids = sorted(set(ids))
    print(f"{found} ids from search, {len(ids)} with --extra-ids", file=sys.stderr)
    if a.limit:
        ids = ids[: a.limit]

    cache = Path(a.cache) / ns
    cache.mkdir(parents=True, exist_ok=True)
    items, missing = [], 0
    with ThreadPoolExecutor(a.workers) as pool:
        futs = {pool.submit(fetch_item, api, ns, i, cache): i for i in ids}
        for n, fut in enumerate(as_completed(futs), 1):
            raw = fut.result()
            if raw is None:
                missing += 1
            else:
                item = normalize_item(raw, a.locale)
                if item:
                    items.append(item)
            if n % 500 == 0:
                print(f"  {n}/{len(ids)} fetched", file=sys.stderr)

    items.sort(key=lambda it: it["id"])
    out = Path(a.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps({"namespace": ns, "region": a.region, "locale": a.locale,
                               "generated": time.strftime("%Y-%m-%d"), "items": items},
                              ensure_ascii=False, indent=0))
    print(f"Wrote {len(items)} items to {out} ({missing} ids returned 404)", file=sys.stderr)


if __name__ == "__main__":
    main()
