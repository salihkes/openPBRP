"""Tests the world over real sockets: joining, moving, talking, looks, commands and watchers."""

import asyncio
import json
import math
import time
import unittest
from unittest import mock

from aiohttp import WSServerHandshakeError

from server.net import sockets
from server.tests.support import PASSWORD, ServerCase, png_bytes
from server.world.seed import stored_seed
from server.world.world import OBSERVER_ID

CATALOG = {
    "shapes": {"ball": {}, "cube": {}},
    "moods": {"neutral": {}, "happy": {}},
    "items": {"hat": {}, "scarf": {}, "Bad Key": {}},
}
LOOK = {"flag": "poland", "shape": "cube", "mood": "happy", "items": ["hat"]}
RADIUS = 637.494
LINES = [f"line {index}" for index in range(40)]


def stall(link):
    """Makes a link's socket take frames and never finish sending them."""
    async def never_sends(_text):
        await asyncio.Event().wait()

    link.socket.send_str = never_sends


async def seconds_to_say_lines(world, speaker_id):
    """Broadcasts every line with a short pause after each, and returns how long that took."""
    started = time.monotonic()
    for line in LINES:
        world.broadcast("said", id=speaker_id, name="Slow_One", text=line)
        await asyncio.sleep(0.002)
    return time.monotonic() - started


def near(position, east=0.0, up=0.0):
    """A point a few metres from `position`."""
    length = math.hypot(*position)
    scale = (length + up) / length
    return [position[0] * scale + east, position[1] * scale, position[2] * scale]


class WorldCase(ServerCase):
    def prepare_files(self):
        manifest = {"version": 1, "packs": {}, "catalog": CATALOG}
        (self.folders.assets / "manifest.json").write_text(json.dumps(manifest))
        (self.folders.assets / "flags" / "poland.png").write_bytes(png_bytes())


