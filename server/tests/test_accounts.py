"""Tests the account calls: registering, signing in and out, recovery, passwords and limits."""

import hashlib
import unittest

from server.accounts import session
from server.accounts.database import MIGRATIONS
from server.accounts.passwords import Passwords
from server.accounts.recovery import CODES
from server.accounts.session_store import SESSION_SECONDS
from server.tests.support import CHEAP_HASH, OTHER_PASSWORD, PASSWORD, ServerCase

NAME = "Tester_1"
SIGN_IN = {"name": NAME, "password": PASSWORD}


def cookie_of(response):
    return response.cookies[session.COOKIE]


class AccountFlowTest(ServerCase):
    async def test_register_starts_a_session(self):
        client, codes = await self.register(NAME)
        self.assertEqual(len(set(codes)), CODES)
        self.assertEqual(await self.get(client, "/api/me"), {"name": NAME, "role": "player"})

    async def test_names_are_unique_in_any_case_and_some_are_reserved(self):
        await self.register(NAME)
        body = {"name": NAME.upper(), "password": PASSWORD}
        taken = await self.post(self.client(), "/api/register", body, 409)
        self.assertIn("error", taken)
        for reserved in ("Admin", "server", "SYSTEM", "moderator"):
            body = {"name": reserved, "password": PASSWORD}
            await self.post(self.client(), "/api/register", body, 409)

    async def test_weak_or_malformed_registrations_are_refused(self):
        for body in (
            {"name": NAME, "password": "short"},
            {"name": "no", "password": PASSWORD},
            {"name": "has space", "password": PASSWORD},
            {"name": NAME, "password": PASSWORD, "role": "admin"},
            {"name": NAME},
            {"name": "LongEnoughName", "password": "longenoughname"},
            [NAME, PASSWORD],
        ):
            await self.post(self.client(), "/api/register", body, 400)
        self.assertEqual(self.state.accounts.everyone(), [])

    async def test_login_and_logout(self):
        await self.register(NAME)
        client = self.client()
        await self.get(client, "/api/me", 401)
        data = await self.post(client, "/api/login", {"name": NAME.lower(), "password": PASSWORD})
        self.assertEqual(data, {"name": NAME, "role": "player"})
        await self.get(client, "/api/me")
        await self.post(client, "/api/logout", {})
        await self.get(client, "/api/me", 401)

    async def test_logout_ends_the_session_on_the_server(self):
        client, _ = await self.register(NAME)
        token = self.token_of(client)
        await self.post(client, "/api/logout", {})
        thief = self.carrying(token)
        await self.get(thief, "/api/me", 401)

    async def test_wrong_password_and_unknown_name_look_the_same(self):
        await self.register(NAME)
        wrong = await self.client().post("/api/login", json={"name": NAME, "password": "x" * 12})
        unknown = await self.client().post("/api/login", json={"name": "Nobody", "password": "x"})
        self.assertEqual(wrong.status, 401)
        self.assertEqual(unknown.status, 401)
        self.assertEqual(await wrong.read(), await unknown.read())
        self.assertNotIn(session.COOKIE, wrong.cookies)

    async def test_only_the_token_hash_is_stored(self):
        client = self.client()
        response = await client.post("/api/register", json=SIGN_IN)
        token = cookie_of(response).value
        self.assertGreaterEqual(len(token), 43)
        rows = self.state.accounts.db.execute("SELECT token_hash FROM sessions").fetchall()
        self.assertEqual([row[0] for row in rows], [hashlib.sha256(token.encode()).hexdigest()])
        stored = self.state.accounts.by_name(NAME)["password_hash"]
        self.assertTrue(stored.startswith("$argon2id$"))
        codes = self.state.accounts.db.execute("SELECT code_hash FROM recovery_codes").fetchall()
        listed = (await response.json())["recovery_codes"]
        self.assertFalse({row[0] for row in codes} & set(listed))

    async def test_change_password_ends_other_sessions(self):
        first, _ = await self.register(NAME)
        second = self.client()
        await self.post(second, "/api/login", SIGN_IN)
        body = {"old": "not the password", "password": OTHER_PASSWORD}
        await self.post(first, "/api/password", body, 403)
        await self.post(first, "/api/password", {"old": PASSWORD, "password": OTHER_PASSWORD})
        await self.get(first, "/api/me")
        await self.get(second, "/api/me", 401)
        await self.post(self.client(), "/api/login", SIGN_IN, 401)
        await self.post(self.client(), "/api/login", {"name": NAME, "password": OTHER_PASSWORD})

    async def test_change_password_needs_a_session(self):
        body = {"old": PASSWORD, "password": OTHER_PASSWORD}
        await self.post(self.client(), "/api/password", body, 401)

    async def test_recover_sets_a_password_and_ends_every_session(self):
        old, codes = await self.register(NAME)
        body = {"name": NAME, "code": codes[0], "password": OTHER_PASSWORD}
        client = self.client()
        fresh = (await self.post(client, "/api/recover", body))["recovery_codes"]
        self.assertFalse(set(fresh) & set(codes))
        await self.get(client, "/api/me")
        await self.get(old, "/api/me", 401)
        await self.post(self.client(), "/api/login", SIGN_IN, 401)
        await self.post(self.client(), "/api/recover", body, 401)
        stale = {"name": NAME, "code": codes[1], "password": PASSWORD}
        await self.post(self.client(), "/api/recover", stale, 401)

    async def test_recover_with_a_wrong_code_or_name_looks_the_same(self):
        await self.register(NAME)
        wrong = {"name": NAME, "code": "aaaa-bbbb-cccc-dddd", "password": OTHER_PASSWORD}
        unknown = {**wrong, "name": "Nobody"}
        first = await self.client().post("/api/recover", json=wrong)
        second = await self.client().post("/api/recover", json=unknown)
        self.assertEqual((first.status, second.status), (401, 401))
        self.assertEqual(await first.read(), await second.read())
        await self.post(self.client(), "/api/login", SIGN_IN)

    async def test_banned_account_cannot_sign_in_or_use_its_session(self):
        client, _ = await self.register(NAME)
        account = self.state.accounts.by_name(NAME)
        self.state.moderation.ban(account["id"], None, "testing")
        await self.get(client, "/api/me", 401)
        data = await self.post(self.client(), "/api/login", SIGN_IN, 403)
        self.assertEqual(data["error"], "Banned: testing")
        holder = self.holder(NAME)
        self.assertEqual((await self.get(holder, "/api/me", 403))["error"], "Banned: testing")
        self.state.moderation.unban(account["id"])
        await self.post(self.client(), "/api/login", SIGN_IN)

    async def test_expired_ban_no_longer_holds(self):
        await self.register(NAME)
        account = self.state.accounts.by_name(NAME)
        self.state.moderation.ban(account["id"], -1, "over")
        await self.post(self.client(), "/api/login", SIGN_IN)

    async def test_session_expires_and_slides(self):
        client, _ = await self.register(NAME)
        sessions = self.state.sessions
        start = sessions.clock()
        sessions.clock = lambda: start + SESSION_SECONDS - 60
        await self.get(client, "/api/me")
        sessions.clock = lambda: start + SESSION_SECONDS + 3600
        await self.get(client, "/api/me")
        sessions.clock = lambda: start + 3 * SESSION_SECONDS
        await self.get(client, "/api/me", 401)

    async def test_password_is_rehashed_when_the_cost_changes(self):
        await self.register(NAME)
        before = self.state.accounts.by_name(NAME)["password_hash"]
        self.state.passwords = Passwords({**CHEAP_HASH, "time_cost": 2})
        await self.post(self.client(), "/api/login", SIGN_IN)
        after = self.state.accounts.by_name(NAME)["password_hash"]
        self.assertNotEqual(before, after)
        self.assertIn("t=2", after)
        await self.post(self.client(), "/api/login", SIGN_IN)

    async def test_status_counts_players(self):
        data = await self.get(self.client(), "/api/status")
        self.assertEqual(data["online"], 0)
        self.assertEqual(data["capacity"], self.state.config["capacity"])
        await self.join(NAME)
        self.assertEqual((await self.get(self.client(), "/api/status"))["online"], 1)

    async def test_database_settings(self):
        db = self.state.accounts.db
        self.assertEqual(db.execute("PRAGMA journal_mode").fetchone()[0], "wal")
        self.assertEqual(db.execute("PRAGMA foreign_keys").fetchone()[0], 1)
        self.assertEqual(db.execute("PRAGMA user_version").fetchone()[0], len(MIGRATIONS))


