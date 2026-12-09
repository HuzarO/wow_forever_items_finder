import json
import sys
import threading
import unittest
import urllib.parse
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import build_lua  # noqa: E402
import fetch_items  # noqa: E402
from normalize import normalize_item  # noqa: E402
from stats import parse_effect  # noqa: E402

RAW = json.loads((ROOT / "tests/fixtures/raw_items.json").read_text())


class StatsTest(unittest.TestCase):
    def test_effects(self):
        cases = {
            "Equip: Increases damage done by Shadow spells and effects by up to 25.": {"spell_damage_shadow": 25},
            "Equip: Increases damage and healing done by magical spells and effects by up to 35.":
                {"spell_damage": 35, "healing": 35},
            "Equip: Increases healing done by spells and effects by up to 44.": {"healing": 44},
            "Equip: Improves your chance to hit by 1%.": {"hit": 1},
            "Equip: Improves your chance to hit with spells by 1%.": {"spell_hit": 1},
            "Equip: Improves your chance to get a critical strike with spells by 2%.": {"spell_crit": 2},
            "Equip: Improves your chance to get a critical strike by 1%.": {"crit": 1},
            "Equip: +30 Attack Power.": {"attack_power": 30},
            "Equip: +24 ranged Attack Power.": {"ranged_attack_power": 24},
            "Equip: Restores 4 mana per 5 sec.": {"mp5": 4},
            "Equip: Increased Defense +11.": {"defense": 11},
            "Chance on hit: Blasts your enemy with lightning.": {},
        }
        for text, want in cases.items():
            self.assertEqual(parse_effect(text), want, text)


class NormalizeTest(unittest.TestCase):
    def setUp(self):
        self.items = {r["id"]: normalize_item(r) for r in RAW}

    def test_skips_non_equipment(self):
        self.assertIsNone(self.items[90014])

    def test_merges_stats_and_effects(self):
        it = self.items[90003]
        self.assertEqual(it["stats"]["intellect"], 24)
        self.assertEqual(it["stats"]["spell_crit"], 2)
        self.assertEqual(it["stats"]["spell_damage"], 35)
        self.assertEqual(it["q"], 4)
        self.assertEqual(it["slot"], "HEAD")

    def test_weapon_and_classes(self):
        self.assertAlmostEqual(self.items[90006]["stats"]["dps"], 41.8, places=1)
        self.assertEqual(self.items[90006]["wpn"]["speed"], 1.9)
        self.assertEqual(self.items[90008]["classes"], [9])
        self.assertEqual(self.items[90010]["stats"]["spell_power"], 22)

    def test_untyped_all_resistance_stat(self):
        raw = {
            "id": 12414, "item_class": {"id": 4}, "inventory_type": {"type": "LEGS"},
            "preview_item": {"stats": [
                {"type": {"type": "STAMINA"}, "value": 5},
                {"display": {"display_string": {"en_US": "+10 to All Resistances"}}},
            ]},
        }
        stats = normalize_item(raw)["stats"]
        self.assertEqual(stats["all_resistance"], 10)
        self.assertEqual(stats["stamina"], 5)

    def test_skips_internal_items(self):
        def raw(name):
            return {"id": 1, "name": {"en_US": name}, "item_class": {"id": 4},
                    "inventory_type": {"type": "FINGER"}, "preview_item": {}}
        for name in ("Monster - Sword, Short Rusty", "QATest +1000 Spell Dmg Ring",
                     "Test Fire Sword", "Ring of Uber Resists (TEST)", "[PH] Robe of the Rising Dawn"):
            self.assertIsNone(normalize_item(raw(name)), name)
        for name in ("Old Greatsword", "Testament of Hope", "Monster Slayer's Kit"):
            self.assertIsNotNone(normalize_item(raw(name)), name)

    def test_forever_stat_type_names(self):
        from stats import stat_key
        self.assertEqual(stat_key("SPELL_DAMAGE_DONE"), "spell_damage")
        self.assertEqual(stat_key("SPELL_HEALING_DONE"), "healing")
        self.assertEqual(stat_key("EXTRA_ARMOR"), "bonus_armor")
        self.assertEqual(stat_key("HEALTH_REGEN"), "hp5")
        self.assertEqual(stat_key("BONUS_STAT_SHADOW_DAMAGE_DONE"), "spell_damage_shadow")
        self.assertEqual(stat_key("BONUS_STAT_FISHING_SKILL,"), "bonus_stat_fishing_skill")

    def test_locale(self):
        self.assertEqual(normalize_item(RAW[0], "de_DE")["name"], "Shadowweave Hood (de)")


