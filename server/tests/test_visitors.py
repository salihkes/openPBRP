"""Tests the entrance for players of another game: their passes, and the files sent for them."""

import base64
import hashlib
import json
import secrets
import struct
import tempfile
import time
import unittest
from pathlib import Path

from aiohttp import WSServerHandshakeError
from aiohttp.test_utils import TestClient
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ed25519, rsa

from server.core import config
from server.main import build
from server.net import received
from server.tests.support import (
    CHEAP_HASH, ORIGIN, PASSWORD, ServerCase, Wire, png_bytes, temporary_folders,
)

MARK = "p8"
KEY_FILE = "visitors_p8.pub"
VISITORS = [{"mark": MARK, "key": KEY_FILE}]
NAME = "Star_Pilot"
SHOWN = f"{NAME}@{MARK}"
PUBLIC_PEM = (serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo)


def signed(key, **changes):
    """A pass for the test server signed with `key`; `changes` replaces parts of its claim."""
    claim = {"from": MARK, "to": ORIGIN, "name": NAME, "until": time.time() + 60,
             "nonce": secrets.token_urlsafe(16)}
    claim.update(changes)
    claim = {key: value for key, value in claim.items() if value is not None}
    said = json.dumps(claim).encode()
    parts = (said, key.sign(said))
    return ".".join(base64.urlsafe_b64encode(part).decode() for part in parts)


def named(content, kind):
    return f"{hashlib.sha256(content).hexdigest()}.{kind}"


def model_bytes(description=None, data=b"\0\0\0\0"):
    """Test data: a binary glTF holding `description` and one block of data."""
    said = json.dumps(description or {"asset": {"version": "2.0"}}).encode()
    said += b" " * (-len(said) % 4)
    chunks = struct.pack("<II", len(said), 0x4E4F534A) + said
    chunks += struct.pack("<II", len(data), 0x004E4942) + data
    return struct.pack("<4sII", b"glTF", 2, 12 + len(chunks)) + chunks


class VisitorCase(ServerCase):
    SETTINGS = {"visitors": VISITORS}

    def prepare_files(self):
        self.key = ed25519.Ed25519PrivateKey.generate()
        public = self.key.public_key().public_bytes(*PUBLIC_PEM)
        (self.folders.config / KEY_FILE).write_bytes(public)

    async def visit(self, carried, path="/visit"):
        """The wire of a caller that is no browser: it sends no Origin, only what it carries."""
        client = TestClient(self.server)
        self.clients.append(client)
        headers = {"Authorization": f"Bearer {carried}"} if carried else {}
        return Wire(await client.ws_connect(path, headers=headers), self.rules)

    async def status(self, carried):
        """The status a pass is turned away with."""
        with self.assertRaises(WSServerHandshakeError) as refused:
            await self.visit(carried)
        return refused.exception.status


class EntranceTest(VisitorCase):
    async def test_good_pass_lets_its_holder_in_under_a_marked_name(self):
        local, _ = await self.join("Local_One")
        wire = await self.visit(signed(self.key))
        welcome = await wire.expect("welcome")
        self.assertEqual(welcome["you"]["name"], SHOWN)
        self.assertEqual((await local.expect("join"))["player"]["name"], SHOWN)
        await wire.send("chat", text="greetings from far away")
        self.assertEqual((await local.expect("said"))["text"], "greetings from far away")

    async def test_pass_is_taken_once(self):
        carried = signed(self.key)
        await (await self.visit(carried)).expect("welcome")
        self.assertEqual(await self.status(carried), 403)

    async def test_returning_visitor_is_the_same_account(self):
        first = await (await self.visit(signed(self.key))).expect("welcome")
        again = await (await self.visit(signed(self.key))).expect("welcome")
        self.assertEqual(first["you"]["id"], again["you"]["id"])

    async def test_passes_that_are_not_good_are_refused(self):
        other = ed25519.Ed25519PrivateKey.generate()
        now = time.time()
        refused = {
            "no pass": "",
            "not a pass": "hello",
            "signed by someone else": signed(other),
            "from a game not listed": signed(self.key, **{"from": "zz"}),
            "for another server": signed(self.key, to=ORIGIN + "/elsewhere"),
            "run out": signed(self.key, until=now - 1),
            "good for too long": signed(self.key, until=now + 3600),
            "a name no account may have": signed(self.key, name="x"),
            "a name with a mark of its own": signed(self.key, name="Pilot@zz"),
            "a nonce too short": signed(self.key, nonce="short"),
            "too long": signed(self.key) + "A" * 2000,
        }
        for why, carried in refused.items():
            with self.subTest(why):
                self.assertEqual(await self.status(carried), 403)
        self.assertEqual(self.state.accounts.everyone(), [])

    async def test_banned_visitor_is_told_and_turned_away(self):
        wire = await self.visit(signed(self.key))
        account_id = (await wire.expect("welcome"))["you"]["id"]
        self.state.moderation.ban(account_id, 1, "rude")
        turned_away = await self.visit(signed(self.key))
        self.assertIn("rude", await self.notice(turned_away))
        self.assertTrue(await turned_away.is_closed())

    async def test_nobody_signs_in_or_registers_under_a_marked_name(self):
        await (await self.visit(signed(self.key))).expect("welcome")
        client = self.client()
        body = {"name": SHOWN, "password": PASSWORD}
        await self.post(client, "/api/register", body, status=400)
        await self.post(client, "/api/login", body, status=400)


