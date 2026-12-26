"""Tests how the settings template and the personal file combine."""

import json
import tempfile
import unittest
from pathlib import Path

from server.core import config
from server.main import build
from server.tests.support import temporary_folders


class ConfigTest(unittest.TestCase):
    def test_personal_file_overrides_the_template(self):
        template = {"port": 1, "capacity": 99999, "spawn": {"a": 1, "b": 2}}
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            (folder / config.TEMPLATE).write_text(json.dumps(template))
            (folder / config.PERSONAL).write_text('{"port": 2, "spawn": {"b": 3}}')
            settings = config.load(folder)
            self.assertEqual(settings["port"], 2)
            self.assertEqual(settings["spawn"], {"a": 1, "b": 3})
            self.assertEqual(settings["capacity"], config.MAX_CAPACITY)
            (folder / config.PERSONAL).write_text('{"prot": 2}')
            with self.assertRaises(SystemExit):
                config.load(folder)


class MapNameTest(unittest.TestCase):
    """The map's name is sent to every player, so one that is not a key stops the start."""

    def test_unfit_map_name_stops_the_start(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        folders = temporary_folders(Path(temp.name))
        settings = config.load(folders.config)
        for unfit in ("../earth", "Earth", "", 7):
            settings["body"] = unfit
            with self.assertRaises(SystemExit):
                build(settings, folders)


if __name__ == "__main__":
    unittest.main()
