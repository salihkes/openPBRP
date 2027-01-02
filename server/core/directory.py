"""The servers this site offers: config/servers.json, each with its own changes to the settings."""

import copy
import re

from server.core import config

FILE = "servers.json"
SERVER_ID = re.compile(r"[a-z][a-z0-9_]{0,31}")
# The site answers these paths itself, so no server may be named after them.
RESERVED_IDS = frozenset({"api", "assets", "observe", "play", "visit", "ws"})
OWN_SETTINGS = frozenset({
    "body", "capacity", "default_flag", "engine", "locations", "pads", "plugins", "radius",
    "spawn", "visitors",
})


def load(folder, settings):
    """Each listed server's row and settings, the main one first; empty when none are listed."""
    path = folder / FILE
    if not path.exists():
        return []
    rows = config.read(path)
    if not isinstance(rows, list) or not rows:
        raise SystemExit(f"{FILE}: needs at least one server")
    _refuse_unfit_ids([row.get("id", "") for row in rows])
    if not all(row.get("title") for row in rows):
        raise SystemExit(f"{FILE}: every server needs a title")
    if rows[0].get("settings"):
        raise SystemExit(f"{FILE}: the first server takes its settings from {config.PERSONAL}")
    return [(row, _settings_of(row, settings)) for row in rows]


def _refuse_unfit_ids(ids):
    for server_id in ids:
        if not SERVER_ID.fullmatch(server_id) or server_id in RESERVED_IDS:
            raise SystemExit(f"{FILE}: {server_id!r} cannot be a server's id")
    if len(set(ids)) != len(ids):
        raise SystemExit(f"{FILE}: two servers share an id")


def _settings_of(row, settings):
    """A copy of the site's settings with this server's own laid over them."""
    changes = row.get("settings", {})
    where = f"{FILE}: {row['id']}"
    unknown = changes.keys() - OWN_SETTINGS
    if unknown:
        raise SystemExit(f"{where}: may not set {', '.join(sorted(unknown))}")
    own = copy.deepcopy(settings)
    config.overlay(own, changes, where)
    config.limit_capacity(own)
    return own
