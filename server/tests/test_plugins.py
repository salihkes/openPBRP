"""Tests the plugin host with the example plugins in tests/plugins and broken ones made here."""

import asyncio
import dataclasses
import json
import sqlite3
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from aiohttp.test_utils import TestClient

from server.accounts import session
from server.accounts.database import FILE_NAME
from server.accounts.roles import ROLES, rank
from server.core import config
from server.core.state import STATE
from server.main import build
from server.tests.support import CHEAP_HASH, ORIGIN, PlainServer, ServerCase, temporary_folders
from server.world import plugins as plugin_hub
from server.world.plugin_host import PluginError

SOURCE = Path(__file__).parent / "plugins"
NOTES = "/api/plugin/echo/notes"
GOOD_MESSAGES = {"client": {"poke": {"fields": {}}}, "server": {"poked": {"fields": {}}}}
GOOD_CODE = """
def create(host):
    return Plugin()

class Plugin:
    pass
"""


def code_with(body):
    """A plugin whose created object has the given members."""
    return f"def create(host):\n    return Plugin()\n\nclass Plugin:\n{body}"


def write_plugin(folder, plugin_id, code=GOOD_CODE, messages=GOOD_MESSAGES):
    package = folder / plugin_id
    package.mkdir(parents=True)
    if code is not None:
        (package / "__init__.py").write_text(code)
    if messages is not None:
        text = messages if isinstance(messages, str) else json.dumps(messages)
        (package / "messages.json").write_text(text)


class PluginCase(ServerCase):
    SETTINGS = {"plugins": ["echo", "faulty"]}
    PLUGINS = SOURCE
    PACKS = {"echo": {"kind": "code"}, "faulty": {"kind": "data"}, "other": {"kind": "code"}}

    def prepare_files(self):
        if self.PACKS is not None:
            manifest = {"version": 1, "packs": self.PACKS, "catalog": {}}
            (self.folders.assets / "manifest.json").write_text(json.dumps(manifest))

    @property
    def echo(self):
        return self.state.plugins.loaded["echo"]

    async def tell(self, wire, name, plugin_id="echo", **data):
        await wire.send("plugin", id=plugin_id, name=name, data=data)

    async def told(self, wire, name):
        """The data of the next plugin message with this name; each one must fit its own spec."""
        while True:
            frame = await wire.expect("plugin")
            spec = self.state.plugins.loaded[frame["id"]].spec
            spec.checker.check_fields(spec.server[frame["name"]], frame["data"])
            if frame["name"] == name:
                return frame["data"]


