"""Tests what the build gives a server's manifest of its own: a sky, a visitor's pack it names."""

import copy
import json
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from tools.build import worlds

CATALOG = {
    "shapes": {"ball": {}},
    "moods": {"neutral": {}},
    "items": {"fez": {"pack": "hats"}, "cape": {"pack": "absent"}},
    "default_look": {"flag": "uk", "shape": "auto", "mood": "neutral", "items": []},
}
PACKS = {"home": {"size": 1}, "hats": {"size": 2}}
EVERYTHING = {"version": 1, "packs": PACKS, "catalog": CATALOG}
ROW = {"id": "elsewhere", "shared": ["hats"]}
SETTINGS = {"body": "home", "plugins": [], "default_flag": "uk"}
SHIPS = {"sha256": "ab", "size": 3, "kind": "visitor", "required": False,
         "homes": ["galaxy/", "source/", "assets/audio/weapons/"]}
MAIN = {"id": "main"}
HOST = {"id": "host", "shared": ["hats", "ships"]}


def orbit(parent=-1, **changes):
    return {"parent": parent, "a_m": 17500081.1, "ecc": 0.06, "inc": 0.04, "asc": 0.7,
            "peri": 3.6, "mean_lon0": 4.2, "period_days": 421.5, **changes}


def sky():
    """A star system as the game that has it describes one."""
    return {
        "system": "cleveland",
        "name": "Cleveland",
        "clock": {"unix_at_epoch": 946717200.0, "home_utc_offset_hours": 3.0},
        "star": {"spectral": "F6V", "color": [0.96, 0.96, 1.0], "radius_m": 87793.1},
        "band_axis": [0.25, 0.95, -0.35],
        "body": {"index": 2, "name": "Cleveland", "kind": "temperate", "radius_m": 1280.0,
                 "color": [0.21, 0.36, 0.39], "orbit": orbit(), "spin_hours": 24.0,
                 "tilt": 0.4788, "spin_phase": 0.2197, "solar_day_seconds": 86605.48},
        "neighbours": [
            {"index": 0, "name": "Cleveland I", "kind": "rock", "radius_m": 371.5,
             "color": [0.45, 0.39, 0.19], "orbit": orbit(a_m=5885124.4, period_days=82.2)},
            {"index": 5, "name": "Its moon", "kind": "rock", "radius_m": 90.0,
             "color": [0.5, 0.5, 0.5], "orbit": orbit(parent=0, a_m=4000.0, period_days=1.5)},
        ],
    }


def put(path, value):
    """A sky with one value replaced."""
    described = root = sky()
    *parents, last = path
    for key in parents:
        described = described[key]
    described[last] = value
    return root


def removed(path):
    """A sky with one value missing."""
    described = root = sky()
    *parents, last = path
    for key in parents:
        described = described[key]
    del described[last]
    return root


def catalog_before(catalog, packs):
    """What a server with no file of its own was given before skies: only the wearables it has."""
    own = copy.deepcopy(catalog)
    own["items"] = {key: item for key, item in own["items"].items() if item["pack"] in packs}
    return own


class SkyTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.assets = Path(self.temp.name)

    def folder(self, name, described=None):
        assets = self.assets / name
        assets.mkdir()
        if described is not None:
            (assets / worlds.SKY).write_text(json.dumps(described), encoding="utf-8")
        return assets

    def catalog(self, assets):
        return worlds.catalog_of(CATALOG, PACKS, assets, "uk")

    def manifest(self, assets):
        """The manifest file the build writes for a server with these assets, unsigned."""
        with mock.patch.object(worlds, "sign"), mock.patch("builtins.print"):
            worlds.build_one(ROW, SETTINGS, assets, EVERYTHING)
        return (assets / worlds.MANIFEST.name).read_text(encoding="utf-8")

    def test_a_server_without_a_sky_is_unchanged(self):
        plain = self.folder("plain")
        self.assertEqual(self.catalog(plain), catalog_before(CATALOG, PACKS))
        self.assertNotIn("sky", self.catalog(plain))
        before = {**EVERYTHING, "packs": PACKS, "catalog": catalog_before(CATALOG, PACKS)}
        self.assertEqual(self.manifest(plain), json.dumps(before, ensure_ascii=False, indent="\t"))

    def test_a_server_with_a_sky_gets_it_and_nothing_else_changes(self):
        own = self.catalog(self.folder("starry", sky()))
        self.assertEqual(own.pop("sky"), sky())
        self.assertEqual(own, catalog_before(CATALOG, PACKS))

    def test_one_servers_sky_does_not_reach_another(self):
        starry = self.manifest(self.folder("starry", sky()))
        plain = self.manifest(self.folder("plain"))
        self.assertEqual(json.loads(starry)["catalog"]["sky"], sky())
        self.assertNotIn("sky", plain)
        self.assertEqual(CATALOG.get("sky"), None)

    def test_every_number_is_written_as_it_was_read(self):
        described = sky()
        described["body"]["orbit"]["inc"] = 0.044756777351870634
        described["body"]["tilt"] = 0.47887344851442637
        written = json.loads(self.manifest(self.folder("starry", described)))["catalog"]["sky"]
        self.assertEqual(written["body"]["orbit"]["inc"].hex(), (0.044756777351870634).hex())
        self.assertEqual(written["body"]["tilt"].hex(), (0.47887344851442637).hex())

    def test_a_sky_the_game_cannot_draw_is_refused(self):
        unfit = [
            removed(["clock"]), removed(["star", "radius_m"]), removed(["band_axis"]),
            removed(["body", "spin_phase"]), removed(["body", "orbit", "peri"]),
            removed(["neighbours", 0, "color"]), removed(["neighbours", 0, "name"]),
            put(["band_axis"], [0, 0, 0]), put(["band_axis"], [1.0, 0.0]),
            put(["star", "color"], "white"), put(["body", "tilt"], "0.4"),
            put(["body", "tilt"], float("nan")), put(["body", "spin_hours"], 0.0),
            put(["body", "solar_day_seconds"], -1.0), put(["body", "orbit", "ecc"], 1.0),
            put(["body", "orbit", "period_days"], 0.0), put(["neighbours", 0, "index"], 2),
            put(["neighbours", 1, "orbit", "parent"], 9),
            put(["neighbours", 0, "orbit", "parent"], 5), put(["neighbours"], {}), [], "sky",
        ]
        for number, described in enumerate(unfit):
            with self.subTest(number=number), self.assertRaises(SystemExit):
                self.catalog(self.folder(f"unfit{number}", described))

    def test_a_server_says_of_its_lamps_in_a_file_of_their_own(self):
        assets = self.folder("lit", sky())
        (assets / worlds.LIGHTING).write_text('{"lamps": "every"}', encoding="utf-8")
        own = self.catalog(assets)
        self.assertEqual(own.pop("lighting"), {"lamps": "every"})
        self.assertEqual(own.pop("sky"), sky())
        self.assertEqual(own, catalog_before(CATALOG, PACKS))
        self.assertNotIn("lighting", self.catalog(self.folder("plain")))

    def test_lamps_the_game_has_no_word_for_are_refused(self):
        unfit = ['{"lamps": "all"}', '{}', '"every"', '{"lamps": "every", "more": 1}']
        for number, said in enumerate(unfit):
            assets = self.folder(f"unlit{number}")
            (assets / worlds.LIGHTING).write_text(said, encoding="utf-8")
            with self.subTest(said=said), self.assertRaises(SystemExit):
                self.catalog(assets)

    def test_a_moon_of_a_neighbour_is_fit(self):
        self.assertEqual(self.catalog(self.folder("starry", sky()))["sky"]["neighbours"][1]
                         ["orbit"]["parent"], 0)


