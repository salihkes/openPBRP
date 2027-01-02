"""Request hardening: who is calling, whether they may, and the headers every reply carries."""

import ipaddress
from functools import partial

from aiohttp import web

from server.core.state import BODY, CLIENT_IP, IS_HTTPS, STATE
from server.net.callers import address_of, caller_name
from server.net.replies import Refusal, read_body

SOCKET_PATHS = ("/ws", "/observe")
# Answered to a pass or a grant another game signed; no browser calls them, so no Origin is due.
VISIT_PATHS = "/visit/"
READ_METHODS = ("GET", "HEAD")
HSTS = "max-age=31536000"
UNKNOWN_CALLER = "unknown"
FIXED_HEADERS = {
    "Server": "game",
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "Cross-Origin-Opener-Policy": "same-origin",
    "Cross-Origin-Resource-Policy": "same-origin",
    "Permissions-Policy":
        "xr-spatial-tracking=(self), camera=(), microphone=(self), geolocation=()",
}
CONTENT_POLICY = (
    "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; connect-src 'self'{sockets}; "
    "img-src 'self' data: blob:; worker-src 'self' blob:; style-src 'self' 'unsafe-inline'; "
    "frame-ancestors 'none'; base-uri 'none'; form-action 'self'"
)


def _socket_origin(origin):
    return "ws" + origin.removeprefix("http")


class Guard:
    def __init__(self, config, rules, moderation):
        self.origins = frozenset(config["origins"])
        self.proxies = [ipaddress.ip_network(entry, strict=False)
                        for entry in config["trusted_proxies"]]
        self.rules = rules
        self.moderation = moderation
        sockets = "".join(f" {_socket_origin(origin)}" for origin in config["origins"])
        self.content_policy = CONTENT_POLICY.format(sockets=sockets)

    @web.middleware
    async def middleware(self, request, handler):
        self._identify(request)
        endpoint = request.match_info.apps[-1][STATE]
        path = request.path.removeprefix(endpoint.prefix)
        try:
            self._admit(request, path)
            await self._read_body(request, path)
            return await handler(request)
        except Refusal as refusal:
            return refusal.response()

    async def harden(self, request, response):
        """Adds the security headers; runs for every reply, errors and socket upgrades included."""
        response.headers.update(FIXED_HEADERS)
        response.headers["Content-Security-Policy"] = self.content_policy
        if request.get(IS_HTTPS, False):
            response.headers["Strict-Transport-Security"] = HSTS

    def _is_proxy(self, address):
        return address is not None and any(address in network for network in self.proxies)

    def _identify(self, request):
        """Believes the forwarding headers only when the peer is one of our own proxies."""
        peer = address_of(request.remote or "")
        request[CLIENT_IP] = caller_name(peer) if peer else UNKNOWN_CALLER
        request[IS_HTTPS] = request.scheme == "https"
        if not self._is_proxy(peer):
            return
        request[IS_HTTPS] = request.headers.get("X-Forwarded-Proto", request.scheme) == "https"
        for entry in reversed(request.headers.get("X-Forwarded-For", "").split(",")):
            address = address_of(entry)
            if address is not None and not self._is_proxy(address):
                request[CLIENT_IP] = caller_name(address)
                return

    def _admit(self, request, path):
        if self.moderation.is_ip_banned(request[CLIENT_IP]):
            raise Refusal(403, "This address is banned.")
        if request.method in READ_METHODS and path not in SOCKET_PATHS:
            return
        if path.startswith(VISIT_PATHS):
            return
        if request.headers.get("Origin") not in self.origins:
            raise Refusal(403, "This site may not do that.")

    async def _read_body(self, request, path):
        route = f"{request.method} {path}"
        if "body" in self.rules.http.get(route, {}):
            request[BODY] = await read_body(request, partial(self.rules.check_body, route))