class FilesTest(VisitorCase):
    """A file is taken only under a grant for exactly it, and only when it is what it says."""

    def grant(self, content, kind, **changes):
        claim = {"file": named(content, kind), "size": len(content), "name": None}
        claim.update(changes)
        return signed(self.key, **claim)

    async def send(self, content, kind, carried=None, name=None):
        """The status the server answers a file with."""
        client = TestClient(self.server)
        self.clients.append(client)
        carried = self.grant(content, kind) if carried is None else carried
        headers = {"Authorization": f"Bearer {carried}"}
        path = f"/visit/file/{name or named(content, kind)}"
        async with client.put(path, data=content, headers=headers) as answer:
            return answer.status

    async def test_granted_file_is_kept_and_served_where_packs_are(self):
        for content, kind in ((model_bytes(), "glb"), (png_bytes(), "png"), (b'{"a": 1}', "json")):
            with self.subTest(kind):
                self.assertEqual(await self.send(content, kind), 201)
                await self.assert_served(content, kind)

    async def assert_served(self, content, kind):
        async with self.client().get(f"/assets/blobs/{named(content, kind)}") as answer:
            self.assertEqual(answer.status, 200)
            self.assertEqual(await answer.read(), content)
            self.assertIn("immutable", answer.headers["Cache-Control"])

    @unittest.skipIf(received.brotli is None, "brotli is not installed")
    async def test_model_is_sent_smaller_to_a_browser_that_unpacks_and_whole_to_any_other(self):
        content = model_bytes(data=bytes(4096))
        name = named(content, "glb")
        self.assertEqual(await self.send(content, "glb"), 201)
        path = f"/assets/blobs/{name}"
        async with self.client().get(path, headers={"Accept-Encoding": "br"},
                                     auto_decompress=False) as answer:
            packed = await answer.read()
            self.assertEqual(answer.headers.get("Content-Encoding"), "br")
            self.assertLess(len(packed), len(content) // 4)
            self.assertEqual(received.brotli.decompress(packed), content)
        async with self.client().get(path, headers={"Accept-Encoding": "identity"}) as answer:
            self.assertNotIn("Content-Encoding", answer.headers)
            self.assertEqual(await answer.read(), content)
        async with self.client().get(path + ".br") as answer:
            self.assertEqual(answer.status, 404)
        picture = png_bytes()
        self.assertEqual(await self.send(picture, "png"), 201)
        kept = sorted(file.name for file in self.state.received.folder.iterdir())
        self.assertEqual(kept, sorted([name, name + ".br", named(picture, "png")]))
        self.assertEqual(self.state.received._used(), len(content) + len(packed) + len(picture))

    async def test_file_already_here_is_not_sent_twice(self):
        content = model_bytes()
        self.assertEqual(await self.send(content, "glb"), 201)
        self.assertEqual(await self.send(content, "glb"), 200)

    async def test_files_without_a_good_grant_are_refused(self):
        content = png_bytes()
        other = ed25519.Ed25519PrivateKey.generate()
        refused = {
            "no grant": "",
            "a pass": signed(self.key),
            "signed by someone else": signed(other, file=named(content, "png"),
                                             size=len(content), name=None),
            "for another file": self.grant(content + b"x", "png"),
            "for another server": self.grant(content, "png", to=ORIGIN + "/elsewhere"),
            "a size that is no number": self.grant(content, "png", size=True),
        }
        for why, carried in refused.items():
            with self.subTest(why):
                self.assertEqual(await self.send(content, "png", carried), 403)
        self.assertFalse(self.state.received.folder.exists())

    async def test_grant_is_no_pass(self):
        self.assertEqual(await self.status(self.grant(png_bytes(), "png")), 403)

    async def test_files_that_are_not_what_they_say_are_refused(self):
        outside = {"asset": {"version": "2.0"}, "images": [{"uri": "https://elsewhere/a.png"}]}
        script = b"extends Node\n"
        unfit = {
            "a script": (script, "gd", 413),
            "a pack": (b"GDPC" + bytes(64), "pck", 413),
            "a picture named a model": (png_bytes(), "glb", 400),
            "a model named a picture": (model_bytes(), "png", 400),
            "a model that points outside itself": (model_bytes(outside), "glb", 400),
            "a model cut short": (model_bytes()[:-4], "glb", 400),
            "text named data": (b"not json", "json", 400),
        }
        for why, (content, kind, status) in unfit.items():
            with self.subTest(why):
                self.assertEqual(await self.send(content, kind), status)
        self.assertEqual(list(self.state.received.folder.glob("*.*")), [])

    async def test_body_must_be_as_long_as_the_grant_says(self):
        content = png_bytes()
        name = named(content, "png")
        for size in (len(content) - 1, len(content) + 1):
            with self.subTest(size):
                carried = self.grant(content, "png", size=size)
                self.assertIn(await self.send(content, "png", carried, name), (400, 413))

    async def test_file_larger_than_allowed_is_refused_before_it_is_read(self):
        self.state.received.largest = 8
        self.assertEqual(await self.send(png_bytes(), "png"), 413)
        self.state.received.largest = 1 << 20
        self.state.received.room = 8
        self.assertEqual(await self.send(png_bytes(), "png"), 413)


class ClosedTest(ServerCase):
    async def test_server_that_lists_no_games_has_no_entrance(self):
        key = ed25519.Ed25519PrivateKey.generate()
        client = TestClient(self.server)
        self.clients.append(client)
        with self.assertRaises(WSServerHandshakeError) as refused:
            await client.ws_connect("/visit", headers={"Authorization": f"Bearer {signed(key)}"})
        self.assertEqual(refused.exception.status, 404)
        async with client.put("/visit/file/" + named(b"{}", "json"), data=b"{}") as answer:
            self.assertEqual(answer.status, 404)


class SettingsTest(unittest.TestCase):
    """A visitors setting that cannot be used must stop the server before it serves anyone."""

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folders = temporary_folders(Path(self.temp.name))

    def refusal(self, visitors):
        settings = config.load(self.folders.config)
        settings.update(origins=[ORIGIN], argon2=CHEAP_HASH, visitors=visitors)
        with self.assertRaises(SystemExit) as stopped:
            build(settings, self.folders)
        return str(stopped.exception)

    def write_key(self, key):
        (self.folders.config / KEY_FILE).write_bytes(key.public_key().public_bytes(*PUBLIC_PEM))

    def test_entry_needs_a_mark_and_a_key_file(self):
        self.assertIn("needs a mark and a key file", self.refusal([{"mark": MARK}]))
        self.assertIn("cannot be a mark", self.refusal([{"mark": "Not A Mark", "key": KEY_FILE}]))

    def test_key_file_must_hold_an_ed25519_public_key(self):
        self.assertIn("is not a public key", self.refusal(VISITORS))
        self.write_key(rsa.generate_private_key(public_exponent=65537, key_size=2048))
        self.assertIn("is not an Ed25519 key", self.refusal(VISITORS))

    def test_mark_is_listed_once(self):
        self.write_key(ed25519.Ed25519PrivateKey.generate())
        self.assertIn("listed twice", self.refusal(VISITORS * 2))


if __name__ == "__main__":
    unittest.main()