class SessionTest(WorldCase):
    async def test_two_players_share_a_session(self):
        first, welcome = await self.join("First_One")
        you = welcome["you"]
        self.assertEqual(you["name"], "First_One")
        self.assertEqual(you["role"], "player")
        self.assertEqual(welcome["players"], [])
        self.assertEqual(welcome["body"], "earth")
        self.assertEqual(welcome["seed"], self.state.world.seed)
        self.assertEqual(welcome["catalog"], {"shapes": ["ball", "cube"],
                                              "moods": ["neutral", "happy"],
                                              "items": ["hat", "scarf"]})
        self.assertAlmostEqual(math.hypot(*you["p"]), RADIUS + 2.0, places=6)
        self.assertEqual(you["look"], {"flag": "blank", "shape": "ball", "mood": "neutral",
                                       "items": []})

        second, welcome = await self.join("Second_One")
        self.assertEqual([player["name"] for player in welcome["players"]], ["First_One"])
        joined = (await first.expect("join"))["player"]
        self.assertEqual(joined, welcome["you"])

        for step in (1.0, 2.0, 3.0):
            await second.send("move", p=near(joined["p"], east=step), yaw=1.5, s=3)
        rows = (await first.expect("moves"))["m"]
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0][0], joined["id"])
        self.assertAlmostEqual(rows[0][1], joined["p"][0] + 3.0, places=2)
        self.assertEqual(rows[0][4:], [1.5, 3])
        self.assertFalse(await first.heard("moves"))

        await second.send("chat", text="  hello \t there\n")
        for wire in (first, second):
            said = await wire.expect("said")
            self.assertEqual(said, {"t": "said", "id": joined["id"], "name": "Second_One",
                                    "text": "hello there"})

        await second.send("look", look=LOOK)
        for wire in (first, second):
            self.assertEqual((await wire.expect("looked"))["look"], LOOK)

        await second.socket.close()
        self.assertEqual((await first.expect("leave"))["id"], joined["id"])
        self.assertEqual(list(self.state.world.players), [you["id"]])

    async def test_seed_and_clock(self):
        _, welcome = await self.join("First_One")
        self.assertAlmostEqual(welcome["clock"], self.state.accounts.clock(), delta=5)
        self.assertEqual(stored_seed(self.state.accounts.db), welcome["seed"])

    async def test_ping_is_answered_with_the_clock(self):
        wire, _ = await self.join("First_One")
        await wire.send("ping", n=7)
        pong = await wire.expect("pong")
        self.assertEqual(pong["n"], 7)
        self.assertAlmostEqual(pong["clock"], self.state.accounts.clock(), delta=5)

    async def test_look_and_position_are_kept_between_visits(self):
        wire, welcome = await self.join("First_One")
        spot = near(welcome["you"]["p"], east=2.0)
        await wire.send("look", look=LOOK)
        await wire.expect("looked")
        await wire.send("move", p=spot, yaw=-1.0, s=1)
        await wire.expect("moves")
        await wire.socket.close()
        client = self.client()
        await self.post(client, "/api/login", {"name": "First_One", "password": PASSWORD})
        you = (await (await self.connect(client)).expect("welcome"))["you"]
        self.assertEqual(you["look"], LOOK)
        self.assertEqual(you["p"], spot)
        self.assertEqual(you["yaw"], -1.0)

    async def test_saved_look_that_is_no_longer_offered_falls_back(self):
        wire, _ = await self.join("First_One")
        await wire.send("look", look=LOOK)
        await wire.expect("looked")
        await wire.socket.close()
        (self.folders.assets / "flags" / "poland.png").unlink()
        self.rescan_flags()
        client = self.client()
        await self.post(client, "/api/login", {"name": "First_One", "password": PASSWORD})
        you = (await (await self.connect(client)).expect("welcome"))["you"]
        self.assertEqual(you["look"]["flag"], "blank")

    async def test_second_socket_replaces_the_first(self):
        client, _ = await self.register("First_One")
        other, _ = await self.join("Second_One")
        first = await self.connect(client)
        spot = near((await first.expect("welcome"))["you"]["p"], east=2.5)
        await other.expect("join")
        await first.send("move", p=spot, yaw=0.25, s=0)
        await first.expect("moves")
        second = await self.connect(client)
        self.assertEqual((await second.expect("welcome"))["you"]["p"], spot)
        notice = await first.expect("notice")
        self.assertEqual(notice["kind"], "kick")
        self.assertIn("somewhere else", notice["text"])
        self.assertTrue(await first.is_closed())
        await other.expect("leave")
        await other.expect("join")
        await asyncio.sleep(0.1)
        self.assertEqual(len(self.state.world.players), 2)
        await second.send("chat", text="still here")
        await other.expect("said")

    async def test_vanished_client_leaves(self):
        first, _ = await self.join("First_One")
        client, _ = await self.register("Second_One")
        welcome = await (await self.connect(client)).expect("welcome")
        await client.session.connector.close()
        self.assertEqual((await first.expect("leave"))["id"], welcome["you"]["id"])
        await asyncio.sleep(0.05)
        self.assertEqual(self.state.seats["players"].taken["127.0.0.1"], 1)

    async def test_banned_account_is_told_and_closed(self):
        client, _ = await self.register("First_One")
        account = self.state.accounts.by_name("First_One")
        self.state.moderation.ban(account["id"], 1, "rude")
        wire = await self.connect(self.holder("First_One"))
        notice = await wire.expect("notice")
        self.assertEqual((notice["kind"], notice["text"]), ("kick", "Banned: rude"))
        self.assertTrue(await wire.is_closed())
        self.assertEqual(self.state.world.players, {})

    async def test_ban_made_outside_the_game_reaches_an_online_player(self):
        wire, welcome = await self.join("First_One")
        self.state.moderation.ban(welcome["you"]["id"], None, "")
        self.state.world.refresh_accounts()
        self.assertEqual((await wire.expect("notice"))["text"], "Banned.")
        self.assertTrue(await wire.is_closed())


