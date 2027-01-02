"""PUT /visit/file/<name>: another game sends one file for its visitors, under a signed grant."""

import asyncio
import time

from server.core.state import STATE
from server.net import passes
from server.net.received import Unfit
from server.net.replies import Refusal, reply

ROUTE = "/visit/file/{name}"
PASS_HEADER = "Authorization"
PASS_SCHEME = "Bearer "
CHUNK = 1 << 16


def carried_pass(request):
    """The pass or grant the request carries, or an empty string."""
    carried = request.headers.get(PASS_HEADER, "")
    if not carried.startswith(PASS_SCHEME) or passes.is_too_long(carried):
        return ""
    return carried.removeprefix(PASS_SCHEME)


async def take(request):
    state = request.app[STATE]
    if not state.gates:
        raise Refusal(404, "Visiting is off.")
    granted = state.gates.file(carried_pass(request), time.time())
    if granted is None or granted[0] != request.match_info["name"]:
        raise Refusal(403, "That grant is not good.")
    name, size = granted
    if state.received.has(name):
        return reply({"file": name})
    reason = state.received.refusal(name, size)
    if reason:
        raise Refusal(413, reason)
    content = await _content(request, size)
    try:
        await asyncio.to_thread(state.received.keep, name, content)
    except Unfit as unfit:
        raise Refusal(400, f"That file is not fit: {unfit}.") from None
    return reply({"file": name}, 201)


async def _content(request, size):
    """The request's body, which must be exactly as long as the grant says."""
    parts, length = [], 0
    async for part in request.content.iter_chunked(CHUNK):
        length += len(part)
        if length > size:
            raise Refusal(413, "That is more than the grant allows.")
        parts.append(part)
    if length != size:
        raise Refusal(400, "That is less than the grant says.")
    return b"".join(parts)
