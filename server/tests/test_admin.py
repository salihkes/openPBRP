"""Tests the administrator's command line against a temporary database."""

import contextlib
import io
import json
import tempfile
import unittest
from pathlib import Path

from server import admin
from server.accounts.database import open_database
from server.accounts.moderation import Moderation
from server.accounts.recovery import CODES, RecoveryCodes
from server.accounts.session_store import Sessions
from server.accounts.store import Accounts
from server.core import config
from server.tests.support import CHEAP_HASH, temporary_folders


class AdminTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folders = temporary_folders(Path(self.temp.name))
        personal = self.folders.config / config.PERSONAL
        personal.write_text(json.dumps({"argon2": CHEAP_HASH}))
        self.db = open_database(self.folders.data)
        self.addCleanup(self.db.close)
        self.accounts, self.moderation = Accounts(self.db), Moderation(self.db)
        self.sessions, self.recovery = Sessions(self.db), RecoveryCodes(self.db)
        self.id = self.accounts.create("Tester_1", "not a real hash")

    def run_admin(self, *arguments):
        output = io.StringIO()
        with contextlib.redirect_stdout(output), contextlib.redirect_stderr(output):
            admin.main(list(arguments), self.folders)
        return output.getvalue()

    def test_lists_accounts(self):
        self.accounts.set_last_ip(self.id, "203.0.113.9")
        listing = self.run_admin("accounts")
        self.assertIn("Tester_1", listing)
        self.assertIn("player", listing)
        self.assertIn("203.0.113.9", listing)
        self.assertNotIn("not a real hash", listing)

    def test_sets_a_role(self):
        self.run_admin("role", "tester_1", "admin")
        self.assertEqual(self.accounts.by_id(self.id)["role"], "admin")
        with self.assertRaises(SystemExit):
            self.run_admin("role", "Tester_1", "owner")
        with self.assertRaises(SystemExit):
            self.run_admin("role", "Nobody", "mod")

    def test_bans_and_unbans_an_account(self):
        token = self.sessions.start(self.id)
        self.run_admin("ban", "Tester_1", "--hours", "2", "--reason", "rude")
        ban = self.moderation.ban_of(self.id)
        self.assertEqual(ban["reason"], "rude")
        self.assertAlmostEqual(ban["until"] - ban["created"], 7200)
        self.assertIsNone(self.sessions.owner(token))
        self.assertIn("banned", self.run_admin("accounts"))
        self.run_admin("unban", "Tester_1")
        self.assertIsNone(self.moderation.ban_of(self.id))
        with self.assertRaises(SystemExit):
            self.run_admin("unban", "Tester_1")

    def test_bans_and_unbans_an_address(self):
        self.run_admin("ban-ip", "203.0.113.9")
        self.run_admin("ban-ip", "2001:db8:1:2::5", "--reason", "flood")
        self.assertTrue(self.moderation.is_ip_banned("203.0.113.9"))
        self.assertTrue(self.moderation.is_ip_banned("2001:db8:1:2::"))
        self.assertFalse(self.moderation.is_ip_banned("203.0.113.10"))
        self.run_admin("unban-ip", "203.0.113.9")
        self.assertFalse(self.moderation.is_ip_banned("203.0.113.9"))
        with self.assertRaises(SystemExit):
            self.run_admin("ban-ip", "not an address")

    def test_resets_a_password(self):
        token = self.sessions.start(self.id)
        output = self.run_admin("password", "Tester_1")
        codes = [line.strip() for line in output.splitlines()[1:]]
        self.assertEqual(len(codes), CODES)
        self.assertTrue(self.recovery.use(self.id, codes[0]))
        self.assertFalse(self.recovery.use(self.id, codes[0]))
        self.assertIsNone(self.sessions.owner(token))
        stored = self.accounts.by_id(self.id)["password_hash"]
        self.assertTrue(stored.startswith("$argon2id$"))

    def test_shows_the_audit_log(self):
        self.run_admin("role", "Tester_1", "mod")
        self.run_admin("ban", "Tester_1", "--reason", "rude")
        self.run_admin("password", "Tester_1")
        log = self.run_admin("audit")
        lines = log.splitlines()
        self.assertEqual(len(lines), 3)
        self.assertIn("role", lines[0])
        self.assertIn("ban", lines[1])
        self.assertIn("reset-password", lines[2])
        self.assertIn("console", log)
        self.assertEqual(len(self.run_admin("audit", "--limit", "1").splitlines()), 1)


if __name__ == "__main__":
    unittest.main()