class MessageTest(PluginCase):
    SETTINGS = {**PluginCase.SETTINGS, "observers": True}

    async def test_join_message_and_leave_reach_the_plugin_in_order(self):
        first, welcome = await self.join("First_One")
        self.assertEqual(await self.told(first, "hello"), {"present": ["First_One"]})
        second, _ = await self.join("Second_One")
        self.assertEqual((await self.told(second, "hello"))["present"], ["First_One", "Second_One"])
        for index in range(5):
            await self.tell(first, "say", text=f"line {index}")
        for index in range(5):
            said = await self.told(first, "said")
            self.assertEqual(said, {"by": "First_One", "text": f"line {index}"})
        await second.socket.close()
        self.assertEqual(await self.told(first, "left"), {"name": "Second_One"})
        self.assertEqual(self.echo.hooks.events, [
            "start", "join First_One", "join Second_One", "leave Second_One"])
        self.assertEqual(welcome["plugins"], ["echo"])

    async def test_welcome_comes_before_the_join_hook(self):
        client, _ = await self.register("First_One")
        wire = await self.connect(client)
        self.assertEqual((await wire.read())["t"], "welcome")
        frame = await wire.read()
        self.assertEqual((frame["t"], frame["name"]), ("plugin", "hello"))

    async def test_broadcast_reaches_players_and_may_skip_one(self):
        first, _ = await self.join("First_One")
        second, _ = await self.join("Second_One")
        await self.tell(first, "shout", text="to all", to_me_too=True)
        for wire in (first, second):
            self.assertEqual(await self.told(wire, "said"), {"by": "First_One", "text": "to all"})
        await self.tell(first, "shout", text="to others", to_me_too=False)
        self.assertEqual((await self.told(second, "said"))["text"], "to others")
        await self.tell(first, "say", text="marker")
        self.assertEqual((await self.told(first, "said"))["text"], "marker")

    async def test_plugin_sees_players_read_only(self):
        wire, welcome = await self.join("First_One", "builder")
        await self.tell(wire, "where")
        spot = await self.told(wire, "spot")
        self.assertEqual(spot, {"p": welcome["you"]["p"], "role": "builder", "builder": True})
        view = self.echo.host.players()[0]
        self.assertEqual((view.id, view.name), (welcome["you"]["id"], "First_One"))
        for member in ("id", "name", "role", "position", "link"):
            with self.assertRaises(AttributeError):
                setattr(view, member, "changed")

    async def test_observers_get_no_plugin_messages(self):
        observer = await self.connect(self.client(), "/observe")
        self.assertEqual((await observer.expect("welcome"))["plugins"], ["echo"])
        wire, _ = await self.join("First_One")
        await self.tell(wire, "shout", text="players only", to_me_too=True)
        await self.told(wire, "said")
        self.assertEqual(self.echo.host.players()[0].name, "First_One")
        self.assertEqual(len(self.echo.host.players()), 1)
        self.assertFalse(await observer.heard("plugin"))

    async def test_message_after_leaving_goes_nowhere(self):
        first, _ = await self.join("First_One")
        second, _ = await self.join("Second_One")
        gone = self.echo.host.players()[1]
        await second.socket.close()
        await self.told(first, "left")
        await self.echo.host.send(gone, "said", {"by": "First_One", "text": "too late"})
        self.assertFalse(await first.heard("plugin"))


class InboundTest(PluginCase):
    async def closes(self, frame):
        wire, _ = await self.join(f"Tester_{len(self.state.accounts.everyone())}")
        await wire.socket.send_str(json.dumps(frame))
        self.assertTrue(await wire.is_closed(), frame)

    async def test_frames_that_fit_no_plugin_message_close_the_socket(self):
        fine = {"t": "plugin", "id": "echo", "name": "say", "data": {"text": "x"}}
        for change in (
            {"id": "nothing"},
            {"id": "other"},
            {"id": "Echo"},
            {"name": "nothing"},
            {"name": "said", "data": {"by": "First_One", "text": "x"}},
            {"data": {"text": ""}},
            {"data": {"text": 5}},
            {"data": {"text": "x", "more": 1}},
            {"data": {}},
            {"data": []},
            {"data": {"text": "x" * 65}},
            {"extra": 1},
        ):
            await self.closes({**fine, **change})
        await self.closes({"t": "plugin", "id": "echo", "name": "say"})
        self.assertEqual(self.state.world.players, {})

    async def test_frame_larger_than_the_inbound_limit_closes_the_socket(self):
        wire, _ = await self.join("First_One")
        padded = json.dumps({"t": "plugin", "id": "echo", "name": "say", "data": {"text": "x"}})
        await wire.socket.send_str(padded + " " * self.rules.limits["frame_bytes"])
        self.assertTrue(await wire.is_closed())

    async def test_messages_beyond_the_rate_are_dropped(self):
        wire, _ = await self.join("First_One")
        await self.told(wire, "hello")
        allowed = self.rules.limits["plugin_messages_per_second"] * 2
        for index in range(allowed + 15):
            await self.tell(wire, "say", text=f"line {index}")
        heard = [(await self.told(wire, "said"))["text"] for _ in range(allowed)]
        self.assertEqual(heard, [f"line {index}" for index in range(allowed)])
        self.assertFalse(await wire.heard("plugin"))
        self.assertEqual(len(self.state.world.players), 1)

    async def test_plugin_too_far_behind_loses_messages_not_the_server(self):
        wire, _ = await self.join("First_One")
        await self.told(wire, "hello")
        logged = self.assertLogs("plugin.echo", level="ERROR")
        with mock.patch.object(plugin_hub, "BACKLOG", 0), logged as logs:
            for _ in range(3):
                await self.tell(wire, "say", text="lost")
            await wire.send("ping", n=1)
            await wire.expect("pong")
        self.assertEqual(len(logs.records), 1)
        await self.tell(wire, "say", text="kept")
        self.assertEqual((await self.told(wire, "said"))["text"], "kept")


