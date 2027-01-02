"""A site with two servers: their lists, content, accounts, sockets and what each remembers."""

import hashlib
import json
import math
import tempfile
import unittest
from pathlib import Path

from aiohttp import WSServerHandshakeError

from server.core import config, directory
from server.main import build
from server.net import music
from server.core.state import STATE
from server.tests.support import PASSWORD, ServerCase, png_bytes, temporary_folders

MAIN = {"id": "first", "title": "First", "description": "The main server"}
FURTHER = {
    "id": "second",
    "title": "Second",
    "settings": {
        "body": "moon",
        "radius": 1280.0,
        "spawn": {
            "latitude": -5.5,
            "longitude": 68.5,
            "heading": 278.0,
            "altitude": 4.5,
            "scatter": 0.0,
        },
        "default_flag": "moon_flag",
        "plugins": [],
        "engine": {"lights_per_object": 32, "renderable_lights": 64},
    },
}
ENGINE_AS_IT_IS = {"lights_per_object": 8, "renderable_lights": 32}
SONG = b"ID3 a song"
SONG_SHA = hashlib.sha256(SONG).hexdigest()
CATALOG = {"shapes": ["ball", "cube"], "moods": ["neutral", "happy"], "items": []}
PACK = b"pack bytes"
PACK_NAME = hashlib.sha256(PACK).hexdigest() + ".pck"


def write_assets(folder, body, flags):
    (folder / "flags").mkdir(exist_ok=True, parents=True)
    for flag in flags:
        (folder / "flags" / f"{flag}.png").write_bytes(png_bytes())
    manifest = {"version": 1, "packs": {body: {"kind": "data"}}, "catalog": CATALOG}
    (folder / "manifest.json").write_text(json.dumps(manifest))
    (folder / "manifest.sig").write_text(f"signature for {body}")