class CookieTest(ServerCase):
    async def test_cookie_flags_over_plain_http(self):
        response = await self.client().post("/api/register", json=SIGN_IN)
        cookie = cookie_of(response)
        self.assertTrue(cookie["httponly"])
        self.assertEqual(cookie["samesite"], "Strict")
        self.assertEqual(cookie["path"], "/")
        self.assertEqual(cookie["max-age"], str(SESSION_SECONDS))
        self.assertFalse(cookie["secure"])

    async def test_cookie_is_secure_behind_https(self):
        client = self.client(**{"X-Forwarded-Proto": "https"})
        response = await client.post("/api/register", json=SIGN_IN)
        self.assertTrue(cookie_of(response)["secure"])
        self.assertIn("max-age", response.headers["Strict-Transport-Security"])

    async def test_logout_clears_the_cookie(self):
        client, _ = await self.register(NAME)
        response = await client.post("/api/logout", json={})
        self.assertEqual(cookie_of(response).value, "")


class SecureCookieSettingTest(ServerCase):
    SETTINGS = {"secure_cookies": True}

    async def test_setting_forces_secure(self):
        response = await self.client().post("/api/register", json=SIGN_IN)
        self.assertTrue(cookie_of(response)["secure"])


class AccountLimitTest(ServerCase):
    SETTINGS = {"rate_limits": {
        "attempts_per_account": [3, 300],
        "attempts_per_ip": [40, 300],
        "attempts_total": [600, 300],
        "registrations_per_ip": [2, 86400],
    }}

    async def test_login_is_limited_per_account(self):
        await self.register(NAME)
        wrong = {"name": NAME, "password": "x" * 12}
        for _ in range(3):
            await self.post(self.client(), "/api/login", wrong, 401)
        response = await self.client().post("/api/login", json=SIGN_IN)
        self.assertEqual(response.status, 429)
        self.assertGreater(int(response.headers["Retry-After"]), 0)
        other = {"name": "Somebody", "password": "x" * 12}
        await self.post(self.client(), "/api/login", other, 401)

    async def test_recover_shares_the_account_limit(self):
        await self.register(NAME)
        wrong = {"name": NAME, "code": "aaaa-bbbb-cccc-dddd", "password": OTHER_PASSWORD}
        for _ in range(3):
            await self.post(self.client(), "/api/recover", wrong, 401)
        await self.post(self.client(), "/api/recover", wrong, 429)
        await self.post(self.client(), "/api/login", SIGN_IN, 429)

    async def test_registrations_are_limited_per_address(self):
        here = {"X-Forwarded-For": "203.0.113.5"}
        await self.register("First_One", **here)
        await self.register("Second_One", **here)
        body = {"name": "Third_One", "password": PASSWORD}
        response = await self.client(**here).post("/api/register", json=body)
        self.assertEqual(response.status, 429)
        self.assertIn("Retry-After", response.headers)
        await self.register("Third_One", **{"X-Forwarded-For": "203.0.113.6"})