class VisitorPackTest(unittest.TestCase):
    """A pack another game built goes to the servers whose `shared` names it, and no other."""

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.assets = Path(self.temp.name)

    def manifest(self, row, packs):
        """The manifest file the build writes for a server when these are all the packs."""
        with mock.patch.object(worlds, "sign"), mock.patch("builtins.print"):
            worlds.build_one(row, SETTINGS, self.assets, {**EVERYTHING, "packs": packs})
        return (self.assets / worlds.MANIFEST.name).read_text(encoding="utf-8")

    def test_a_server_that_names_no_packs_is_not_offered_it(self):
        with_ships = {**PACKS, "ships": SHIPS}
        self.assertEqual(worlds.shared_packs(MAIN, with_ships), worlds.shared_packs(MAIN, PACKS))
        self.assertEqual(worlds.shared_packs(MAIN, PACKS), set(PACKS))
        self.assertEqual(self.manifest(MAIN, with_ships), self.manifest(MAIN, PACKS))
        self.assertNotIn("ships", self.manifest(MAIN, with_ships))

    def test_a_server_that_names_other_packs_is_not_offered_it(self):
        with_ships = {**PACKS, "ships": SHIPS}
        self.assertEqual(self.manifest(ROW, with_ships), self.manifest(ROW, PACKS))
        self.assertNotIn("ships", self.manifest(ROW, with_ships))

    def test_a_server_that_names_it_is_offered_it_with_its_folders(self):
        packs = json.loads(self.manifest(HOST, {**PACKS, "ships": SHIPS}))["packs"]
        self.assertEqual(packs, {**PACKS, "ships": SHIPS})
        self.assertEqual(packs["ships"]["homes"], ["galaxy/", "source/", "assets/audio/weapons/"])

    def test_one_without_folders_is_refused_where_it_is_offered(self):
        homeless = {key: value for key, value in SHIPS.items() if key != "homes"}
        unfit = [homeless, *({**SHIPS, "homes": homes}
                             for homes in ([], "galaxy/", None, [1], [""], ["galaxy/", None], {}))]
        for number, entry in enumerate(unfit):
            with self.subTest(number=number), self.assertRaises(SystemExit):
                self.manifest(HOST, {**PACKS, "ships": entry})
            with self.subTest(elsewhere=number):
                self.assertEqual(self.manifest(MAIN, {**PACKS, "ships": entry}),
                                 self.manifest(MAIN, PACKS))

    def test_two_that_share_a_folder_are_offered_only_beside_each_other(self):
        host = {"id": "host", "shared": ["hats", "ships", "bodies"]}
        bodies = {**SHIPS, "sha256": "cd", "homes": ["source/", "scripts/"]}
        for ships_say, bodies_say in ((None, None), (["bodies"], None), (None, ["ships"]),
                                      (["hats"], ["hats"]), ("bodies", "ships")):
            unfit = {**PACKS, "ships": {**SHIPS, "beside": ships_say},
                     "bodies": {**bodies, "beside": bodies_say}}
            with self.subTest(ships=ships_say, bodies=bodies_say), self.assertRaises(SystemExit):
                self.manifest(host, unfit)
        fit = {**PACKS, "ships": {**SHIPS, "beside": ["bodies"]},
               "bodies": {**bodies, "beside": ["ships"]}}
        self.assertEqual(json.loads(self.manifest(host, fit))["packs"], fit)
        apart = {**PACKS, "ships": SHIPS, "bodies": {**bodies, "homes": ["scripts/", "life/"]}}
        self.assertEqual(json.loads(self.manifest(host, apart))["packs"], apart)
        alone = {**PACKS, "ships": fit["ships"]}
        self.assertEqual(self.manifest(HOST, fit), self.manifest(HOST, alone))
        self.assertEqual(self.manifest(MAIN, fit), self.manifest(MAIN, PACKS))

    def test_a_pack_built_here_needs_no_folders(self):
        packs = {**PACKS, "ships": {"size": 3, "kind": "code", "required": False}}
        self.assertEqual(json.loads(self.manifest(HOST, packs))["packs"], packs)
        self.assertIn("ships", worlds.shared_packs(MAIN, packs))


if __name__ == "__main__":
    unittest.main()