class OutboundTest(PluginCase):
    async def test_host_refuses_data_that_breaks_the_plugins_own_spec(self):
        wire, _ = await self.join("First_One")
        host = self.echo.host
        view = host.players()[0]
        for name, data in (
            ("said", {"by": "First_One", "text": 5}),
            ("said", {"by": "First_One"}),
            ("said", {"by": "First_One", "text": "x", "more": 1}),
            ("said", {"by": "no", "text": "x"}),
            ("said", ["First_One", "x"]),
            ("nothing", {}),
            ("say", {"text": "x"}),
            ("blob", {"data": {"deep": [1, {"x": float("nan")}]}}),
            ("blob", {"data": {"x": float("inf")}}),
            ("blob", {"data": {"x": object()}}),
            ("blob", {"data": {1: "x"}}),
        ):
            with self.assertRaises(PluginError, msg=f"{name} {data!r}"):
                await host.send(view, name, data)
            with self.assertRaises(PluginError, msg=f"{name} {data!r}"):
                await host.broadcast(name, data)
        await self.told(wire, "hello")
        self.assertFalse(await wire.heard("plugin"))

    async def test_host_refuses_frames_over_the_plugin_limit(self):
        wire, _ = await self.join("First_One")
        host = self.echo.host
        limit = self.rules.limits["plugin_frame_bytes"]
        overhead = len(json.dumps({"t": "plugin", "id": "echo", "name": "blob",
                                   "data": {"data": {"filler": ""}}}, separators=(",", ":")))
        fits = {"data": {"filler": "x" * (limit - overhead)}}
        await host.broadcast("blob", fits)
        self.assertEqual(await self.told(wire, "blob"), fits)
        with self.assertRaises(PluginError):
            await host.broadcast("blob", {"data": {"filler": "x" * (limit - overhead + 1)}})
        with self.assertRaises(PluginError):
            await host.broadcast("blob", {"data": {"filler": "é" * (limit // 2)}})

    async def test_plugin_is_told_when_it_misuses_the_host(self):
        wire, _ = await self.join("First_One")
        for how in ("wrong_type", "extra_field", "unknown_name", "client_name", "not_finite",
                    "too_large"):
            await self.tell(wire, "misuse", how=how)
            self.assertEqual((await self.told(wire, "said"))["text"], "PluginError", how)

    async def test_host_services(self):
        host = self.echo.host
        self.assertEqual(host.id, "echo")
        self.assertEqual(host.radius, self.state.config["radius"])
        self.assertEqual(host.folder, self.folders.data / "plugins" / "echo")
        self.assertEqual((host.folder / "started").read_text(), "echo")
        self.assertEqual(host.log.name, "plugin.echo")
        await self.join("First_One", "builder")
        view = host.players()[0]
        self.assertEqual([host.allows(view, role) for role in ROLES], [True, True, False, False])
        with self.assertRaises(PluginError):
            host.allows(view, "bulider")
        host.audit("First_One", "placed", {"blocks": 3})
        entry = self.state.moderation.log(1)[0]
        self.assertEqual((entry["actor"], entry["action"], entry["detail"]),
                         ("First_One", "echo.placed", "{'blocks': 3}"))


class IsolationTest(PluginCase):
    async def test_failing_hooks_disturb_nobody(self):
        with self.assertLogs("plugin.faulty", level="ERROR") as faulty:
            first, _ = await self.join("First_One")
            self.assertEqual(await self.told(first, "hello"), {"present": ["First_One"]})
            await self.tell(first, "poke", "faulty")
            await self.tell(first, "say", text="still here")
            self.assertEqual((await self.told(first, "said"))["text"], "still here")
        self.assertEqual([record.getMessage() for record in faulty.records],
                         ["on_join failed", "on_message failed"])
        self.assertIn("deliberate failure", faulty.output[0] + str(faulty.records[0].exc_info))
        with self.assertLogs("plugin.echo", level="ERROR") as echo:
            await self.tell(first, "fail")
            await self.tell(first, "say", text="after the failure")
            self.assertEqual((await self.told(first, "said"))["text"], "after the failure")
        self.assertEqual(echo.records[0].getMessage(), "on_message failed")
        await first.send("chat", text="core still works")
        self.assertEqual((await first.expect("said"))["text"], "core still works")
        self.assertEqual(len(self.state.world.players), 1)

    async def test_plugins_stop_before_the_database_closes(self):
        await self.join("First_One")
        folder = self.echo.host.folder
        events = self.echo.hooks.events
        with self.assertLogs("plugin.faulty", level="ERROR") as faulty:
            await self.server.close()
        self.assertEqual(faulty.records[-1].getMessage(), "stop failed")
        self.assertEqual(events, ["start", "join First_One", "leave First_One", "stop"])
        self.assertEqual((folder / "stopped").read_text(), "echo")
        db = sqlite3.connect(self.folders.data / FILE_NAME)
        self.addCleanup(db.close)
        rows = db.execute("SELECT actor, action, detail FROM audit").fetchall()
        self.assertEqual(rows, [("echo", "echo.stop", "0 present")])


class CommandTest(PluginCase):
    async def test_plugin_commands_answer_as_notices(self):
        wire, _ = await self.join("First_One")
        self.assertEqual(await self.command(wire, "/echo  hello there "), "hello there")
        self.assertEqual(await self.command(wire, "/ECHO again"), "again")
        self.assertEqual(await self.command(wire, "/echo"), "Usage: /echo text")
        self.assertFalse(await wire.heard("said"))

    async def test_help_lists_what_the_caller_may_use(self):
        player, _ = await self.join("First_One")
        builder, _ = await self.join("Builder_One", "builder")
        mod, _ = await self.join("Mod_One", "mod")
        self.assertEqual(await self.command(player, "/help"),
                         "Commands: /help, /players, /home, /echo text, /boom")
        self.assertEqual(await self.command(builder, "/help"),
                         "Commands: /help, /players, /home, /echo text, /stamp note, /boom")
        listed = await self.command(mod, "/help")
        self.assertIn("/kick name [reason]", listed)
        self.assertIn("/stamp note", listed)

    async def test_command_needs_its_role(self):
        player, _ = await self.join("First_One")
        builder, _ = await self.join("Builder_One", "builder")
        self.assertEqual(await self.command(player, "/stamp secretly"),
                         "Unknown command. Try /help.")
        self.assertEqual(self.state.moderation.log(5), [])
        self.assertEqual(await self.command(builder, "/stamp a note"), "Stamped.")
        entry = self.state.moderation.log(1)[0]
        self.assertEqual((entry["actor"], entry["action"], entry["detail"]),
                         ("Builder_One", "echo.stamp", "a note"))

    async def test_failing_command_is_logged_and_the_caller_told(self):
        wire, _ = await self.join("First_One")
        with self.assertLogs("plugin.echo", level="ERROR") as logs:
            notice = await self.command(wire, "/boom")
        self.assertEqual(notice, "That command failed.")
        self.assertEqual(logs.records[0].getMessage(), "command failed")
        self.assertEqual(await self.command(wire, "/echo fine"), "fine")

    async def test_commands_cannot_be_taken_twice(self):
        host = self.echo.host

        async def handler(_player, _arguments):
            return "x"

        def plain(_player, _arguments):
            return "x"

        for name, role, action, usage in (
            ("kick", "player", handler, "/kick"),
            ("help", "player", handler, "/help"),
            ("echo", "player", handler, "/echo"),
            ("Bad Name", "player", handler, "/bad"),
            ("fresh", "wizard", handler, "/fresh"),
            ("fresh", "player", plain, "/fresh"),
            ("fresh", "player", handler, ""),
            ("fresh", "player", handler, "x" * 101),
            (5, "player", handler, "/five"),
        ):
            with self.assertRaises(PluginError, msg=repr(name)):
                host.command(name, role, action, usage)
        host.command("fresh", "admin", handler, "/fresh")
        self.assertEqual(self.state.plugins.commands["fresh"].rank, rank("admin"))


class PageTest(PluginCase):
    async def test_pages_need_a_session(self):
        for path in ("/api/plugin/echo/notes", "/api/plugin/nothing/notes",
                     "/api/plugin/echo/nothing"):
            self.assertEqual((await self.client().get(path)).status, 401, path)
        response = await self.client().post("/api/plugin/echo/notes", json={})
        self.assertEqual(response.status, 401)

    async def test_signed_in_account_reaches_a_page(self):
        client, _ = await self.register("First_One")
        response = await client.get("/api/plugin/echo/notes?since=5&kind=all")
        self.assertEqual(response.status, 200)
        self.assertEqual(await response.json(), {
            "name": "First_One", "role": "player", "query": {"since": "5", "kind": "all"},
            "body": None})
        self.assertEqual(response.headers["Cache-Control"], "no-store")
        self.assertIn("default-src 'self'", response.headers["Content-Security-Policy"])
        self.assertEqual(response.headers["X-Content-Type-Options"], "nosniff")

    async def test_unknown_plugin_or_path_is_not_found(self):
        client, _ = await self.register("First_One")
        for path in ("/api/plugin/nothing/notes", "/api/plugin/echo/nothing",
                     "/api/plugin/echo/", "/api/plugin/echo/notes/more",
                     "/api/plugin/faulty/notes", "/api/plugin/other/notes",
                     "/api/plugin/echo/staff"):
            self.assertEqual((await client.get(path)).status, 404, path)
        self.assertEqual((await client.post("/api/plugin/echo/boom", json={})).status, 404)
        self.assertEqual((await client.put("/api/plugin/echo/notes", json={})).status, 405)

    async def test_post_is_checked_like_every_other_call(self):
        client, _ = await self.register("First_One")
        saved = await client.post(NOTES, json={"note": {"deep": [1, 2]}})
        self.assertEqual(saved.status, 201)
        self.assertEqual(await saved.json(), {"saved": {"note": {"deep": [1, 2]}},
                                              "by": "First_One"})
        await self.assert_needs_the_sites_origin(self.token_of(client))
        await self.assert_takes_only_small_json_objects(client)

    async def assert_needs_the_sites_origin(self, token):
        foreign = self.carrying(token, Origin="http://evil.test")
        self.assertEqual((await foreign.post(NOTES, json={})).status, 403)
        bare = TestClient(self.server, headers={"Cookie": f"{session.COOKIE}={token}"})
        self.clients.append(bare)
        self.assertEqual((await bare.post(NOTES, json={})).status, 403)

    async def assert_takes_only_small_json_objects(self, client):
        form = await client.post(NOTES, data="{}", headers={"Content-Type": "text/plain"})
        self.assertEqual(form.status, 415)
        for text in ("[]", "5", "{", '{"a": NaN}', '{"a": 1e999}', ""):
            headers = {"Content-Type": "application/json"}
            response = await client.post(NOTES, data=text, headers=headers)
            self.assertEqual(response.status, 400, text)
        large = {"padding": "x" * self.rules.limits["request_bytes"]}
        self.assertEqual((await client.post(NOTES, json=large)).status, 413)

    async def test_handler_sees_the_role_and_sets_the_status(self):
        client, _ = await self.register("First_One")
        refused = await client.get("/api/plugin/echo/staff/only")
        self.assertEqual((refused.status, await refused.json()), (403, {"error": "Staff only."}))
        self.state.accounts.set_role(self.state.accounts.by_name("First_One")["id"], "mod")
        allowed = await client.get("/api/plugin/echo/staff/only")
        self.assertEqual((allowed.status, await allowed.json()), (200, {"welcome": "First_One"}))

    async def test_failing_page_is_a_server_error_and_nothing_more(self):
        client, _ = await self.register("First_One")
        for path in ("/api/plugin/echo/boom", "/api/plugin/echo/text"):
            with self.assertLogs("plugin.echo", level="ERROR"):
                response = await client.get(path)
            self.assertEqual(response.status, 500)
            self.assertEqual(await response.json(), {"error": "The plugin failed."})
        self.assertEqual((await client.get("/api/plugin/echo/notes")).status, 200)

    async def test_banned_account_reaches_no_page(self):
        client, _ = await self.register("First_One")
        account = self.state.accounts.by_name("First_One")
        self.state.moderation.ban(account["id"], None, "testing")
        holder = self.holder("First_One")
        self.assertEqual((await holder.get("/api/plugin/echo/notes")).status, 403)


class NoClientHalfTest(PluginCase):
    PACKS = {"echo": {"kind": "data"}, "faulty": {"kind": "data"}}

    async def test_plugin_without_a_code_pack_is_not_listed(self):
        wire, welcome = await self.join("First_One")
        self.assertEqual(welcome["plugins"], [])
        await self.tell(wire, "say", text="server half still works")
        self.assertEqual((await self.told(wire, "said"))["text"], "server half still works")


class BothClientHalvesTest(PluginCase):
    PACKS = {"faulty": {"kind": "code"}, "echo": {"kind": "code"}}

    async def test_listed_in_the_order_they_are_enabled(self):
        _, welcome = await self.join("First_One")
        self.assertEqual(welcome["plugins"], ["echo", "faulty"])


class RequiredCase(PluginCase):
    SETTINGS = {"plugins": ["needed", "extra"]}
    PLUGINS = None

    def prepare_files(self):
        super().prepare_files()
        write_plugin(self.folders.plugins, "needed", code_with("    required = True\n"))
        write_plugin(self.folders.plugins, "extra")


class RequiredTest(RequiredCase):
    PACKS = {"needed": {"kind": "code"}, "extra": {"kind": "code"}}

    async def test_welcome_names_the_plugins_a_client_must_start(self):
        _, welcome = await self.join("First_One")
        self.assertEqual(welcome["plugins"], ["needed", "extra"])
        self.assertEqual(welcome["required"], ["needed"])


class RequiredWithoutPackTest(RequiredCase):
    PACKS = {"extra": {"kind": "code"}}

    async def test_required_plugin_with_no_pack_is_still_named(self):
        _, welcome = await self.join("First_One")
        self.assertEqual(welcome["plugins"], ["extra"])
        self.assertEqual(welcome["required"], ["needed"])


class NoManifestTest(PluginCase):
    PACKS = None

    async def test_no_manifest_lists_no_plugins(self):
        _, welcome = await self.join("First_One")
        self.assertEqual(welcome["plugins"], [])


class DisabledTest(PluginCase):
    SETTINGS = {"plugins": []}

    async def test_plugin_on_disk_but_not_enabled_does_not_exist(self):
        wire, welcome = await self.join("First_One")
        self.assertEqual(welcome["plugins"], [])
        self.assertEqual(self.state.plugins.loaded, {})
        self.assertFalse((self.folders.data / "plugins").exists())
        self.assertEqual(await self.command(wire, "/echo hi"), "Unknown command. Try /help.")
        self.assertEqual(await self.command(wire, "/help"), "Commands: /help, /players, /home")
        client, _ = await self.register("Second_One")
        self.assertEqual((await client.get("/api/plugin/echo/notes")).status, 404)
        await self.tell(wire, "say", text="x")
        self.assertTrue(await wire.is_closed())


class StartUpTest(unittest.TestCase):
    """A plugin that is not fit to run must stop the server before it serves anyone."""

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folders = temporary_folders(Path(self.temp.name))
        self.settings = config.load(self.folders.config)
        self.settings.update(origins=[ORIGIN], argon2=CHEAP_HASH)

    def refusal(self, enabled):
        """The message the server stops with when these plugins are enabled."""
        self.settings["plugins"] = enabled
        with self.assertRaises(SystemExit) as stopped:
            build(self.settings, self.folders)
        return str(stopped.exception)

    def refused(self, code=GOOD_CODE, messages=GOOD_MESSAGES):
        """The message the server stops with for one plugin made of this code and these messages."""
        source = Path(tempfile.mkdtemp(dir=self.temp.name))
        write_plugin(source, "broken", code, messages)
        self.folders = dataclasses.replace(self.folders, plugins=source)
        message = self.refusal(["broken"])
        self.assertTrue(message.startswith("plugin broken: "), message)
        return message

    def test_good_plugin_loads(self):
        write_plugin(self.folders.plugins, "fine")
        self.settings["plugins"] = ["fine"]
        app = build(self.settings, self.folders)
        self.addCleanup(app[STATE].accounts.db.close)
        self.assertEqual(list(app[STATE].plugins.loaded), ["fine"])

    def test_setting_must_be_a_list_of_different_ids(self):
        write_plugin(self.folders.plugins, "fine")
        too_many = [f"p{number}" for number in range(33)]
        for enabled in ("fine", {"fine": True}, None, ["fine", "fine"], too_many):
            self.assertIn("plugins setting", self.refusal(enabled), enabled)
        for enabled in (["Fine"], ["../fine"], ["fine/"], [""], [5], [["fine"]], ["x" * 33]):
            self.assertIn("is not a plugin id", self.refusal(enabled), enabled)

    def test_missing_package(self):
        self.assertIn("plugin absent: no package", self.refusal(["absent"]))
        (self.folders.plugins / "empty").mkdir()
        self.assertIn("plugin empty: no package", self.refusal(["empty"]))
        self.assertIn("no package", self.refused(code=None))

    def test_one_bad_plugin_stops_the_good_ones_too(self):
        write_plugin(self.folders.plugins, "fine")
        self.assertIn("plugin absent", self.refusal(["fine", "absent"]))

    def test_unreadable_messages(self):
        for messages in (
            None,
            "{ not json",
            "[]",
            {"client": {}, "server": {}, "extra": {}},
            {"types": {"key": {"str": 4}}},
            {"types": {"int": {"str": 4}}},
            {"types": ["note"]},
            {"types": {"loop": {"array": "loop"}}},
            {"types": {"note": {"str": "long"}}},
            {"client": ["poke"]},
            {"client": {"Bad Name": {"fields": {}}}},
            {"client": {"poke": {}}},
            {"client": {"poke": {"fields": {}, "extra": 1}}},
            {"client": {"poke": {"fields": {"a": "nothing"}}}},
            {"server": {"poked": {"fields": {"a": {"int": [1]}}}}},
            {"server": {"poked": {"fields": ["a"]}}},
            {"server": {"poked": "fields"}},
        ):
            self.assertIn("messages.json", self.refused(messages=messages), messages)

    def test_package_that_cannot_be_loaded(self):
        self.assertIn("cannot be loaded", self.refused("def create(host:\n"))
        self.assertIn("cannot be loaded", self.refused("raise RuntimeError('at import')"))
        self.assertIn("cannot be loaded", self.refused("import a_module_nobody_has"))
        self.assertIn("has no create(host)", self.refused("x = 1"))
        self.assertIn("has no create(host)", self.refused("create = 5"))
        self.assertIn("create failed", self.refused("def create(host):\n    raise KeyError(1)"))
        self.assertIn("returned nothing", self.refused("def create(host):\n    pass"))

    def test_hooks_must_be_async(self):
        for hook in ("start", "stop", "on_join", "on_leave", "on_message"):
            message = self.refused(code_with(f"    def {hook}(self, *arguments):\n        pass"))
            self.assertIn(f"{hook} must be an async function", message)

    def test_unusable_routes(self):
        handler = "    async def page(self, call):\n        return {}\n"
        for listed in (
            '[("GET", "/a", self.page), ("GET", "/a", self.page)]',
            '[("PUT", "/a", self.page)]',
            '[("GET", "a", self.page)]',
            '[("GET", "/A", self.page)]',
            '[("GET", "/", self.page)]',
            '[("GET", "/a/", self.page)]',
            '[("GET", "/a", print)]',
            '[("GET", "/a")]',
            '["/a"]',
            "5",
        ):
            code = code_with(f"{handler}    def routes(self):\n        return {listed}")
            self.assertIn("route", self.refused(code), listed)
        raising = code_with("    def routes(self):\n        raise KeyError(1)")
        self.assertIn("routes failed", self.refused(raising))

    def test_command_collisions(self):
        template = (
            "async def handler(player, arguments):\n    return 'x'\n\n"
            "def create(host):\n    host.command({name!r}, 'player', handler, '/x')\n"
            "    return object()\n"
        )
        write_plugin(self.folders.plugins, "first", template.format(name="shared"))
        write_plugin(self.folders.plugins, "second", template.format(name="shared"))
        message = self.refusal(["first", "second"])
        self.assertEqual(message, "plugin second: command /shared is taken")
        self.assertIn("command /kick is taken", self.refused(template.format(name="kick")))

    def test_data_folder_and_package_name(self):
        code = (
            "from . import helper\n"
            "def create(host):\n    helper.FOLDERS.append(host.folder)\n    return helper\n"
        )
        write_plugin(self.folders.plugins, "fine", code)
        (self.folders.plugins / "fine" / "helper.py").write_text("FOLDERS = []\n")
        self.settings["plugins"] = ["fine"]
        app = build(self.settings, self.folders)
        state = app[STATE]
        self.addCleanup(state.accounts.db.close)
        helper = state.plugins.loaded["fine"].hooks
        self.assertEqual(helper.__name__, "server.plugins.fine.helper")
        self.assertEqual(helper.FOLDERS, [self.folders.data / "plugins" / "fine"])
        self.assertTrue(helper.FOLDERS[0].is_dir())


class FailingStartTest(unittest.IsolatedAsyncioTestCase):
    async def test_plugin_that_cannot_start_stops_the_server(self):
        with tempfile.TemporaryDirectory() as temp:
            folders = temporary_folders(Path(temp))
            write_plugin(folders.plugins, "fine", code_with(
                "    stopped = False\n"
                "    async def stop(self):\n        Plugin.stopped = True\n"))
            write_plugin(folders.plugins, "broken", code_with(
                "    async def start(self):\n        raise RuntimeError('no disk')\n"))
            settings = config.load(folders.config)
            settings.update(origins=[ORIGIN], argon2=CHEAP_HASH, plugins=["fine", "broken"])
            app = build(settings, folders)
            server = PlainServer(app)
            with self.assertRaises(SystemExit) as stopped:
                await server.start_server()
            self.assertIn("plugin broken: start failed", str(stopped.exception))
            self.assertIn("no disk", str(stopped.exception))
            state = app[STATE]
            self.assertTrue(type(state.plugins.loaded["fine"].hooks).stopped)
            with self.assertRaises(sqlite3.ProgrammingError):
                state.accounts.db.execute("SELECT 1")
            await asyncio.sleep(0)


if __name__ == "__main__":
    unittest.main()
