"""Tests the build check: what /api/status reports and when /ws tells a stale page to reload."""

import json
import os
import unittest

from server.net.sockets import UPDATED
from server.tests.support import ServerCase

BUILD = "0123456789abcdef"
OTHER = "fedcba9876543210"


class BuildCase(ServerCase):
    SERVED = BUILD

    def prepare_files(self):
        self.writes = 0
        if self.SERVED is not None:
            self.write_build(json.dumps({"build": self.SERVED}))

    def write_build(self, text):
        """Writes the build file with a later modification time than any write before it."""
        path = self.folders.web / "build.json"
        path.write_text(text)
        self.writes += 1
        stamp = path.stat().st_mtime_ns + self.writes * 10 ** 9
        os.utime(path, ns=(stamp, stamp))

    async def served(self):
        return (await self.get(self.client(), "/api/status"))["build"]

    async def outcome(self, query, path="/ws", name="First_One"):
        """What a socket opened with this query is first told: "welcome", or the kick's text."""
        client, _ = await self.register(name)
        wire = await self.connect(client, path + query)
        frame = await wire.read()
        if frame["t"] == "welcome":
            await wire.socket.close()
            return "welcome"
        self.assertEqual((frame["t"], frame["kind"]), ("notice", "kick"))
        self.assertTrue(await wire.is_closed())
        return frame["text"]


class StatusTest(BuildCase):
    async def test_status_reports_the_served_build(self):
        self.assertEqual(await self.served(), BUILD)

    async def test_changed_file_is_picked_up_while_running(self):
        self.assertEqual(await self.served(), BUILD)
        self.write_build(json.dumps({"build": OTHER}))
        self.assertEqual(await self.served(), OTHER)
        (self.folders.web / "build.json").unlink()
        self.assertEqual(await self.served(), "")
        self.write_build(json.dumps({"build": BUILD}))
        self.assertEqual(await self.served(), BUILD)

    async def test_malformed_file_serves_no_build(self):
        for text in ("{ not json", "[]", "5", "{}", '{"build": 5}', '{"build": null}',
                     '{"build": ""}', '{"build": "XYZ"}', '{"build": "ABCDEF"}',
                     json.dumps({"build": "a" * 33}), '{"build": ["0123"]}'):
            self.write_build(text)
            self.assertEqual(await self.served(), "", text)
        self.write_build(json.dumps({"build": "a" * 32}))
        self.assertEqual(await self.served(), "a" * 32)


class NoBuildTest(BuildCase):
    SERVED = None

    async def test_status_without_a_build_file(self):
        self.assertEqual(await self.served(), "")

    async def test_nothing_is_checked_when_no_build_is_served(self):
        self.assertEqual(await self.outcome(f"?v={OTHER}"), "welcome")
        self.assertEqual(await self.outcome("?v=not-a-build", name="Second_One"), "welcome")


class SocketTest(BuildCase):
    SETTINGS = {"observers": True}

    async def test_matching_build_enters(self):
        self.assertEqual(await self.outcome(f"?v={BUILD}"), "welcome")

    async def test_client_that_names_no_build_is_not_checked(self):
        self.assertEqual(await self.outcome(""), "welcome")
        self.assertEqual(await self.outcome("?other=1", name="Second_One"), "welcome")

    async def test_differing_build_is_told_to_reload(self):
        self.assertEqual(await self.outcome(f"?v={OTHER}"), UPDATED)
        self.assertEqual(UPDATED, "The game was updated. Reload the page to get the new version.")
        self.assertEqual(self.state.world.players, {})

    async def test_malformed_build_is_told_to_reload(self):
        queries = ("?v=", "?v=XYZ", f"?v={BUILD.upper()}", f"?v={BUILD}0", f"?v={BUILD[:-1]}",
                   "?v=" + "a" * 33, "?v=%00", f"?v={OTHER}&v={BUILD}")
        for number, query in enumerate(queries):
            self.assertEqual(await self.outcome(query, name=f"Tester_{number}"), UPDATED, query)

    async def test_page_updated_while_running_turns_old_clients_away(self):
        self.assertEqual(await self.outcome(f"?v={BUILD}"), "welcome")
        self.write_build(json.dumps({"build": OTHER}))
        self.assertEqual(await self.outcome(f"?v={BUILD}", name="Second_One"), UPDATED)
        self.assertEqual(await self.outcome(f"?v={OTHER}", name="Third_One"), "welcome")

    async def test_banned_account_is_told_of_the_ban_first(self):
        client, _ = await self.register("First_One")
        account = self.state.accounts.by_name("First_One")
        self.state.moderation.ban(account["id"], None, "rude")
        wire = await self.connect(self.holder("First_One"), f"/ws?v={OTHER}")
        self.assertEqual((await wire.expect("notice"))["text"], "Banned: rude")
        self.assertTrue(await wire.is_closed())

    async def test_observers_are_not_checked(self):
        observer = await self.connect(self.client(), f"/observe?v={OTHER}")
        self.assertEqual((await observer.read())["t"], "welcome")
        other = await self.connect(self.client(), "/observe?v=")
        self.assertEqual((await other.read())["t"], "welcome")


if __name__ == "__main__":
    unittest.main()
