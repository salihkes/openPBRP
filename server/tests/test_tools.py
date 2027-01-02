"""Tests the manifest signing tool and the engine twin tool on temporary project folders."""

import base64
import contextlib
import importlib.util
import io
import json
import os
import tempfile
import unittest
from pathlib import Path

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding

from server.core import directory
from server.core.paths import ROOT
from server.tests.support import temporary_folders

MANIFEST = b'{"version": 1, "packs": {}}'


def load_tool(folder="build", name="sign_manifest"):
    path = ROOT / "tools" / folder / f"{name}.py"
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class SignManifestTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tool = load_tool()

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def sign(self):
        with contextlib.redirect_stdout(io.StringIO()):
            return self.tool.sign(self.root)

    def verify(self, data):
        key = serialization.load_pem_public_key((self.root / self.tool.PUBLIC_KEY).read_bytes())
        signature = base64.b64decode((self.root / self.tool.SIGNATURE).read_text())
        key.verify(signature, data, padding.PKCS1v15(), hashes.SHA256())
        return key

    def test_signs_the_exact_bytes(self):
        manifest = self.root / self.tool.MANIFEST
        manifest.parent.mkdir(parents=True)
        manifest.write_bytes(MANIFEST)
        self.assertTrue(self.sign())
        key = self.verify(MANIFEST)
        self.assertEqual(key.key_size, 3072)
        with self.assertRaises(InvalidSignature):
            self.verify(MANIFEST + b" ")

    def test_key_is_private_and_kept(self):
        manifest = self.root / self.tool.MANIFEST
        manifest.parent.mkdir(parents=True)
        manifest.write_bytes(MANIFEST)
        self.sign()
        private = self.root / self.tool.PRIVATE_KEY
        if os.name == "posix":
            self.assertEqual(private.stat().st_mode & 0o777, 0o600)
        first = private.read_bytes()
        public = (self.root / self.tool.PUBLIC_KEY).read_bytes()
        self.assertTrue(public.startswith(b"-----BEGIN PUBLIC KEY-----"))
        manifest.write_bytes(MANIFEST + b"\n")
        self.sign()
        self.assertEqual(private.read_bytes(), first)
        self.assertEqual((self.root / self.tool.PUBLIC_KEY).read_bytes(), public)
        self.verify(MANIFEST + b"\n")

    def test_missing_manifest_is_reported(self):
        self.assertFalse(self.sign())
        self.assertTrue((self.root / self.tool.PUBLIC_KEY).exists())
        self.assertFalse((self.root / self.tool.SIGNATURE).exists())


class EngineTwinTest(unittest.TestCase):
    NAMES = {"lights_per_object": "rendering/limits/opengl/max_lights_per_object",
             "renderable_lights": "rendering/limits/opengl/max_renderable_lights"}
    ASKED = {"lights_per_object": 32, "renderable_lights": 64}

    @classmethod
    def setUpClass(cls):
        cls.tool = load_tool("dev", "engine_twin")

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        for folder in ("client/src", "protocol", ".hidden", "output"):
            (self.root / folder).mkdir(parents=True)
        (self.root / "client" / "project.godot").write_text("the project")

    def test_the_twin_links_the_client_and_holds_the_settings(self):
        twin = self.tool.make(self.root, self.ASKED, self.NAMES)
        self.assertEqual(twin.parent.parent, self.root / "output" / "engine")
        self.assertEqual((twin / "project.godot").read_text(), "the project")
        self.assertTrue((twin / "src").is_symlink())
        self.assertTrue((twin.parent / "protocol").is_symlink())
        self.assertEqual(sorted(path.name for path in twin.parent.iterdir()),
                         ["client", "protocol"])
        self.assertEqual((twin / "override.cfg").read_text(), (
            "[rendering]\n\nlimits/opengl/max_lights_per_object=32\n\n"
            "[rendering]\n\nlimits/opengl/max_renderable_lights=64\n"))
        self.assertEqual(sorted(path.name for path in (self.root / "client").iterdir()),
                         ["project.godot", "src"])

    def test_the_same_settings_give_the_same_twin_again(self):
        first = self.tool.make(self.root, self.ASKED, self.NAMES)
        self.assertEqual(self.tool.make(self.root, dict(self.ASKED), self.NAMES), first)
        other = self.tool.make(self.root, {**self.ASKED, "renderable_lights": 128}, self.NAMES)
        self.assertNotEqual(other, first)

    def test_what_is_named_is_laid_over_the_engines_own(self):
        folders = temporary_folders(self.root / "site")
        asked = self.tool.asked_of(["renderable_lights=64"], folders)
        self.assertEqual(asked, {"lights_per_object": 8, "renderable_lights": 64})
        (folders.config / directory.FILE).write_text(json.dumps([
            {"id": "first", "title": "First"},
            {"id": "asking", "title": "Asking", "settings": {"engine": self.ASKED}},
        ]))
        self.assertEqual(self.tool.asked_of(["asking"], folders), self.ASKED)
        self.assertEqual(self.tool.asked_of(["first"], folders),
                         {"lights_per_object": 8, "renderable_lights": 32})
        with self.assertRaises(SystemExit):
            self.tool.asked_of(["nowhere"], folders)


if __name__ == "__main__":
    unittest.main()
