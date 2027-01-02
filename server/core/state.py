"""What every request handler shares: the settings, the contract and the running services."""

from dataclasses import dataclass, field
from typing import Any

from aiohttp import web


@dataclass
class State:
    """One server of the site; `prefix` starts its addresses and is empty for the main one."""

    config: dict
    folders: Any
    prefix: str
    contract: Any
    accounts: Any
    sessions: Any
    recovery: Any
    moderation: Any
    passwords: Any
    limits: dict
    flags: Any
    world: Any
    plugins: Any
    page_build: Any
    blobs: Any
    # The other games whose players may visit; empty unless the server lists some.
    gates: Any
    # The files those games have sent for their visitors, each checked and kept under its hash.
    received: Any
    # The SHA-256 of the song played while this server's world loads, or an empty string.
    music: str
    seats: dict
    title: str = ""
    description: str = ""
    # Every server of the site, this one included, the main one first.
    site: list = field(default_factory=list)


STATE = web.AppKey("state", State)
CLIENT_IP = web.RequestKey("client_ip", str)
IS_HTTPS = web.RequestKey("is_https", bool)
BODY = web.RequestKey("body", dict)
