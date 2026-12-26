"""Tests the flag library: which files are listed, how they are served and when it rescans."""

import hashlib
import io
import json
import unittest

from PIL import Image

from server.tests.support import ServerCase, png_bytes


class FlagTest(ServerCase):
    def prepare_files(self):
        flags = self.folders.assets / "flags"
        self.poland = png_bytes(6, 4)
        (flags / "Poland.png").write_bytes(self.poland)
        (flags / "united_kingdom.png").write_bytes(png_bytes())
        (flags / "labels.json").write_text(json.dumps({"united_kingdom": "UK", "ghost": "x"}))
        (flags / "not_an_image.png").write_text("this is text")
        (flags / "too_wide.png").write_bytes(png_bytes(2049, 1))
        (flags / "Bad Name!.png").write_bytes(png_bytes())
        (flags / ("x" * 33 + ".png")).write_bytes(png_bytes())
        (flags / "notes.txt").write_text("ignored")
        jpeg = io.BytesIO()
        Image.new("RGB", (4, 4)).save(jpeg, format="JPEG")
        (flags / "really_a_jpeg.png").write_bytes(jpeg.getvalue())
        (flags / "truncated.png").write_bytes(png_bytes(64, 64)[:-20])

    async def listing(self):
        return (await self.get(self.client(), "/api/flags"))["flags"]

    async def test_only_valid_flags_are_listed(self):
        sha = hashlib.sha256(self.poland).hexdigest()
        self.assertEqual(await self.listing(), [
            {"id": "poland", "label": "Poland", "sha256": sha},
            {"id": "united_kingdom", "label": "UK",
             "sha256": hashlib.sha256(png_bytes()).hexdigest()},
        ])

    async def test_flag_file_is_served_with_caching_by_version(self):
        sha = hashlib.sha256(self.poland).hexdigest()
        client = self.client()
        plain = await client.get("/assets/flags/poland.png")
        self.assertEqual(await plain.read(), self.poland)
        self.assertEqual(plain.headers["Content-Type"], "image/png")
        self.assertEqual(plain.headers["Cache-Control"], "no-cache")
        pinned = await client.get(f"/assets/flags/poland.png?v={sha[:12]}")
        self.assertEqual(pinned.headers["Cache-Control"], "public, max-age=31536000, immutable")
        again = await client.get("/assets/flags/poland.png",
                                 headers={"If-None-Match": pinned.headers["ETag"]})
        self.assertEqual(again.status, 304)
        for version in ("0" * 12, sha[:4], ""):
            other = await client.get(f"/assets/flags/poland.png?v={version}")
            self.assertEqual(other.headers["Cache-Control"], "no-cache", version)

    async def test_invalid_files_are_not_served(self):
        client = self.client()
        for name in ("not_an_image", "too_wide", "really_a_jpeg", "truncated", "Poland"):
            response = await client.get(f"/assets/flags/{name}.png")
            self.assertEqual(response.status, 404, name)

    async def test_oversized_file_is_skipped(self):
        big = self.folders.assets / "flags" / "big.png"
        big.write_bytes(png_bytes() + b"\0" * (2 * 1024 * 1024))
        self.rescan_flags()
        self.assertNotIn("big", [flag["id"] for flag in await self.listing()])

    async def test_folder_is_rescanned_when_it_changes(self):
        flags = self.folders.assets / "flags"
        await self.listing()
        (flags / "japan.png").write_bytes(png_bytes(8, 8))
        (flags / "Poland.png").unlink()
        (flags / "labels.json").write_text(json.dumps({"japan": "Nippon"}))
        self.rescan_flags()
        self.assertEqual([(flag["id"], flag["label"]) for flag in await self.listing()],
                         [("japan", "Nippon"), ("united_kingdom", "United Kingdom")])
        self.assertEqual((await self.client().get("/assets/flags/poland.png")).status, 404)

if __name__ == "__main__":
    unittest.main()
