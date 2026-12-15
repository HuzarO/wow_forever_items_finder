import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import build_other_items as boi  # noqa: E402


def row(entry, cls, name, **kw):
    r = {"entry": entry, "class": cls, "subclass": 0, "name": name, "Quality": 1, "ItemLevel": 10,
         "RequiredLevel": 5, "AllowableClass": -1, "startquest": 0}
    r.update(kw)
    return r


class OtherItemsTest(unittest.TestCase):
    def test_collect(self):
        rows = [row(1, 0, "Minor Healing Potion"), row(2, 4, "Some Helm"), row(3, 12, "Gnoll Paw", startquest=7),
                row(4, 15, "Monster - Sword"), row(5, 9, "Tome of Fireball", AllowableClass=128),
                row(6, 7, "Linen Cloth"), row(7, 14, "Old Enchant"), row(8, 0, "Already Gear")]
        out = {r["id"]: r for r in boi.collect(rows, {8})}
        self.assertEqual(sorted(out), [1, 3, 5, 6])
        self.assertEqual(out[1], {"id": 1, "n": "Minor Healing Potion", "q": 1, "il": 10, "rl": 5, "c": 0, "sc": 0})
        self.assertEqual(out[3]["qs"], 1)
        self.assertEqual(out[5]["cl"], [8])

    def test_classes_of(self):
        self.assertIsNone(boi.classes_of(-1))
        self.assertIsNone(boi.classes_of(32767))
        self.assertEqual(boi.classes_of(1 | 2), [1, 2])

    def test_lua(self):
        lua = boi.build([{"id": 5, "n": 'A "b"', "q": 1, "il": 1, "rl": 0, "c": 0, "sc": 0}], "x")
        self.assertIn('I[5]={n="A \\"b\\"",q=1,il=1,rl=0,c=0,sc=0}', lua)
        self.assertIn("ns.OtherItems = ns.OtherItems or {}", lua)


if __name__ == "__main__":
    unittest.main()