class ShutdownTest(WorldCase):
    SETTINGS = {"observers": True}

    async def test_everyone_is_told_when_the_server_stops(self):
        wire, welcome = await self.join("First_One")
        observer = await self.connect(self.client(), "/observe")
        await observer.expect("welcome")
        await wire.send("move", p=near(welcome["you"]["p"], east=1.5), yaw=0.5, s=0)
        await wire.expect("moves")
        self.state.world.close()
        notice = await wire.expect("notice")
        self.assertEqual((notice["kind"], notice["text"]), ("kick", "The server is restarting."))
        self.assertTrue(await wire.is_closed())
        self.assertTrue(await observer.is_closed())
        saved = json.loads(self.state.accounts.by_name("First_One")["position"])
        self.assertAlmostEqual(saved[0], welcome["you"]["p"][0] + 1.5)
        self.assertEqual(saved[3], 0.5)


class FrameTest(WorldCase):
    async def assert_closes(self, text):
        wire, _ = await self.join(f"Tester_{len(self.state.accounts.everyone())}")
        await wire.socket.send_str(text)
        self.assertTrue(await wire.is_closed(), text)

    async def test_bad_frames_close_the_socket(self):
        for text in (
            "not json",
            '{"t":"nothing"}',
            '{"t":"said","id":1,"name":"abc","text":"x"}',
            '{"t":"chat","text":""}',
            '{"t":"chat","text":"hi","extra":1}',
            '{"t":"move","p":[0,0],"yaw":0,"s":0}',
            '{"t":"move","p":[NaN,0,0],"yaw":0,"s":0}',
            '{"t":"move","p":[1e999,0,0],"yaw":0,"s":0}',
            '{"t":"move","p":[0,0,0],"yaw":9,"s":0}',
            '{"t":"look","look":{"flag":"blank","shape":"ball","mood":"neutral"}}',
            '{"t":"ping","n":-1}',
            '{"t":"chat","text":"' + "x" * 221 + '"}',
            '{"t":"chat","text":"hi"' + " " * 4096 + "}",
        ):
            await self.assert_closes(text)
        self.assertEqual(self.state.world.players, {})

    async def test_flood_of_frames_closes_the_socket(self):
        wire, _ = await self.join("First_One")
        for index in range(sockets.FLOOD_FRAMES + 1):
            await wire.send("ping", n=index)
        self.assertTrue(await wire.is_closed())
        self.assertEqual(self.state.world.players, {})

    async def test_silent_socket_is_closed(self):
        with mock.patch.object(sockets, "IDLE_SECONDS", 0.2):
            wire, _ = await self.join("First_One")
            self.assertTrue(await wire.is_closed())
        self.assertEqual(self.state.world.players, {})

    async def test_binary_frame_closes_the_socket(self):
        wire, _ = await self.join("First_One")
        await wire.socket.send_bytes(b'{"t":"ping","n":1}')
        self.assertTrue(await wire.is_closed())


class MoveTest(WorldCase):
    async def test_too_fast_a_move_is_sent_back(self):
        wire, welcome = await self.join("First_One")
        start = welcome["you"]["p"]
        await wire.send("move", p=near(start, east=100.0), yaw=0, s=0)
        back = await wire.expect("teleport")
        self.assertEqual(back["p"], start)
        self.assertFalse(await wire.heard("moves"))
        await wire.send("move", p=near(start, east=3.0), yaw=0, s=0)
        self.assertEqual(len((await wire.expect("moves"))["m"]), 1)

    async def test_a_refused_move_returns_to_the_last_accepted_place(self):
        wire, welcome = await self.join("First_One")
        start = welcome["you"]["p"]
        await wire.send("move", p=near(start, east=5.0), yaw=0, s=0)
        await wire.expect("moves")
        await wire.send("move", p=near(start, east=15.0), yaw=0, s=0)
        back = await wire.expect("teleport")
        self.assertAlmostEqual(back["p"][0], start[0] + 5.0)

    async def test_leaving_the_body_is_sent_back(self):
        wire, welcome = await self.join("First_One")
        start = welcome["you"]["p"]
        player = self.state.world.players[welcome["you"]["id"]]
        for up in (405.0, -155.0):
            player.jump(tuple(near(start, up=up * 0.99)), 0.0, self.state.world.clock())
            await wire.send("move", p=near(start, up=up), yaw=0, s=0)
            back = await wire.expect("teleport")
            self.assertAlmostEqual(math.hypot(*back["p"]), RADIUS + 2.0 + up * 0.99, places=4)

    async def test_moves_beyond_the_rate_are_dropped(self):
        wire, welcome = await self.join("First_One")
        watcher, _ = await self.join("Second_One")
        start = welcome["you"]["p"]
        burst = self.rules.limits["moves_per_second"] * 2
        for index in range(burst + 5):
            await wire.send("move", p=near(start, east=index * 0.01), yaw=0, s=0)
        await wire.send("ping", n=1)
        await wire.expect("pong")
        player = self.state.world.players[welcome["you"]["id"]]
        self.assertAlmostEqual(player.position[0], start[0] + (burst - 1) * 0.01)
        self.assertEqual(len(self.state.world.players), 2)