class ServersTest(ServerCase):
    SETTINGS = {"body": "earth", "observers": True}

    def prepare_files(self):
        (self.folders.web / "index.html").write_text("the game")
        (self.folders.config / directory.FILE).write_text(json.dumps([MAIN, FURTHER]))
        assets = self.folders.assets
        (assets / "blobs").mkdir()
        (assets / "blobs" / PACK_NAME).write_bytes(PACK)
        write_assets(assets, "earth", ["poland"])
        further = self.folders.for_world("second").assets
        write_assets(further, "moon", ["moon_flag", "crater"])
        (further / music.FILE).write_bytes(SONG)

    async def read(self, client, path, status=200):
        response = await client.get(path)
        self.assertEqual(response.status, status, path)
        return await response.read()

    async def listed(self, client):
        return (await self.get(client, "/api/servers"))["servers"]

    async def test_the_list_names_every_server(self):
        main, further = await self.listed(self.client())
        self.assertEqual([main["title"], further["title"]], ["First", "Second"])
        self.assertEqual([main["path"], further["path"]], ["", "/second"])
        self.assertEqual([main["music"], further["music"]], ["", SONG_SHA])
        self.assertEqual([main["description"], further["description"]], ["The main server", ""])
        self.assertNotIn("settings", further)

    async def test_the_list_says_what_each_server_asks_of_the_engine(self):
        main, further = await self.listed(self.client())
        self.assertEqual(main["engine"], ENGINE_AS_IT_IS)
        self.assertEqual(further["engine"], {"lights_per_object": 32, "renderable_lights": 64})

    async def test_status_carries_the_servers_own_title(self):
        client = self.client()
        self.assertEqual((await self.get(client, "/api/status"))["title"], "First")
        status = json.loads(await self.read(client, "/second/api/status"))
        self.assertEqual(status["title"], "Second")

    async def test_every_entrance_leads_to_the_one_page(self):
        client = self.client()
        for path in ("/", "/play", "/second/"):
            self.assertEqual(await self.read(client, path), b"the game", path)
        for path in ("/second/index.html", "/third/", "/third/api/status", "/third/ws"):
            await self.read(client, path, 404)

    async def test_only_the_server_with_a_song_serves_it(self):
        client = self.client()
        path = f"/assets/{music.FILE}"
        await self.read(client, path, 404)
        response = await client.get(f"/second{path}?v={SONG_SHA[:12]}")
        self.assertEqual(await response.read(), SONG)
        self.assertEqual(response.headers["Content-Type"], "audio/mpeg")
        self.assertIn("immutable", response.headers["Cache-Control"])

    async def test_servers_have_their_own_manifest_and_flags(self):
        client = self.client()
        await self._check_content(client, "", "earth", ["poland"], "crater")
        await self._check_content(client, "/second", "moon", ["crater", "moon_flag"], "poland")

    async def _check_content(self, client, prefix, body, flags, hidden):
        assets = prefix + "/assets"
        data = json.loads(await self.read(client, assets + "/manifest.json"))
        self.assertEqual(set(data["packs"]), {body})
        signature = await self.read(client, assets + "/manifest.sig")
        self.assertEqual(signature, f"signature for {body}".encode())
        data = json.loads(await self.read(client, prefix + "/api/flags"))
        self.assertEqual([row["id"] for row in data["flags"]], flags)
        await self.read(client, f"{assets}/flags/{flags[0]}.png")
        await self.read(client, f"{assets}/flags/{hidden}.png", 404)
        self.assertEqual(await self.read(client, f"{assets}/blobs/{PACK_NAME}"), PACK)

    async def test_sign_in_and_sign_out_are_shared(self):
        client, _ = await self.register("Visitor")
        me = await self.get(client, "/api/me")
        self.assertEqual(json.loads(await self.read(client, "/second/api/me")), me)
        credentials = {"name": "Visitor", "password": PASSWORD}
        duplicate = await self.client().post("/second/api/register", json=credentials)
        self.assertEqual(duplicate.status, 409)
        logged_out = await client.post("/second/api/logout", json={})
        self.assertEqual(logged_out.status, 200)
        await self.get(client, "/api/me", 401)
        logged_in = await client.post("/second/api/login", json=credentials)
        self.assertEqual(logged_in.status, 200)
        self.assertEqual(await self.get(client, "/api/me"), me)

    async def test_both_socket_routes_require_an_allowed_origin(self):
        client, _ = await self.register("Visitor")
        for path in ("/ws", "/observe", "/second/ws", "/second/observe"):
            with self.assertRaises(WSServerHandshakeError) as refused:
                await client.ws_connect(path, headers={"Origin": "https://elsewhere.test"})
            self.assertEqual(refused.exception.status, 403, path)
        with self.assertRaises(WSServerHandshakeError) as refused:
            await self.client().ws_connect("/second/ws")
        self.assertEqual(refused.exception.status, 401)

    async def test_world_membership_counts_and_chat_are_separate(self):
        here, _ = await self.join("Stays_here")
        client, _ = await self.register("Goes_there")
        self.assertEqual([row["online"] for row in await self.listed(client)], [1, 0])
        there = await self.connect(client, "/second/ws")
        self.assertEqual((await there.expect("welcome"))["players"], [])
        self.assertEqual([row["online"] for row in await self.listed(client)], [1, 1])
        await there.send("chat", text="only there")
        self.assertEqual((await there.expect("said"))["text"], "only there")
        self.assertFalse(await here.heard("said"))

    async def test_each_world_restores_its_own_look_and_position(self):
        client, _ = await self.register("Traveller")
        visits = (
            ("/ws", "earth", 639.494, "blank", "poland", 1.0),
            ("/second/ws", "moon", 1284.5, "moon_flag", "crater", -1.0),
        )
        saved = {}
        for visit in visits:
            saved[visit[0]] = await self._remember(client, visit)
        await self._restore(client, saved)

    async def _remember(self, client, visit):
        path, body, height, default, flag, yaw = visit
        wire = await self.connect(client, path)
        you = await self._welcome(wire, body)
        self.assertAlmostEqual(math.hypot(*you["p"]), height, places=5)
        self.assertEqual(you["look"]["flag"], default)
        position = list(you["p"])
        position[0] += yaw
        look = {**you["look"], "flag": flag, "mood": "happy"}
        await wire.send("look", look=look)
        self.assertEqual((await wire.expect("looked"))["look"], look)
        await wire.send("move", p=position, yaw=yaw, s=1)
        await wire.expect("moves")
        await wire.socket.close()
        return you["id"], position, yaw, look

    async def _welcome(self, wire, body):
        welcome = await wire.expect("welcome")
        self.assertEqual(welcome["body"], body)
        return welcome["you"]

    async def _restore(self, client, saved):
        for path, expected in saved.items():
            wire = await self.connect(client, path)
            you = (await wire.expect("welcome"))["you"]
            self.assertEqual((you["id"], you["p"], you["yaw"], you["look"]), expected)
            await wire.socket.close()

    async def test_a_new_password_ends_every_visit(self):
        client, codes = await self.register("Traveller")
        wires = [await self.connect(client, path) for path in ("/ws", "/second/ws")]
        for wire in wires:
            await wire.expect("welcome")
        body = {"name": "Traveller", "code": codes[0], "password": PASSWORD + "!"}
        await self.post(self.client(), "/api/recover", body)
        for wire in wires:
            self.assertTrue(await wire.is_closed())


