"""What the site says about itself under /api: its status and the flags it offers."""

from aiohttp import web

from server.core.state import STATE
from server.net.replies import reply


def routes():
    return [
        web.get("/api/status", status),
        web.get("/api/flags", flags),
    ]


async def status(request):
    state = request.app[STATE]
    return reply({
        "title": state.config["title"],
        "online": len(state.world.players),
        "capacity": state.config["capacity"],
        "build": state.page_build.served(),
    })


async def flags(request):
    return reply({"flags": request.app[STATE].flags.listing()})