class ChatTest(WorldCase):
    async def test_chat_is_rate_limited(self):
        speaker, _ = await self.join("First_One")
        listener, _ = await self.join("Second_One")
        limit = self.rules.limits["chat_per_10_seconds"]
        for index in range(limit + 3):
            await speaker.send("chat", text=f"line {index}")
        heard = []
        while await listener.heard("said"):
            heard.append(1)
        self.assertEqual(len(heard), limit)
        notice = await speaker.expect("notice")
        self.assertEqual(notice["kind"], "warn")
        self.assertEqual(len(self.state.world.players), 2)

    async def test_text_that_cleans_to_nothing_is_ignored(self):
        speaker, _ = await self.join("First_One")
        await speaker.send("chat", text="\x00 \x07")
        self.assertFalse(await speaker.heard("said"))

    async def test_chat_is_not_filtered(self):
        speaker, _ = await self.join("First_One")
        text = "<script>alert(1)</script> [b]bold[/b] damn"
        await speaker.send("chat", text=text)
        self.assertEqual((await speaker.expect("said"))["text"], text)


class LookTest(WorldCase):
    async def test_unknown_keys_are_refused(self):
        wire, _ = await self.join("First_One")
        watcher, _ = await self.join("Second_One")
        for change in ({"flag": "atlantis"}, {"shape": "pyramid"}, {"mood": "furious"},
                       {"items": ["crown"]}, {"items": ["hat", "hat"]}):
            await wire.send("look", look={**LOOK, **change})
            self.assertEqual((await wire.expect("notice"))["kind"], "warn")
        self.assertFalse(await watcher.heard("looked"))

    async def test_looks_are_rate_limited(self):
        wire, _ = await self.join("First_One")
        limit = self.rules.limits["looks_per_10_seconds"]
        for _ in range(limit + 1):
            await wire.send("look", look=LOOK)
        for _ in range(limit):
            await wire.expect("looked")
        self.assertEqual((await wire.expect("notice"))["kind"], "warn")
        self.assertFalse(await wire.heard("looked"))