class DirectoryTest(unittest.TestCase):
    """A list of servers that is unfit to use stops the start."""

    def load(self, rows):
        with tempfile.TemporaryDirectory() as temp:
            folders = temporary_folders(Path(temp))
            (folders.config / directory.FILE).write_text(json.dumps(rows))
            return directory.load(folders.config, config.load(folders.config))

    def test_a_server_changes_only_its_own_settings(self):
        (_, main), (_, further) = self.load([MAIN, FURTHER])
        self.assertEqual(further["body"], "moon")
        self.assertNotEqual(main["body"], "moon")
        self.assertEqual(main["origins"], further["origins"])

    def test_unfit_lists_are_refused(self):
        unfit = (
            [],
            {},
            [{"title": "No id"}],
            [{"id": "untitled"}],
            [{**MAIN, "id": "api"}],
            [{**MAIN, "id": "../up"}],
            [MAIN, MAIN],
            [{**MAIN, "settings": {"body": "moon"}}],
            [MAIN, {**FURTHER, "settings": {"port": 1}}],
        )
        for rows in unfit:
            with self.assertRaises(SystemExit, msg=rows):
                self.load(rows)


class EngineSettingsTest(unittest.TestCase):
    """What a server asks of the engine: two whole numbers, each within its range."""

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folders = temporary_folders(Path(temp.name))

    def settings_of(self, *rows):
        (self.folders.config / directory.FILE).write_text(json.dumps([MAIN, *rows]))
        return directory.load(self.folders.config, config.load(self.folders.config))

    def asking(self, engine):
        return {"id": "asking", "title": "Asking", "settings": {"engine": engine}}

    def start(self, *rows):
        self.settings_of(*rows)
        app = build(config.load(self.folders.config), self.folders)
        app[STATE].accounts.db.close()

    def test_a_server_that_asks_for_nothing_gets_the_engine_as_it_is(self):
        (_, main), (_, further) = self.settings_of({"id": "plain", "title": "Plain"})
        self.assertEqual(main["engine"], ENGINE_AS_IT_IS)
        self.assertEqual(further["engine"], ENGINE_AS_IT_IS)

    def test_what_one_server_asks_leaves_the_others_as_they_are(self):
        (_, main), (_, asking), (_, plain) = self.settings_of(
            self.asking({"lights_per_object": 32, "renderable_lights": 64}),
            {"id": "plain", "title": "Plain"},
        )
        self.assertEqual(asking["engine"], {"lights_per_object": 32, "renderable_lights": 64})
        self.assertEqual(main["engine"], ENGINE_AS_IT_IS)
        self.assertEqual(plain["engine"], ENGINE_AS_IT_IS)

    def test_one_of_the_two_may_be_asked_alone(self):
        _, (_, asking) = self.settings_of(self.asking({"renderable_lights": 64}))
        self.assertEqual(asking["engine"], {"lights_per_object": 8, "renderable_lights": 64})

    def test_the_ends_of_the_ranges_are_taken(self):
        self.start(self.asking({"lights_per_object": 8, "renderable_lights": 32}),
                   {**self.asking({"lights_per_object": 64, "renderable_lights": 128}),
                    "id": "most"})

    def test_anything_else_stops_the_start(self):
        unfit = (
            {"lights_per_object": 7},
            {"lights_per_object": 65},
            {"renderable_lights": 31},
            {"renderable_lights": 129},
            {"lights_per_object": 32.0},
            {"lights_per_object": "32"},
            {"lights_per_object": True},
            {"lights_per_object": None},
            {"lights_per_object": [32]},
            {"physics_ticks": 120},
            {"rendering/limits/opengl/max_lights_per_object": 32},
            [32, 64],
            32,
            None,
        )
        for engine in unfit:
            with self.assertRaises(SystemExit, msg=engine):
                self.start(self.asking(engine))

    def test_the_main_server_is_held_to_the_same_ranges(self):
        settings = config.load(self.folders.config)
        for engine in ({"lights_per_object": 65, "renderable_lights": 32},
                       {"lights_per_object": 8}, {}):
            settings["engine"] = engine
            with self.assertRaises(SystemExit, msg=engine):
                build(settings, self.folders)


if __name__ == "__main__":
    unittest.main()
