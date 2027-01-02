"""Tests request hardening: origins, bodies, client addresses and security headers."""

import json
import unittest

from aiohttp import WSServerHandshakeError
from aiohttp.test_utils import TestClient

from server.accounts import session
from server.net.callers import caller_of
from server.tests.support import ORIGIN, PASSWORD, ServerCase

BODY = {"name": "Tester_1", "password": PASSWORD}
UPGRADE = {
    "Upgrade": "websocket",
    "Connection": "Upgrade",
    "Sec-WebSocket-Version": "13",
    "Sec-WebSocket-Key": "dGhlIHNhbXBsZSBub25jZQ==",
}


class OriginTest(ServerCase):
    async def test_post_needs_a_known_origin(self):
        bare = TestClient(self.server)
        self.clients.append(bare)
        self.assertEqual((await bare.post("/api/register", json=BODY)).status, 403)
        for origin in ("http://evil.test", "null", ORIGIN + ".evil.test", ORIGIN.upper() + "/"):
            response = await self.client(Origin=origin).post("/api/register", json=BODY)
            self.assertEqual(response.status, 403, origin)
        self.assertEqual(self.state.accounts.everyone(), [])
        await self.post(self.client(), "/api/register", BODY)

    async def test_reading_needs_no_origin(self):
        bare = TestClient(self.server)
        self.clients.append(bare)
        self.assertEqual((await bare.get("/api/status")).status, 200)
        self.assertEqual((await bare.get("/api/flags")).status, 200)

    async def test_sockets_need_a_known_origin(self):
        client, _ = await self.register("Tester_1")
        for path in ("/ws", "/observe"):
            with self.assertRaises(WSServerHandshakeError) as refused:
                await client.ws_connect(path, headers={"Origin": "http://evil.test"})
            self.assertEqual(refused.exception.status, 403)

    async def test_player_socket_needs_a_session(self):
        with self.assertRaises(WSServerHandshakeError) as refused:
            await self.client().ws_connect("/ws")
        self.assertEqual(refused.exception.status, 401)

    async def test_other_methods_are_refused(self):
        client = self.client()
        self.assertEqual((await client.put("/api/login", json=BODY)).status, 405)
        self.assertEqual((await client.post("/api/status", json={})).status, 405)
        self.assertEqual((await client.get("/api/login")).status, 404)
        self.assertEqual((await client.delete("/api/me")).status, 405)


class BodyTest(ServerCase):
    async def test_body_must_be_json(self):
        client = self.client()
        text = json.dumps(BODY)
        for content_type in ("text/plain", "application/x-www-form-urlencoded",
                             "multipart/form-data"):
            headers = {"Content-Type": content_type}
            response = await client.post("/api/register", data=text, headers=headers)
            self.assertEqual(response.status, 415, content_type)
        for data in ("", "{", "NaN", "[]", '{"name": "Tester_1", "password": NaN}'):
            headers = {"Content-Type": "application/json"}
            response = await client.post("/api/register", data=data, headers=headers)
            self.assertEqual(response.status, 400, data)
        self.assertEqual(self.state.accounts.everyone(), [])

    async def test_body_size_is_limited(self):
        limit = self.rules.limits["request_bytes"]
        body = {"name": "Tester_1", "password": PASSWORD, "padding": "x" * limit}
        response = await self.client().post("/api/register", json=body)
        self.assertEqual(response.status, 413)

    async def test_logout_takes_only_an_empty_object(self):
        await self.post(self.client(), "/api/logout", {"extra": 1}, 400)
        await self.post(self.client(), "/api/logout", {})