class BuildLuaTest(unittest.TestCase):
    def test_escaping(self):
        self.assertEqual(build_lua.lua_str('a"b\\c\nd'), '"a\\"b\\\\c\\nd"')

    def test_non_identifier_keys_are_bracketed(self):
        self.assertEqual(build_lua.lua_val({"ok_key": 1, "bad,key": 2, "end": 3}),
                         '{ok_key=1,["bad,key"]=2,["end"]=3}')

    def test_build(self):
        items = [x for x in (normalize_item(r) for r in RAW) if x]
        lua = build_lua.build({"namespace": "ns", "items": items})
        self.assertIn("I[90001]=", lua)
        self.assertIn('spell_damage_shadow="Shadow Spell Damage"', lua)


class FakeBlizzard(BaseHTTPRequestHandler):
    good_ns = "static-1.60.1_70399-forever-eu"

    def log_message(self, *a):
        pass

    def _send(self, code, body=None):
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        if body is not None:
            self.wfile.write(json.dumps(body).encode())

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        q = dict(urllib.parse.parse_qsl(u.query))
        ns = q.get("namespace")
        if u.path == "/data/wow/realm/index":
            return self._send(200, {"realms": [{"key": {"href": f"https://eu.api.blizzard.com/x?namespace={self.good_ns}"}}]})
        if ns != self.good_ns:
            return self._send(403)
        if u.path == "/data/wow/search/item":
            lo = int(q["id"].strip("[]").split(",")[0])
            cls = int(q["item_class.id"])
            ids = sorted(r["id"] for r in RAW if r["item_class"]["id"] == cls and r["id"] >= lo)
            return self._send(200, {"results": [{"data": {"id": i}} for i in ids]})
        if u.path.startswith("/data/wow/item/"):
            iid = int(u.path.rsplit("/", 1)[1])
            if iid == 19019:
                return self._send(200, {"id": 19019})
            for r in RAW:
                if r["id"] == iid and iid != 90013:  # 90013 simulates a 404 gap
                    return self._send(200, r)
            return self._send(404)
        self._send(404)


class FetchTest(unittest.TestCase):
    def test_end_to_end_with_fake_api(self):
        srv = HTTPServer(("127.0.0.1", 0), FakeBlizzard)
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        orig = fetch_items.Api.__init__

        def patched(self, *a, **kw):
            orig(self, *a, **kw)
            self.host = f"http://127.0.0.1:{srv.server_port}"
            self._token = "fake"
        fetch_items.Api.__init__ = patched
        import os
        import tempfile
        os.environ.update(BLIZZARD_CLIENT_ID="x", BLIZZARD_CLIENT_SECRET="y")
        os.environ.pop("BLIZZARD_NAMESPACE", None)
        # urllib must not route 127.0.0.1 through the sandbox proxy
        os.environ["no_proxy"] = os.environ["NO_PROXY"] = "127.0.0.1,localhost"
        try:
            with tempfile.TemporaryDirectory() as d:
                out = Path(d) / "items.json"
                fetch_items.main(["--out", str(out), "--cache", d + "/c", "--rate", "1000"])
                data = json.loads(out.read_text())
        finally:
            fetch_items.Api.__init__ = orig
            srv.shutdown()
            srv.server_close()
        self.assertEqual(data["namespace"], FakeBlizzard.good_ns)
        ids = [i["id"] for i in data["items"]]
        self.assertEqual(len(ids), 12)  # 13 equippable minus the 404 gap
        self.assertNotIn(90013, ids)


if __name__ == "__main__":
    unittest.main()
