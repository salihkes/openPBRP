"""The deployment's settings: config/server.example.json, overridden by config/server.json."""

import json

TEMPLATE = "server.example.json"
PERSONAL = "server.json"
MAX_CAPACITY = 4096


def load(folder):
    """The settings as a dictionary; a key the template does not know is refused."""
    settings = read(folder / TEMPLATE)
    personal = folder / PERSONAL
    if personal.exists():
        overlay(settings, read(personal), PERSONAL)
    limit_capacity(settings)
    return settings


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def limit_capacity(settings):
    settings["capacity"] = max(1, min(int(settings["capacity"]), MAX_CAPACITY))


def overlay(settings, changes, where):
    """Lays `changes` over `settings`; `where` names their source when a key is refused."""
    for key, value in changes.items():
        if key not in settings:
            raise SystemExit(f"{where}: unknown setting {key}")
        if isinstance(settings[key], dict) and isinstance(value, dict):
            overlay(settings[key], value, f"{where}: {key}")
        else:
            settings[key] = value
