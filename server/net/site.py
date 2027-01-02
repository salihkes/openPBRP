"""What the site says about itself under /api: its servers, status and flags."""

from aiohttp import web

from server.core.state import STATE
from server.net.replies import reply

BUILDING = "build"


def routes():
    return [
        web.get("/api/status", status),
        web.get("/api/flags", flags),
        web.get("/api/servers", servers),
    ]


async def status(request):
    state = request.app[STATE]
    return reply({
        "title": state.title,
        "online": len(state.world.players),
        "capacity": state.config["capacity"],
        "build": state.page_build.served(),
    })


async def flags(request):
    return reply({"flags": request.app[STATE].flags.listing()})


async def servers(request):
    return reply({"servers": [_entry(state) for state in request.app[STATE].site]})


def _entry(state):
    return {
        "title": state.title,
        "description": state.description,
        "path": state.prefix,
        "online": len(state.world.players),
        "capacity": state.config["capacity"],
        "building": BUILDING in state.plugins.loaded,
        "music": state.music,
        "engine": state.config["engine"],
    }