class CommandTest(WorldCase):
    async def test_everyone_has_help_players_and_home(self):
        wire, welcome = await self.join("First_One")
        watcher, _ = await self.join("Second_One")
        self.assertEqual(await self.command(wire, "/help"), "Commands: /help, /players, /home")
        self.assertEqual(await self.command(wire, "/players"), "2 online: First_One, Second_One")
        start = welcome["you"]["p"]
        await wire.send("move", p=near(start, east=5.0), yaw=1.0, s=0)
        await wire.send("chat", text="/home")
        home = (await wire.expect("teleport"))["p"]
        world = self.state.world
        self.assertLessEqual(math.dist(home, world.spawn.point), world.spawn.scatter + 0.01)
        self.assertAlmostEqual(math.hypot(*home), math.hypot(*world.spawn.point), places=6)
        self.assertFalse(await watcher.heard("said"))

    async def test_players_cannot_moderate(self):
        wire, _ = await self.join("First_One")
        victim, _ = await self.join("Second_One")
        for text in ("/kick Second_One", "/ban Second_One", "/mute Second_One",
                     "/announce hello", "/tp Second_One", "/unban Second_One", "/nothing"):
            self.assertEqual(await self.command(wire, text), "Unknown command. Try /help.")
        self.assertEqual(len(self.state.world.players), 2)
        self.assertEqual(self.state.moderation.log(10), [])
        self.assertFalse(await victim.heard("notice"))

    async def test_mod_kicks_with_a_reason(self):
        mod, _ = await self.join("Mod_One", "mod")
        victim, _ = await self.join("Second_One")
        self.assertEqual(await self.command(mod, "/kick second_one being rude"),
                         "Kicked Second_One.")
        notice = await victim.expect("notice")
        self.assertEqual((notice["kind"], notice["text"]), ("kick", "Kicked: being rude"))
        self.assertTrue(await victim.is_closed())
        entry = self.state.moderation.log(1)[0]
        self.assertEqual((entry["actor"], entry["action"], entry["target"], entry["detail"]),
                         ("Mod_One", "kick", "Second_One", "being rude"))
        self.assertEqual(await self.command(mod, "/kick Nobody"), "Nobody online has that name.")
        self.assertEqual(await self.command(mod, "/kick"), "Usage: /kick name [reason]")

    async def test_mute_and_unmute(self):
        mod, _ = await self.join("Mod_One", "mod")
        victim, _ = await self.join("Second_One")
        self.assertEqual(await self.command(mod, "/mute Second_One 5"),
                         "Muted Second_One for 5 minutes.")
        await victim.send("chat", text="can anyone hear me")
        self.assertEqual(await self.notice(victim), "You are muted.")
        self.assertFalse(await mod.heard("said"))
        self.assertEqual(await self.command(victim, "/players"), "2 online: Mod_One, Second_One")
        self.assertEqual(await self.command(mod, "/unmute Second_One"), "Unmuted Second_One.")
        await victim.send("chat", text="now you can")
        self.assertEqual((await mod.expect("said"))["text"], "now you can")
        self.assertEqual(await self.command(mod, "/mute Second_One soon"),
                         "Usage: /mute name [minutes]")

    async def test_a_muted_or_banned_mod_is_not_released_by_a_mod(self):
        mod, _ = await self.join("Mod_One", "mod")
        await self.join("Mod_Two", "mod")
        own, peer = (self.state.accounts.by_name(name) for name in ("Mod_One", "Mod_Two"))
        self.state.accounts.set_muted_until(own["id"], time.time() + 600)
        self.state.moderation.ban(peer["id"], None, "by an admin")
        refusals = {
            "/unmute Mod_One": "You may not do that to Mod_One.",
            "/unban Mod_Two": "You may not do that to Mod_Two.",
            "/unmute Nobody": "No account has that name.",
            "/unban": "Usage: /unban name",
        }
        for command, answer in refusals.items():
            self.assertEqual(await self.command(mod, command), answer)
        self.assertIsNotNone(self.state.moderation.ban_of(peer["id"]))

    async def test_mute_outlasts_a_reconnect(self):
        mod, _ = await self.join("Mod_One", "mod")
        client, _ = await self.register("Second_One")
        self.assertEqual(await self.command(mod, "/mute Second_One"),
                         "Muted Second_One for 10 minutes.")
        victim = await self.connect(client)
        await victim.expect("welcome")
        await victim.send("chat", text="hello")
        self.assertEqual(await self.notice(victim), "You are muted.")

    async def test_ban_and_unban(self):
        mod, _ = await self.join("Mod_One", "mod")
        client, _ = await self.register("Second_One")
        victim = await self.connect(client)
        await victim.expect("welcome")
        self.assertEqual(await self.command(mod, "/ban Second_One 2 spamming a lot"),
                         "Banned Second_One for 2 hours.")
        notice = await victim.expect("notice")
        self.assertEqual((notice["kind"], notice["text"]), ("kick", "Banned: spamming a lot"))
        self.assertTrue(await victim.is_closed())
        await self.get(client, "/api/me", 401)
        sign_in = {"name": "Second_One", "password": PASSWORD}
        await self.post(self.client(), "/api/login", sign_in, 403)
        self.assertEqual(await self.command(mod, "/unban Second_One"), "Unbanned Second_One.")
        self.assertEqual(await self.command(mod, "/unban Second_One"),
                         "Second_One is not banned.")
        await self.post(self.client(), "/api/login", sign_in)
        self.assertEqual(await self.command(mod, "/ban Second_One no hours given"),
                         "Banned Second_One forever.")
        ban = self.state.moderation.ban_of(self.state.accounts.by_name("Second_One")["id"])
        self.assertIsNone(ban["until"])
        self.assertEqual(ban["reason"], "no hours given")
        actions = [entry["action"] for entry in self.state.moderation.log(10)]
        self.assertEqual(actions, ["ban", "unban", "ban"])

    async def test_rank_protects_equals_and_betters(self):
        mod, _ = await self.join("Mod_One", "mod")
        other, _ = await self.join("Mod_Two", "mod")
        admin, _ = await self.join("Admin_One", "admin")
        for text in ("/kick Mod_Two", "/ban Admin_One", "/mute Admin_One", "/ban Mod_One"):
            target = text.split()[1]
            self.assertEqual(await self.command(mod, text), f"You may not do that to {target}.")
        self.assertEqual(await self.command(admin, "/kick Mod_Two"), "Kicked Mod_Two.")
        self.assertTrue(await other.is_closed())
        self.assertEqual(await self.command(admin, "/ban Nobody"), "No account has that name.")

    async def test_tp_and_announce(self):
        mod, _ = await self.join("Mod_One", "mod")
        other, welcome = await self.join("Second_One")
        spot = near(welcome["you"]["p"], east=6.0)
        await other.send("move", p=spot, yaw=2.0, s=0)
        await mod.expect("moves")
        await mod.send("chat", text="/tp Second_One")
        self.assertEqual((await mod.expect("teleport"))["p"], spot)
        self.assertEqual(await self.notice(mod), "You are with Second_One.")
        self.assertEqual(await self.command(mod, "/announce the server restarts soon"),
                         "Announcement: the server restarts soon")
        self.assertEqual(await self.notice(mod), "Announced.")
        notice = await other.expect("notice")
        self.assertEqual((notice["kind"], notice["text"]),
                         ("info", "Announcement: the server restarts soon"))
        actions = [entry["action"] for entry in self.state.moderation.log(10)]
        self.assertEqual(actions, ["announce", "tp"])
        self.assertIn("/announce text", await self.command(mod, "/help"))

    async def test_role_set_outside_the_game_reaches_an_online_player(self):
        wire, welcome = await self.join("First_One")
        self.state.accounts.set_role(welcome["you"]["id"], "mod")
        self.state.world.refresh_accounts()
        self.assertEqual(await self.command(wire, "/announce hi"), "Announcement: hi")


