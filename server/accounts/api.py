"""The account calls under /api: register, sign in, recover, change password and sign out."""

import math

from aiohttp import web

from server.accounts import session
from server.accounts.moderation import ban_text
from server.accounts.store import RESERVED_NAMES
from server.core.state import BODY, CLIENT_IP, STATE
from server.net.replies import Refusal, reply

EVERYONE = "everyone"
NAME_TAKEN = "That name is taken."
WRONG_SIGN_IN = "Wrong name or password."
WRONG_RECOVERY = "Wrong name or recovery code."
WRONG_PASSWORD = "Wrong password."
PASSWORD_IS_NAME = "The password must not be your name."
TOO_MANY = "Too many attempts. Try again later."


def routes():
    return [
        web.post("/api/register", register),
        web.post("/api/login", login),
        web.post("/api/recover", recover),
        web.post("/api/password", change_password),
        web.post("/api/logout", logout),
        web.get("/api/me", me),
    ]


def _limit(state, limit, key):
    wait = state.limits[limit].wait(key)
    if wait > 0:
        raise Refusal(429, TOO_MANY, math.ceil(wait))


def _limit_caller(request):
    """Counts one attempt against the caller's address and, if that allows it, against everyone."""
    state = request.app[STATE]
    _limit(state, "attempts_per_ip", request[CLIENT_IP])
    _limit(state, "attempts_total", EVERYONE)


def _limit_guess(request, name):
    """Counts one guess at an account's secret, against the caller and against the account."""
    _limit_caller(request)
    _limit(request.app[STATE], "attempts_per_account", name.lower())


def _check_new_password(name, password):
    if password.lower() == name.lower():
        raise Refusal(400, PASSWORD_IS_NAME)


def _signed_in(request, account_id, data):
    """A reply that also starts a session for the account."""
    response = reply(data)
    session.start(request, response, account_id)
    return response


async def register(request):
    state, body = request.app[STATE], request[BODY]
    name = body["name"]
    _limit_caller(request)
    _check_new_password(name, body["password"])
    if name.lower() in RESERVED_NAMES or state.accounts.by_name(name) is not None:
        raise Refusal(409, NAME_TAKEN)
    _limit(state, "registrations_per_ip", request[CLIENT_IP])
    account_id = state.accounts.create(name, await state.passwords.hash(body["password"]))
    if account_id is None:
        raise Refusal(409, NAME_TAKEN)
    state.accounts.set_last_ip(account_id, request[CLIENT_IP])
    codes = state.recovery.fresh(account_id)
    return _signed_in(request, account_id, {"name": name, "recovery_codes": codes})


async def login(request):
    state, body = request.app[STATE], request[BODY]
    _limit_guess(request, body["name"])
    account = state.accounts.by_name(body["name"])
    stored = account["password_hash"] if account else None
    if not await state.passwords.matches(stored, body["password"]):
        raise Refusal(401, WRONG_SIGN_IN)
    ban = state.moderation.ban_of(account["id"])
    if ban is not None:
        raise Refusal(403, ban_text(ban))
    if state.passwords.is_stale(stored):
        state.accounts.set_password(account["id"], await state.passwords.hash(body["password"]))
    state.accounts.set_last_ip(account["id"], request[CLIENT_IP])
    return _signed_in(request, account["id"], {"name": account["name"], "role": account["role"]})


async def recover(request):
    state, body = request.app[STATE], request[BODY]
    _limit_guess(request, body["name"])
    _check_new_password(body["name"], body["password"])
    password_hash = await state.passwords.hash(body["password"])
    account = state.accounts.by_name(body["name"])
    if account is None or not state.recovery.use(account["id"], body["code"]):
        raise Refusal(401, WRONG_RECOVERY)
    state.accounts.set_password(account["id"], password_hash)
    state.sessions.end_all(account["id"])
    for server in state.site:
        server.world.kick(account["id"], "Your password was changed.")
    codes = state.recovery.fresh(account["id"])
    return _signed_in(request, account["id"], {"name": account["name"], "recovery_codes": codes})


async def change_password(request):
    state, body = request.app[STATE], request[BODY]
    account = session.require_account(request)
    _limit_guess(request, account["name"])
    _check_new_password(account["name"], body["password"])
    if not await state.passwords.matches(account["password_hash"], body["old"]):
        raise Refusal(403, WRONG_PASSWORD)
    state.accounts.set_password(account["id"], await state.passwords.hash(body["password"]))
    state.sessions.end_all(account["id"], keep=session.token_of(request))
    return reply({})


async def logout(request):
    response = reply({})
    session.end(request, response)
    return response


async def me(request):
    account = session.require_account(request)
    response = reply({"name": account["name"], "role": account["role"]})
    session.keep(request, response, session.token_of(request))
    return response
