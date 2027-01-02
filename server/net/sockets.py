"""The two sockets: /ws for a signed-in player and /observe for a read-only watcher."""

import asyncio
import time

from aiohttp import WSMsgType, web

from server.accounts import session
from server.accounts.moderation import ban_text
from server.core import contract
from server.core.limits import Window
from server.core.state import CLIENT_IP, STATE
from server.net.link import Link
from server.net.replies import Refusal
from server.net.visit_files import carried_pass
from server.world.world import KICK, notice

HEARTBEAT_SECONDS = 20
IDLE_SECONDS = 60
CLOSE_SECONDS = 5
FLOOD_FRAMES = 120
FLOOD_SECONDS = 2
BUILD_QUERY = "v"
UPDATED = "The game was updated. Reload the page to get the new version."


async def play(request):
    state = request.app[STATE]
    account = session.require_session(request)
    return await _serve(
        request,
        state.seats["players"],
        lambda: _player_refusal(state, account, request.query.get(BUILD_QUERY)),
        lambda link: _play(state, link, account),
    )


async def observe(request):
    state = request.app[STATE]
    if not state.config["observers"]:
        raise Refusal(404, "Watching is off.")
    return await _serve(
        request,
        state.seats["observers"],
        lambda: _observer_refusal(state),
        lambda link: _observe(state, link),
    )


async def visit(request):
    """A player of another game, let in by the pass their own server signed for them."""
    state = request.app[STATE]
    if not state.gates:
        raise Refusal(404, "Visiting is off.")
    name = state.gates.visitor(carried_pass(request), time.time())
    if name is None:
        raise Refusal(403, "That pass is not good.")
    account = await _visitor_account(state, name)
    return await _serve(
        request,
        state.seats["visitors"],
        lambda: _player_refusal(state, account, request.query.get(BUILD_QUERY)),
        lambda link: _play(state, link, account),
    )


async def _visitor_account(state, name):
    """The account kept for a visitor, made on their first visit; nobody can sign in to it."""
    account = state.accounts.by_name(name)
    if account is None:
        state.accounts.create(name, await asyncio.to_thread(state.passwords.unusable))
        account = state.accounts.by_name(name)
    return account


def _player_refusal(state, account, build):
    ban = state.moderation.ban_of(account["id"])
    if ban is not None:
        return ban_text(ban)
    if state.page_build.is_stale(build):
        return UPDATED
    if state.world.is_full(account["id"]):
        return "The server is full."
    return ""


def _observer_refusal(state):
    if len(state.world.observers) >= state.config["max_observers"]:
        return "The gallery is full."
    return ""


async def _serve(request, seats, refusal, visit):
    """Upgrades the request and runs `visit` on its link, unless `refusal` gives a reason not to."""
    state, ip = request.app[STATE], request[CLIENT_IP]
    socket = web.WebSocketResponse(
        heartbeat=HEARTBEAT_SECONDS,
        max_msg_size=state.contract.limits["frame_bytes"],
        compress=False,
    )
    await socket.prepare(request)
    link = Link(request, socket, state.config["send_queue"])
    seated = seats.take(ip)
    try:
        reason = refusal() if seated else "Too many connections from your address."
        if reason:
            link.send(notice(reason, KICK))
        else:
            await visit(link)
    finally:
        if seated:
            seats.free(ip)
        link.close()
        await link.wait_closed(CLOSE_SECONDS)
    return socket


async def _next_text(socket, idle_seconds):
    """The next text frame; None on anything else, on close and on too long a silence."""
    try:
        message = await socket.receive(timeout=idle_seconds)
    except asyncio.TimeoutError:
        return None
    return message.data if message.type is WSMsgType.TEXT else None


def _frame(state, text):
    """The checked message in `text`, or None when the frame breaks the contract."""
    if len(text.encode()) > state.contract.limits["frame_bytes"]:
        return None
    try:
        frame = state.contract.frame(text, contract.FROM_CLIENT)
        state.plugins.check(frame)
    except contract.Invalid:
        return None
    return frame


async def _play(state, link, account):
    player = state.world.enter(account["id"], link)
    try:
        await _listen(state, link.socket, player)
    finally:
        state.world.remove(player)


async def _listen(state, socket, player):
    """Hands the player's frames to the world until one breaks the rules or the socket ends."""
    flood = Window(FLOOD_FRAMES, FLOOD_SECONDS)
    while (text := await _next_text(socket, IDLE_SECONDS)) is not None:
        frame = _frame(state, text)
        if frame is None or not flood.allow(time.monotonic()):
            return
        state.world.receive(player, frame)


async def _observe(state, link):
    state.world.watch(link)
    try:
        await _next_text(link.socket, None)
    finally:
        state.world.unwatch(link)
