"""Tests the manifest signing tool on a temporary project folder."""

import base64
import contextlib
import importlib.util
import io
import os
import tempfile
import unittest
from pathlib import Path

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding

from server.core.paths import ROOT

MANIFEST = b'{"version": 1, "packs": {}}'


def load_tool():
    path = ROOT / "tools" / "build" / "sign_manifest.py"
    spec = importlib.util.spec_from_file_location("sign_manifest", path)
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


if __name__ == "__main__":
    unittest.main()
