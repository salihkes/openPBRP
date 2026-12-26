"""Tests file serving: the web build, the manifest and content blobs."""

import hashlib
import json
import os
import unittest

from server.tests.support import ServerCase, png_bytes

BLOB = b"pack bytes"
BLOB_NAME = hashlib.sha256(BLOB).hexdigest() + ".pck"
SECRET = "do not serve this"
ESCAPES = (
    "/../config/server.json",
    "/%2e%2e/config/server.json",
    "/..%2fconfig%2fserver.json",
    "/..%5cconfig%5cserver.json",
    "/assets/../config/server.json",
    "/assets/%2e%2e/config/server.json",
    "/assets/..%2fconfig%2fserver.json",
    "/assets/blobs/../../config/server.json",
    "/assets/blobs/..%2f..%2fconfig%2fserver.json",
    "/assets/blobs/%2e%2e%2f%2e%2e%2fconfig%2fserver.json",
    "/assets/blobs/....//....//config/server.json",
    "/assets/flags/../../config/server.json",
    "/assets/flags/..%2f..%2fconfig%2fserver.json",
    "/assets/flags/..%2f..%2fconfig%2fserver.png",
    "/assets/flags/..%2fsecret.png",
    "/assets/flags/%2e%2e%2fsecret.png",
    "/assets/flags/labels.json",
    "/assets/secret.png",
    "/assets/flags/poland.png%00.json",
    "//config/server.json",
    "/.hidden",
    "/assets/blobs/.hidden",
)


class WebBuildTest(ServerCase):
    def prepare_files(self):
        web = self.folders.web
        (web / "index.html").write_text("<!doctype html><title>game</title>")
        (web / "index.js").write_text("const game = 1;")
        (web / "index.wasm").write_bytes(b"\0asm plain")
        (web / "index.wasm.br").write_bytes(b"brotli bytes")
        (web / "index.wasm.gz").write_bytes(b"gzip bytes")
        (web / "index.pck").write_bytes(b"GDPC")
        (web / "index.pck.gz").write_bytes(b"gzip pack")
        (web / ".hidden").write_text(SECRET)
        (self.folders.config / "server.json").write_text(json.dumps({"port": 1}))
        (self.folders.assets / "secret.png").write_bytes(png_bytes())
        (self.folders.assets / "manifest.json").write_text('{"version": 1}')
        (self.folders.assets / "manifest.sig").write_text("c2lnbmF0dXJl\n")
        (self.folders.assets / "blobs").mkdir()
        (self.folders.assets / "blobs" / BLOB_NAME).write_bytes(BLOB)
        (self.folders.assets / "blobs" / ".hidden").write_text(SECRET)
        (self.folders.assets / "flags" / "poland.png").write_bytes(png_bytes())

    async def fetch(self, path, **headers):
        session = self.client().session
        return await session.get(self.server.make_url(path), headers=headers,
                                 auto_decompress=False)

    async def test_index_is_served_and_revalidated(self):
        response = await self.fetch("/")
        self.assertEqual(response.status, 200)
        self.assertEqual(response.headers["Content-Type"], "text/html; charset=utf-8")
        self.assertEqual(response.headers["Cache-Control"], "no-cache")
        self.assertIn("<title>game</title>", await response.text())

    async def test_content_types(self):
        expected = {
            "/index.js": "text/javascript; charset=utf-8",
            "/index.wasm": "application/wasm",
            "/index.pck": "application/octet-stream",
            "/assets/manifest.json": "application/json",
            "/assets/manifest.sig": "text/plain; charset=utf-8",
            f"/assets/blobs/{BLOB_NAME}": "application/octet-stream",
            "/assets/flags/poland.png": "image/png",
        }
        for path, content_type in expected.items():
            response = await self.fetch(path, **{"Accept-Encoding": "identity"})
            self.assertEqual(response.status, 200, path)
            self.assertEqual(response.headers["Content-Type"], content_type, path)

    async def test_compressed_siblings_are_served_when_accepted(self):
        response = await self.fetch("/index.wasm", **{"Accept-Encoding": "gzip, br"})
        self.assertEqual(response.headers["Content-Encoding"], "br")
        self.assertEqual(response.headers["Content-Type"], "application/wasm")
        self.assertIn("Accept-Encoding", response.headers["Vary"])
        self.assertEqual(await response.read(), b"brotli bytes")
        response = await self.fetch("/index.wasm", **{"Accept-Encoding": "gzip"})
        self.assertEqual(response.headers["Content-Encoding"], "gzip")
        self.assertEqual(await response.read(), b"gzip bytes")
        response = await self.fetch("/index.pck", **{"Accept-Encoding": "br, gzip"})
        self.assertEqual(response.headers["Content-Encoding"], "gzip")
        response = await self.fetch("/index.wasm", **{"Accept-Encoding": "identity"})
        self.assertNotIn("Content-Encoding", response.headers)
        self.assertEqual(await response.read(), b"\0asm plain")

    async def test_etag_gives_not_modified(self):
        first = await self.fetch("/index.js")
        etag = first.headers["ETag"]
        again = await self.fetch("/index.js", **{"If-None-Match": etag})
        self.assertEqual(again.status, 304)
        self.assertEqual(await again.read(), b"")

    async def test_manifest_and_signature(self):
        response = await self.fetch("/assets/manifest.json")
        self.assertEqual(await response.read(), b'{"version": 1}')
        self.assertEqual(response.headers["Cache-Control"], "no-cache")
        self.assertEqual((await self.fetch("/assets/manifest.sig")).status, 200)

    async def test_blobs_are_immutable(self):
        response = await self.fetch(f"/assets/blobs/{BLOB_NAME}")
        self.assertEqual(await response.read(), BLOB)
        self.assertEqual(response.headers["Cache-Control"], "public, max-age=31536000, immutable")
        self.assertIn("ETag", response.headers)
        for name in ("abc.pck", BLOB_NAME.upper(), BLOB_NAME + "x" * 9, BLOB_NAME[:-4],
                     "0" * 64 + ".pck"):
            self.assertEqual((await self.fetch(f"/assets/blobs/{name}")).status, 404, name)

    async def test_nothing_outside_the_served_folders_can_be_named(self):
        for target in ESCAPES:
            status = await self.raw_status(target)
            self.assertIn(status, (400, 403, 404), target)

    async def test_symlink_out_of_the_web_build_is_not_followed(self):
        link = self.folders.web / "leak.json"
        try:
            os.symlink(self.folders.config / "server.json", link)
        except (OSError, NotImplementedError):
            self.skipTest("no symlinks here")
        self.assertEqual((await self.fetch("/leak.json")).status, 404)

    async def test_missing_files_are_not_found(self):
        for path in ("/missing.js", "/assets/missing.json", "/assets/flags/missing.png",
                     "/assets/flags/poland", "/assets/flags/poland.jpg"):
            self.assertEqual((await self.fetch(path)).status, 404, path)


class MissingWebBuildTest(ServerCase):
    def prepare_files(self):
        self.folders.web.rmdir()

    async def test_plain_message_without_a_web_build(self):
        response = await self.client().get("/")
        self.assertEqual(response.status, 503)
        self.assertEqual(response.content_type, "text/plain")
        self.assertIn("not installed", await response.text())
        self.assertEqual((await self.client().get("/index.js")).status, 404)
        self.assertEqual((await self.client().get("/api/status")).status, 200)


if __name__ == "__main__":
    unittest.main()
