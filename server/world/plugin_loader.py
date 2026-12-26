"""Reads a plugin's server half from its folder and refuses one that is not fit to run."""

import importlib.util
import inspect
import json
import re
import sys
from dataclasses import dataclass

from server.core.checker import Checker, Invalid
from server.world.plugin_host import PluginError

ENTRY = "__init__.py"
SPEC_FILE = "messages.json"
PACKAGE = "server.plugins"
SIDES = ("client", "server")
SPEC_KEYS = {"types", *SIDES}
MESSAGE_KEYS = {"fields", "about"}
HOOKS = ("start", "stop", "on_join", "on_leave", "on_message")
METHODS = ("GET", "POST")
PAGE_PATH = re.compile(r"(/[a-z0-9_.-]+){1,8}")


@dataclass(frozen=True)
class Spec:
    """A plugin's messages: the fields of each, by side and name, and what checks them."""

    checker: Checker
    client: dict
    server: dict


def read_spec(folder, rules):
    try:
        written = json.loads((folder / SPEC_FILE).read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise PluginError(f"{SPEC_FILE} cannot be read: {error}") from error
    if not isinstance(written, dict) or set(written) - SPEC_KEYS:
        raise PluginError(f"{SPEC_FILE} may hold only types, client and server")
    types = written.get("types", {})
    if not isinstance(types, dict) or types.keys() & rules.types.keys():
        raise PluginError(f"{SPEC_FILE}: types must be new names")
    key = re.compile(rules.types["key"]["pattern"])
    try:
        checker = Checker({**rules.types, **types})
        sides = [_messages(checker, written.get(side, {}), side, key) for side in SIDES]
    except Invalid as error:
        raise PluginError(f"{SPEC_FILE}: {error}") from error
    return Spec(checker, *sides)


def _messages(checker, written, side, key):
    """The fields of each message of one side, by name."""
    if not isinstance(written, dict):
        raise Invalid(f"{side} is not an object")
    fields = {}
    for name, message in written.items():
        if not key.fullmatch(name) or not isinstance(message, dict) or set(message) - MESSAGE_KEYS:
            raise Invalid(f"{side} message {name!r} is unreadable")
        checker.lint({"object": message.get("fields")}, f"{side} {name}")
        fields[name] = message["fields"]
    return fields


def load_package(plugin_id, folder):
    """Runs the plugin's package afresh and returns its module."""
    name = f"{PACKAGE}.{plugin_id}"
    for loaded in [known for known in sys.modules if known.startswith(name + ".")]:
        del sys.modules[loaded]
    spec = importlib.util.spec_from_file_location(
        name, folder / ENTRY, submodule_search_locations=[str(folder)]
    )
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    try:
        spec.loader.exec_module(module)
    except Exception as error:
        del sys.modules[name]
        raise PluginError(f"cannot be loaded: {error!r}") from error
    return module


def make(module, host):
    """What the plugin's create(host) returns, once its hooks are seen to be async functions."""
    create = getattr(module, "create", None)
    if not callable(create):
        raise PluginError("has no create(host)")
    try:
        made = create(host)
    except PluginError:
        raise
    except Exception as error:
        raise PluginError(f"create failed: {error!r}") from error
    if made is None:
        raise PluginError("create(host) returned nothing")
    for hook in HOOKS:
        if hasattr(made, hook) and not inspect.iscoroutinefunction(getattr(made, hook)):
            raise PluginError(f"{hook} must be an async function")
    return made


def pages_of(made):
    """The plugin's page handlers by (method, path)."""
    try:
        listed = list(made.routes()) if hasattr(made, "routes") else []
    except Exception as error:
        raise PluginError(f"routes failed: {error!r}") from error
    pages = {}
    for route in listed:
        method, path, handler = route if _is_triple(route) else (None, None, None)
        fit = method in METHODS and isinstance(path, str) and PAGE_PATH.fullmatch(path)
        if not fit or not inspect.iscoroutinefunction(handler) or (method, path) in pages:
            raise PluginError(f"route {route!r} is unusable or listed twice")
        pages[(method, path)] = handler
    return pages


def _is_triple(route):
    return isinstance(route, (tuple, list)) and len(route) == 3
