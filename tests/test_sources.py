import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import build_sources  # noqa: E402
from classicdb import parse_values, read_tables  # noqa: E402

LOOT_COLS = ["entry", "item", "ChanceOrQuestChance", "groupid", "mincountOrRef", "maxcount", "condition_id", "comments"]
SPELL_COLS = (["Id", "SpellName"] + [f"Effect{i}" for i in (1, 2, 3)] + [f"EffectTriggerSpell{i}" for i in (1, 2, 3)]
              + [f"EffectItemType{i}" for i in (1, 2, 3)] + [f"Reagent{i}" for i in range(1, 9)]
              + [f"ReagentCount{i}" for i in range(1, 9)])
QUEST_COLS = (["entry", "Title", "QuestLevel", "MinLevel", "RequiredRaces"] + [f"RewItemId{i}" for i in range(1, 5)]
              + [f"RewChoiceItemId{i}" for i in range(1, 7)])
TABLES = {
    "creature_template": ["Entry", "Name", "SubName", "MinLevel", "MaxLevel", "Rank", "LootId", "VendorTemplateId"],
    "creature": ["guid", "id", "map", "position_x", "position_y"],
    "creature_loot_template": LOOT_COLS, "reference_loot_template": LOOT_COLS,
    "gameobject_loot_template": LOOT_COLS, "item_loot_template": LOOT_COLS,
    "gameobject_template": ["entry", "type", "name", "data1"],
    "gameobject": ["guid", "id", "map", "position_x", "position_y"],
    "npc_vendor": ["entry", "item", "maxcount"], "npc_vendor_template": ["entry", "item", "maxcount"],
    "quest_template": QUEST_COLS,
    "creature_questrelation": ["id", "quest"], "gameobject_questrelation": ["id", "quest"],
    "item_template": ["entry", "name", "class", "subclass", "spellid_1", "spellid_2", "RequiredSkill", "RequiredSkillRank"],
    "spell_template": SPELL_COLS,
    "npc_trainer": ["entry", "spell", "reqskill", "reqskillvalue"], "npc_trainer_template": ["entry", "spell", "reqskill", "reqskillvalue"],
}


def sql_val(v):
    if v is None:
        return "NULL"
    if isinstance(v, str):
        return "'" + v.replace("\\", "\\\\").replace("'", "\\'") + "'"
    return str(v)


def make_dump(rows: dict) -> str:
    out = []
    for table, cols in TABLES.items():
        out.append(f"CREATE TABLE `{table}` (")
        out += [f"  `{c}` int NOT NULL," for c in cols]
        out.append(") ENGINE=MyISAM;")
        data = rows.get(table, [])
        if data:
            tuples = []
            for r in data:
                r = {**{c: 0 for c in cols}, **r}
                tuples.append("(" + ",".join(sql_val(r[c]) for c in cols) + ")")
            out.append(f"INSERT INTO `{table}` VALUES " + ",".join(tuples) + ";")
    return "\n".join(out) + "\n"


def loot(entry, item, chance, group=0, ref=1):
    return {"entry": entry, "item": item, "ChanceOrQuestChance": chance, "groupid": group, "mincountOrRef": ref}


class ParseTest(unittest.TestCase):
    def test_values_with_escapes(self):
        rows = list(parse_values("(1,'It\\'s',NULL,2.5),(2,'a,b)','',-3);"))
        self.assertEqual(rows, [(1, "It's", None, 2.5), (2, "a,b)", "", -3)])


class BuildSourcesTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        tmp = Path(tempfile.mkdtemp())
        rows = {
            "item_template": [
                {"entry": 100, "name": "Boss Sword", "class": 2}, {"entry": 101, "name": "Grouped Helm", "class": 4},
                {"entry": 102, "name": "Grouped Boots", "class": 4}, {"entry": 103, "name": "Vendor Cloak", "class": 4},
                {"entry": 104, "name": "Quest Ring", "class": 4}, {"entry": 105, "name": "Silk Robe", "class": 4},
                {"entry": 106, "name": "Old Name", "class": 4},
                {"entry": 200, "name": "Pattern: Silk Robe", "class": 9, "subclass": 2, "spellid_1": 501,
                 "RequiredSkill": 197, "RequiredSkillRank": 150},
                {"entry": 300, "name": "Bolt of Silk", "class": 7},
            ],
            "creature_template": [
                {"Entry": 10, "Name": "Big Boss", "MinLevel": 60, "MaxLevel": 60, "Rank": 3, "LootId": 10},
                {"Entry": 11, "Name": "Merchant Mo", "SubName": "Cloth Vendor", "MinLevel": 30, "MaxLevel": 30},
                {"Entry": 12, "Name": "Quest Giver", "MinLevel": 30, "MaxLevel": 30},
                {"Entry": 13, "Name": "Pattern Dropper", "MinLevel": 40, "MaxLevel": 41, "LootId": 13},
            ],
            "creature": [
                {"guid": 1, "id": 10, "map": 409, "position_x": 1, "position_y": 2},
                {"guid": 2, "id": 11, "map": 0, "position_x": -8800.4, "position_y": 600.6},
                {"guid": 3, "id": 12, "map": 1, "position_x": 100, "position_y": 200},
                {"guid": 4, "id": 13, "map": 0, "position_x": 10, "position_y": 20},
            ],
            "creature_loot_template": [
                loot(10, 100, 25), loot(10, 0, 50, ref=-900), loot(13, 200, 3.5),
            ],
            "reference_loot_template": [
                # group 1: helm has 40%, boots share the rest equally with nothing else -> 60%
                loot(900, 101, 40, group=1), loot(900, 102, 0, group=1),
            ],
            "npc_vendor": [{"entry": 11, "item": 103, "maxcount": 0}],
            "quest_template": [{"entry": 7, "Title": "Ring Quest", "QuestLevel": 30, "RequiredRaces": 0x4D,
                                "RewChoiceItemId2": 104}],
            "creature_questrelation": [{"id": 12, "quest": 7}],
            "spell_template": [
                {"Id": 501, "SpellName": "Pattern: Silk Robe", "Effect1": 36, "EffectTriggerSpell1": 502},
                {"Id": 502, "SpellName": "Silk Robe", "Effect1": 24, "EffectItemType1": 105,
                 "Reagent1": 300, "ReagentCount1": 4},
            ],
        }
        (tmp / "db.sql").write_text(make_dump(rows))
        items = [{"id": i, "name": n} for i, n in
                 [(998, "Thane Axe"), (100, "Boss Sword"), (101, "Grouped Helm"), (102, "Grouped Boots"), (103, "Vendor Cloak"),
                  (104, "Quest Ring"), (105, "Silk Robe"), (106, "New Name On Forever"), (999, "Forever Only")]]
        (tmp / "items.json").write_text(json.dumps({"items": items}))
        api = {"namespace": "static-forever-eu", "instances": [{"id": 5, "name": "Barrow Deeps", "map": 2900, "type": "RAID"}],
               "encounters": [{"id": 50, "instance": 5, "name": "Barrow King", "items": [999]}],
               "recipes": [{"id": 77, "name": "Silk Robe", "skill": 197, "profession": "Tailoring", "item": 105,
                            "reagents": [{"id": 300, "name": "Bolt of Silk", "count": 6}]},
                           {"id": 78, "name": "Test", "profession": "Test Profession [DNT]", "item": 104, "reagents": []}]}
        (tmp / "api.json").write_text(json.dumps(api))
        # import_loot.py output: Big Boss's table (already in Classic-DB) and a Forever boss
        dcf = {"instances": {"409": {"n": "Molten Core", "raid": True, "e": [1428, 0.3, 0.3]},
                             "3065": {"n": "The Hall of Thanes", "raid": False, "e": [1455, 0.43, 0.52]}},
               "encounters": {"3493": {"n": "Faldrim Anvilmar", "m": 3065}, "409:Big Boss": {"n": "Big Boss", "m": 409},
                              "3065:trash": {"n": "Trash", "m": 3065}},
               "items": {"100": [["409:Big Boss", 20.0]], "998": [["3493", 15.5, 1], ["3065:trash", None]]}}
        (tmp / "dcf.json").write_text(json.dumps(dcf))
        dt = {"npcs": {"7000": {"n": "Thane Guard", "l": [14, 15], "u": [[1455, 0.41, 0.53]]}},
              "items": {"100": [[10, 31.0, 40]], "101": [[10, 99.0, 5]], "998": [[7000, 0.8, 120]]}}
        (tmp / "dt.json").write_text(json.dumps(dt))
        cls.out = tmp / "Sources.lua"
        build_sources.main(["--items", str(tmp / "items.json"), "--classicdb", str(tmp / "db.sql"),
                            "--api", str(tmp / "api.json"), "--loot-dcf", str(tmp / "dcf.json"),
                            "--droptables", str(tmp / "dt.json"), "--out", str(cls.out)])
        cls.lua = cls.out.read_text()

    def line(self, prefix):
        for l in self.lua.splitlines():
            if l.startswith(prefix):
                return l
        self.fail(f"no line {prefix}")

    def test_boss_drop_and_reference_groups(self):
        # measured on Forever over 40 corpses: replaces Classic-DB's 25%; boss table skipped (same NPC)
        self.assertEqual(self.line("S[100]="), 'S[100]={{"d",10,31,40}}')
        self.assertEqual(self.line("S[101]="), 'S[101]={{"d",10,20}}')   # 50% ref * 40%; 5 corpses too few
        self.assertEqual(self.line("S[102]="), 'S[102]={{"d",10,30}}')   # 50% ref * 60% share

    def test_vendor_quest_craft(self):
        self.assertEqual(self.line("S[103]="), 'S[103]={{"v",11,0}}')
        self.assertEqual(self.line("S[104]="), 'S[104]={{"q",7,1}}')
        # Forever's recipe wins (reworked reagents), skill and recipe item come from Classic-DB
        self.assertEqual(self.line("S[105]="), 'S[105]={{"c",-77}}')
        self.assertIn('T[-77]={n="Silk Robe",p=197,pn="Tailoring",r={300,6},s=150,rc=200}', self.lua)
        self.assertNotIn("T[502]=", self.lua)
        self.assertEqual(self.line("S[200]="), 'S[200]={{"d",13,3.5}}')   # where the pattern drops
        self.assertIn('T[7]={n="Ring Quest",l=30,f="A",g={12}}', self.lua)

    def test_renamed_ids_are_skipped_and_api_merged(self):
        self.assertNotIn("S[106]=", self.lua)
        self.assertEqual(self.line("S[999]="), 'S[999]={{"b",50}}')
        self.assertIn('T[50]={n="Barrow King",i="Barrow Deeps",m=2900,raid=1}', self.lua)

    def test_forever_boss_loot_and_measured_drops(self):
        self.assertEqual(self.line("S[998]="), 'S[998]={{"b",3493,15.5,1},{"b",9000001,0},{"d",7000,0.8,120}}')
        self.assertIn('T[3493]={n="Faldrim Anvilmar",i="The Hall of Thanes",m=3065}', self.lua)
        self.assertIn('T[9000001]={n="Trash mobs",i="The Hall of Thanes",m=3065}', self.lua)
        self.assertIn('T[7000]={n="Thane Guard",l={14,15},u={{1455,0.41,0.53}}}', self.lua)
        self.assertIn('[3065]={n="The Hall of Thanes",raid=false,e={1455,0.43,0.52}}', self.lua)

    def test_spawns_and_instance(self):
        self.assertIn('T[10]={n="Big Boss",l={60,60},r=3,m=409}', self.lua)
        self.assertIn('T[11]={n="Merchant Mo",l={30,30},t="Cloth Vendor",m=0,p={-8800,601}}', self.lua)

    def test_lua_compiles(self):
        try:
            subprocess.run(["luac5.1", "-p", str(self.out)], check=True)
        except FileNotFoundError:
            self.skipTest("luac5.1 not installed")


if __name__ == "__main__":
    unittest.main()
