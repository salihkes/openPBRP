"""Tests what the server reads from the content manifest: wearable keys and the default look."""

import json
import tempfile
import unittest
from pathlib import Path

from server.core.contract import Contract
from server.core.paths import Folders
from server.world.catalog import Catalog


class NoFlags:
    def has(self, _flag):
        return False


class CatalogTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.assets = Path(self.temp.name)
        self.catalog = Catalog(self.assets, Contract(Folders().contract), "blank")

    def write(self, catalog):
        (self.assets / "manifest.json").write_text(json.dumps({"catalog": catalog}))

    def test_minimum_without_a_manifest(self):
        self.assertEqual(self.catalog.keys(), {"shapes": ["ball"], "moods": ["neutral"],
                                               "items": []})
        self.assertEqual(self.catalog.default_look(), {"flag": "blank", "shape": "ball",
                                                       "mood": "neutral", "items": []})

    def test_groups_may_be_objects_or_lists(self):
        self.write({"shapes": ["cube", "Bad Key", 5], "moods": [{"id": "happy"}, {"x": 1}],
                    "items": {"hat": {}, "scarf": {}}})
        self.assertEqual(self.catalog.keys(), {"shapes": ["cube"], "moods": ["happy"],
                                               "items": ["hat", "scarf"]})
        self.assertEqual(self.catalog.default_look()["shape"], "cube")

    def test_one_item_per_slot(self):
        slots = ["head", "face", "neck", "chest", "outerwear", "decoration"]
        items = {slot: {"slot": slot} for slot in slots}
        items["hat"] = {"slot": "head"}
        look = {**self.catalog.default_look(), "items": slots}
        clash = {**look, "items": ["head", "hat"]}
        for entries in (items, [{"id": key, **spec} for key, spec in items.items()]):
            self.write({"items": entries, "default_look": clash})
            self.assertEqual(self.catalog.default_look()["items"], [])
            self.assertTrue(self.catalog.allows(look, NoFlags()))
            self.assertFalse(self.catalog.allows(clash, NoFlags()))

    def test_items_without_slots_can_be_worn_together(self):
        look = {**self.catalog.default_look(), "items": ["hat", "scarf"]}
        for entries in (["hat", "scarf"], {"hat": {}, "scarf": {}}):
            self.write({"items": entries})
            self.assertTrue(self.catalog.allows(look, NoFlags()))

    def test_empty_or_broken_manifest_falls_back(self):
        self.write({"shapes": {}, "moods": [], "items": "hat"})
        self.assertEqual(self.catalog.keys(), {"shapes": ["ball"], "moods": ["neutral"],
                                               "items": []})
        (self.assets / "manifest.json").write_text("{ not json")
        self.assertEqual(self.catalog.keys()["shapes"], ["ball"])
        (self.assets / "manifest.json").write_text("[1, 2, 3, 4]")
        self.assertEqual(self.catalog.keys()["shapes"], ["ball"])

    def test_manifest_may_state_the_default_look(self):
        stated = {"flag": "uk", "shape": "auto", "mood": "happy", "items": []}
        groups = {"shapes": {"ball": {}, "auto": {}}, "moods": ["neutral", "happy"]}
        self.write({**groups, "default_look": stated})
        self.assertEqual(self.catalog.default_look(), stated)
        self.assertTrue(self.catalog.allows({**stated, "mood": "neutral"}, NoFlags()))
        self.assertFalse(self.catalog.allows({**stated, "flag": "blank"}, NoFlags()))
        for broken in ({**stated, "shape": "pyramid"}, {**stated, "items": ["hat"]},
                       {"flag": "uk"}, "uk", {**stated, "flag": ""}):
            self.write({**groups, "default_look": broken})
            self.assertEqual(self.catalog.default_look(), {"flag": "blank", "shape": "ball",
                                                           "mood": "neutral", "items": []})

    def test_manifest_is_read_again_when_it_changes(self):
        self.write({"shapes": ["cube"]})
        self.assertEqual(self.catalog.keys()["shapes"], ["cube"])
        self.write({"shapes": ["pyramid", "cube"]})
        self.assertEqual(self.catalog.keys()["shapes"], ["pyramid", "cube"])


if __name__ == "__main__":
    unittest.main()