class HeaderTest(ServerCase):
    SETTINGS = {"observers": True}

    def prepare_files(self):
        (self.folders.web / "index.html").write_text("<!doctype html>")

    async def test_every_reply_carries_the_security_headers(self):
        client = self.client()
        for path in ("/", "/api/status", "/api/me", "/nothing/here", "/assets/manifest.json"):
            headers = (await client.get(path)).headers
            policy = headers["Content-Security-Policy"]
            self.assertIn("default-src 'self'", policy, path)
            self.assertIn("script-src 'self' 'wasm-unsafe-eval'", policy)
            self.assertIn("connect-src 'self' ws://game.test;", policy)
            self.assertIn("frame-ancestors 'none'", policy)
            self.assertIn("base-uri 'none'", policy)
            self.assertNotIn("unsafe-eval' ", policy.replace("'wasm-unsafe-eval'", ""))
            self.assertEqual(headers["X-Content-Type-Options"], "nosniff")
            self.assertEqual(headers["Referrer-Policy"], "no-referrer")
            self.assertEqual(headers["Cross-Origin-Opener-Policy"], "same-origin")
            self.assertEqual(headers["Cross-Origin-Resource-Policy"], "same-origin")
            self.assertIn("xr-spatial-tracking=(self)", headers["Permissions-Policy"])
            self.assertIn("microphone=(self)", headers["Permissions-Policy"])
            self.assertIn("camera=()", headers["Permissions-Policy"])
            self.assertNotIn("aiohttp", headers["Server"])
            self.assertNotIn("Strict-Transport-Security", headers)

    async def test_socket_upgrade_carries_the_security_headers(self):
        response = await self.client().get("/observe", headers=UPGRADE)
        self.assertEqual(response.status, 101)
        self.assertIn("Content-Security-Policy", response.headers)
        response.close()

    async def test_https_adds_strict_transport(self):
        response = await self.client(**{"X-Forwarded-Proto": "https"}).get("/api/status")
        self.assertEqual(response.headers["Strict-Transport-Security"], "max-age=31536000")

    async def test_api_replies_are_never_stored(self):
        response = await self.client().get("/api/status")
        self.assertEqual(response.headers["Cache-Control"], "no-store")


class AddressTest(ServerCase):
    async def address_seen(self, **headers):
        name = f"Tester_{len(self.state.accounts.everyone())}"
        await self.register(name, **headers)
        return self.state.accounts.by_name(name)["last_ip"]

    async def test_forwarded_address_is_believed_from_our_proxy(self):
        self.assertEqual(await self.address_seen(), "127.0.0.1")
        seen = await self.address_seen(**{"X-Forwarded-For": "203.0.113.9"})
        self.assertEqual(seen, "203.0.113.9")
        seen = await self.address_seen(**{"X-Forwarded-For": "10.1.1.1, 203.0.113.9, 127.0.0.1"})
        self.assertEqual(seen, "203.0.113.9")
        seen = await self.address_seen(**{"X-Forwarded-For": "not an address"})
        self.assertEqual(seen, "127.0.0.1")

    async def test_ipv6_callers_are_known_by_their_network(self):
        seen = await self.address_seen(**{"X-Forwarded-For": "2001:db8:1:2:aaaa:bbbb:cccc:dddd"})
        self.assertEqual(seen, "2001:db8:1:2::")
        self.assertEqual(caller_of("2001:db8:1:2::1"), "2001:db8:1:2::")
        self.assertEqual(caller_of("::ffff:203.0.113.9"), "203.0.113.9")
        self.assertEqual(caller_of("203.0.113.9"), "203.0.113.9")
        self.assertIsNone(caller_of("203.0.113.999"))

    async def test_banned_address_is_refused(self):
        self.state.moderation.ban_ip("203.0.113.9", None, "testing")
        banned = self.client(**{"X-Forwarded-For": "203.0.113.9"})
        self.assertEqual((await banned.post("/api/register", json=BODY)).status, 403)
        self.assertEqual((await banned.get("/api/status")).status, 403)
        with self.assertRaises(WSServerHandshakeError):
            await banned.ws_connect("/observe")
        self.assertEqual((await self.client().get("/api/status")).status, 200)


class UntrustedProxyTest(ServerCase):
    SETTINGS = {"trusted_proxies": []}

    async def test_forwarding_headers_from_strangers_are_ignored(self):
        headers = {"X-Forwarded-For": "203.0.113.9", "X-Forwarded-Proto": "https"}
        client = self.client(**headers)
        response = await client.post("/api/register", json=BODY)
        self.assertEqual(self.state.accounts.by_name("Tester_1")["last_ip"], "127.0.0.1")
        self.assertNotIn("Strict-Transport-Security", response.headers)
        self.assertFalse(response.cookies[session.COOKIE]["secure"])


if __name__ == "__main__":
    unittest.main()