class ObserverTest(WorldCase):
    SETTINGS = {"observers": True}

    async def test_observer_sees_the_stream_and_stays_invisible(self):
        first, welcome = await self.join("First_One")
        observer = await self.connect(self.client(), "/observe")
        seen = await observer.expect("welcome")
        self.assertEqual(seen["you"]["id"], OBSERVER_ID)
        self.assertEqual([player["name"] for player in seen["players"]], ["First_One"])
        self.assertFalse(await first.heard("join"))
        self.assertEqual((await self.get(self.client(), "/api/status"))["online"], 1)
        self.assertEqual(await self.command(first, "/players"), "1 online: First_One")

        second, joined = await self.join("Second_One")
        self.assertEqual(len(joined["players"]), 1)
        self.assertEqual((await observer.expect("join"))["player"]["name"], "Second_One")
        await second.send("move", p=near(joined["you"]["p"], east=1.0), yaw=0, s=0)
        self.assertEqual((await observer.expect("moves"))["m"][0][0], joined["you"]["id"])
        await second.send("chat", text="hello")
        self.assertEqual((await observer.expect("said"))["text"], "hello")
        await second.send("look", look=LOOK)
        self.assertEqual((await observer.expect("looked"))["look"], LOOK)
        await second.send("chat", text="/home")
        await second.socket.close()
        self.assertEqual((await observer.expect("leave"))["id"], joined["you"]["id"])

    async def test_observer_gets_no_notices(self):
        mod, _ = await self.join("Mod_One", "mod")
        observer = await self.connect(self.client(), "/observe")
        await observer.expect("welcome")
        await mod.send("chat", text="/announce for players only")
        await mod.expect("notice")
        self.assertFalse(await observer.heard("notice"))

    async def test_anything_an_observer_sends_closes_it(self):
        await self.join("First_One")
        for text in ('{"t":"chat","text":"hi"}', '{"t":"ping","n":1}', "x"):
            observer = await self.connect(self.client(), "/observe")
            await observer.expect("welcome")
            await observer.socket.send_str(text)
            self.assertTrue(await observer.is_closed(), text)
        await asyncio.sleep(0.05)
        self.assertEqual(self.state.world.observers, set())

    async def test_observer_name_cannot_be_registered(self):
        body = {"name": "Observer", "password": PASSWORD}
        await self.post(self.client(), "/api/register", body, 409)


