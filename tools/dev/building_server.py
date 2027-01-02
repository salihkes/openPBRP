"""Runs a throwaway game server with plugins on, on copies of the real content."""
import argparse
import json
import logging
import shutil
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

from aiohttp import web  # noqa: E402

from server import admin  # noqa: E402
from server.core import config, directory  # noqa: E402
from server.core.paths import Folders  # noqa: E402
from server.main import build  # noqa: E402

PLUGINS = ["build"]
# Given among the plugins, the server shows the real server's own map in place of the template's.
REAL_MAP = "--real-map"
MAP_KEYS = ("body", "radius", "spawn")
# Given among the plugins with an id, it shows one of the real site's servers: map, flags and looks.
SERVER = "--server="
SERVER_KEYS = ("body", "radius", "spawn", "locations", "pads", "default_flag")
PASSWORD = "correct horse battery staple"
CHEAP_HASH = {"time_cost": 1, "memory_kib": 8, "parallelism": 1}
MANY_REGISTRATIONS = [1000, 86400]
# Everyone arrives on the same spot, so a run that clicks on the screen finds what it expects.
STEADY_SPAWN = {"scatter": 0.0}
# The real content is copied, never linked: nothing a run does may reach the project's own files.
BLOBS, FLAGS = "blobs", "flags"
UNBUILT_PACK = {"kind": "code", "sha256": "0" * 64, "size": 1, "required": False}
USAGE = """
  building_server.py serve FOLDER PORT [PLUGIN...] [--real-map | --server=ID]
                                                settings, accounts and parts live in FOLDER;
                                                the building tools unless plugins are named
  building_server.py register PORT NAME...      accounts with the test password
  building_server.py admin FOLDER role NAME builder
then, from client/:
  $GODOT --path . --script res://tests/build/run_build.gd -- --server=http://127.0.0.1:PORT \\
      --name=NAME
"""


def folders_at(base):
    return Folders(config=base / "config", data=base / "data", assets=base / "assets")


def prepare(base, port, plugins):
    """Writes the folder's settings and copies the real content into it."""
    folders = folders_at(base)
    for folder in (folders.config, folders.data, folders.assets):
        folder.mkdir(parents=True, exist_ok=True)
    shutil.copy(Folders().config / config.TEMPLATE, folders.config / config.TEMPLATE)
    personal = {
        "port": port, "plugins": plugins, "origins": [f"http://127.0.0.1:{port}"],
        "argon2": CHEAP_HASH, "rate_limits": {"registrations_per_ip": MANY_REGISTRATIONS},
        "spawn": STEADY_SPAWN,
    }
    assets = Folders().assets
    if REAL_MAP in plugins:
        personal.update(_real_map())
    for choice in plugins:
        if choice.startswith(SERVER):
            settings, assets = _real_server(choice.removeprefix(SERVER))
            personal.update(settings)
    personal["plugins"] = [plugin for plugin in plugins if not plugin.startswith("--")]
    (folders.config / config.PERSONAL).write_text(json.dumps(personal))
    _copy_content(Folders().assets / BLOBS, folders.assets / BLOBS)
    _copy_content(assets / FLAGS, folders.assets / FLAGS)
    _list_plugin_packs(assets, folders.assets, personal["plugins"])
    return folders


def _real_map():
    """The map the real server shows and where players arrive on it, all on one spot."""
    real = config.load(Folders().config)
    return {key: real[key] for key in MAP_KEYS} | {"spawn": real["spawn"] | STEADY_SPAWN}


def _real_server(server_id):
    """The map, arrivals and looks of one of the real site's servers, and where its assets are."""
    real = Folders()
    listed = directory.load(real.config, config.load(real.config))
    for index, (row, settings) in enumerate(listed):
        if row["id"] == server_id:
            own = {key: settings[key] for key in SERVER_KEYS if key in settings}
            return own, real.for_world(server_id).assets if index else real.assets
    raise SystemExit(f"the site has no server {server_id}")


def _copy_content(real, own):
    """Fills `own` with copies of the files in `real`; a link left by an older run is dropped."""
    if own.is_symlink():
        own.unlink()
    shutil.copytree(real, own, dirs_exist_ok=True)


def _list_plugin_packs(real, assets, plugins):
    """Copies the real list of packs with the plugins' added, so a client is told of them."""
    manifest = json.loads((real / "manifest.json").read_text())
    for plugin in plugins:
        manifest["packs"].setdefault(plugin, UNBUILT_PACK)
    (assets / "manifest.json").write_text(json.dumps(manifest))


def serve(base, port, plugins):
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(name)s: %(message)s")
    folders = prepare(base, port, plugins)
    app = build(config.load(folders.config), folders)
    web.run_app(app, host="127.0.0.1", port=port, access_log=None, print=None)


def register(port, names):
    for name in names:
        print(name, _register(f"http://127.0.0.1:{port}", name))


def _register(origin, name):
    """The status the server answers a registration with."""
    body = json.dumps({"name": name, "password": PASSWORD}).encode()
    headers = {"Content-Type": "application/json", "Origin": origin}
    request = urllib.request.Request(origin + "/api/register", data=body, headers=headers)
    try:
        with urllib.request.urlopen(request) as reply:
            return reply.status
    except urllib.error.HTTPError as error:
        return error.code


def main(arguments):
    parser = argparse.ArgumentParser(description=__doc__, usage=USAGE)
    parser.add_argument("command", choices=("serve", "register", "admin"))
    parser.add_argument("rest", nargs=argparse.REMAINDER)
    args = parser.parse_args(arguments)
    if len(args.rest) < 2:
        parser.error("too few arguments")
    if args.command == "serve":
        serve(Path(args.rest[0]), int(args.rest[1]), args.rest[2:] or PLUGINS)
    elif args.command == "register":
        register(int(args.rest[0]), args.rest[1:])
    else:
        admin.main(args.rest[1:], folders_at(Path(args.rest[0])))


if __name__ == "__main__":
    main(sys.argv[1:])
