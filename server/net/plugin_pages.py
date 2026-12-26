"""A plugin's own pages under /api/plugin/<id>/<path>, for signed-in accounts only."""

from dataclasses import dataclass
from functools import partial

from aiohttp import web

from server.accounts import session
from server.core.checker import FREE_OBJECT
from server.core.state import STATE
from server.net.replies import Refusal, read_body, reply

ROUTE = "/api/plugin/{id}/{path:.*}"


@dataclass(frozen=True)
class Call:
    """One request to a plugin's page, as its handler sees it."""

    name: str
    role: str
    method: str
    path: str
    query: dict
    body: dict | None


def routes():
    return [web.get(ROUTE, page), web.post(ROUTE, page)]


async def page(request):
    state = request.app[STATE]
    account = session.require_account(request)
    path = "/" + request.match_info["path"]
    found = state.plugins.page(request.match_info["id"], request.method, path)
    if found is None:
        raise Refusal(404, "No such page.")
    body = await _body(request, state.contract) if request.method == "POST" else None
    call = Call(account["name"], account["role"], request.method, path, dict(request.query), body)
    status, data = await state.plugins.serve(*found, call)
    return reply(data, status)


async def _body(request, rules):
    return await read_body(request, partial(rules.check, FREE_OBJECT))