class AddressLimitTest(ServerCase):
    SETTINGS = {"rate_limits": {
        "attempts_per_account": [10, 300],
        "attempts_per_ip": [4, 300],
        "attempts_total": [6, 300],
        "registrations_per_ip": [5, 86400],
    }}

    async def test_attempts_are_limited_per_address_then_for_everyone(self):
        here = {"X-Forwarded-For": "203.0.113.5"}
        for index in range(4):
            body = {"name": f"Nobody_{index}", "password": "x" * 12}
            await self.post(self.client(**here), "/api/login", body, 401)
        body = {"name": "Nobody_9", "password": "x" * 12}
        await self.post(self.client(**here), "/api/login", body, 429)
        there = {"X-Forwarded-For": "203.0.113.6"}
        await self.post(self.client(**there), "/api/login", body, 401)
        await self.post(self.client(**there), "/api/login", body, 401)
        elsewhere = {"X-Forwarded-For": "203.0.113.7"}
        await self.post(self.client(**elsewhere), "/api/login", body, 429)

    async def test_a_refused_address_leaves_the_attempts_of_everyone_alone(self):
        here = {"X-Forwarded-For": "203.0.113.5"}
        body = {"name": "Nobody_9", "password": "x" * 12}
        for _ in range(4):
            await self.post(self.client(**here), "/api/login", body, 401)
        for _ in range(20):
            await self.post(self.client(**here), "/api/login", body, 429)
        there = {"X-Forwarded-For": "203.0.113.6"}
        await self.post(self.client(**there), "/api/login", body, 401)


if __name__ == "__main__":
    unittest.main()
