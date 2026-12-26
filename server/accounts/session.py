"""The sign-in cookie: starts, reads and ends browser sessions."""

from server.accounts.moderation import ban_text
from server.accounts.session_store import SESSION_SECONDS
from server.core.state import IS_HTTPS, STATE
from server.net.replies import Refusal

COOKIE = "opbrp_session"
LONGEST_TOKEN = 128


def token_of(request):
    token = request.cookies.get(COOKIE, "")
    return token if len(token) <= LONGEST_TOKEN else ""


def require_session(request):
    """The account the request's session belongs to; callers without one are refused."""
    state, token = request.app[STATE], token_of(request)
    owner = state.sessions.owner(token) if token else None
    account = state.accounts.by_id(owner) if owner is not None else None
    if account is None:
        raise Refusal(401, "Sign in first.")
    return account


def require_account(request):
    """The signed-in account; banned accounts are refused too."""
    account = require_session(request)
    ban = request.app[STATE].moderation.ban_of(account["id"])
    if ban is not None:
        raise Refusal(403, ban_text(ban))
    return account


def _flags(request):
    secure = request.get(IS_HTTPS, False) or request.app[STATE].config["secure_cookies"]
    return {"path": "/", "httponly": True, "samesite": "Strict", "secure": secure}


def keep(request, response, token):
    response.set_cookie(COOKIE, token, max_age=SESSION_SECONDS, **_flags(request))


def start(request, response, account_id):
    keep(request, response, request.app[STATE].sessions.start(account_id))


def end(request, response):
    token = token_of(request)
    if token:
        request.app[STATE].sessions.end(token)
    response.del_cookie(COOKIE, **_flags(request))
