"""What every request handler shares: the settings, the contract and the running services."""

from dataclasses import dataclass
from typing import Any

from aiohttp import web


@dataclass
class State:
    config: dict
    folders: Any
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
    seats: dict


STATE = web.AppKey("state", State)
CLIENT_IP = web.RequestKey("client_ip", str)
IS_HTTPS = web.RequestKey("is_https", bool)
BODY = web.RequestKey("body", dict)