class ObserversOffTest(WorldCase):
    async def test_watching_is_off_unless_the_owner_turns_it_on(self):
        self.assertIs(self.state.config["observers"], False)
        self.assertEqual((await self.client().get("/observe")).status, 404)
        with self.assertRaises(WSServerHandshakeError) as refused:
            await self.client().ws_connect("/observe")
        self.assertEqual(refused.exception.status, 404)
        self.assertEqual(self.state.world.observers, set())


class CapacityTest(WorldCase):
    SETTINGS = {"capacity": 2, "sockets_per_ip": 3, "observers": True, "max_observers": 2,
                "observers_per_ip": 1}

    async def refusal(self, client, path="/ws"):
        wire = await self.connect(client, path)
        notice = await wire.expect("notice")
        self.assertEqual(notice["kind"], "kick")
        self.assertTrue(await wire.is_closed())
        return notice["text"]

    async def test_world_capacity(self):
        await self.join("First_One")
        client, _ = await self.register("Second_One")
        await (await self.connect(client)).expect("welcome")
        late, _ = await self.register("Third_One")
        self.assertEqual(await self.refusal(late), "The server is full.")
        await (await self.connect(client)).expect("welcome")
        self.assertEqual(len(self.state.world.players), 2)

    async def test_observer_caps(self):
        here = {"X-Forwarded-For": "203.0.113.5"}
        await (await self.connect(self.client(**here), "/observe")).expect("welcome")
        text = await self.refusal(self.client(**here), "/observe")
        self.assertEqual(text, "Too many connections from your address.")
        there = {"X-Forwarded-For": "203.0.113.6"}
        await (await self.connect(self.client(**there), "/observe")).expect("welcome")
        elsewhere = {"X-Forwarded-For": "203.0.113.7"}
        self.assertEqual(await self.refusal(self.client(**elsewhere), "/observe"),
                         "The gallery is full.")


class SocketsPerAddressTest(WorldCase):
    SETTINGS = {"sockets_per_ip": 1}

    async def test_sockets_per_address(self):
        await self.join("First_One")
        client, _ = await self.register("Second_One")
        wire = await self.connect(client)
        self.assertEqual((await wire.expect("notice"))["text"],
                         "Too many connections from your address.")
        self.assertTrue(await wire.is_closed())
        self.assertEqual(len(self.state.world.players), 1)


class SlowClientTest(WorldCase):
    SETTINGS = {"send_queue": 8}

    async def test_stalled_client_is_dropped_and_blocks_nobody(self):
        slow, welcome = await self.join("Slow_One")
        fast, _ = await self.join("Fast_One")
        world, slow_id = self.state.world, welcome["you"]["id"]
        stall(world.players[slow_id].link)
        self.assertLess(await seconds_to_say_lines(world, slow_id), 1.0)
        frames = [await fast.read() for _ in range(len(LINES) + 1)]
        self.assertEqual([frame["text"] for frame in frames if frame["t"] == "said"], LINES)
        self.assertIn({"t": "leave", "id": slow_id}, frames)
        self.assertEqual([player.name for player in world.players.values()], ["Fast_One"])
        self.assertTrue(await slow.is_closed())


if __name__ == "__main__":
    unittest.main()
