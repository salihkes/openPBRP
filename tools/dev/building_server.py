"""Runs a throwaway game server with the building tools on, on copies of the real content."""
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
from server.core import config  # noqa: E402
from server.core.paths import Folders  # noqa: E402
from server.main import build  # noqa: E402

PLUGIN = "build"
PASSWORD = "correct horse battery staple"
CHEAP_HASH = {"time_cost": 1, "memory_kib": 8, "parallelism": 1}
MANY_REGISTRATIONS = [1000, 86400]
# Everyone arrives on the same spot, so a run that clicks on the screen finds what it expects.
STEADY_SPAWN = {"scatter": 0.0}
# The real content is copied, never linked: nothing a run does may reach the project's own files.
COPIED = ("blobs", "flags")
UNBUILT_PACK = {"kind": "code", "sha256": "0" * 64, "size": 1, "required": False}
USAGE = """
  building_server.py serve FOLDER PORT          settings, accounts and parts live in FOLDER
  building_server.py register PORT NAME...      accounts with the test password
  building_server.py admin FOLDER role NAME builder
then, from client/:
  $GODOT --path . --script res://tests/build/run_build.gd -- --server=http://127.0.0.1:PORT \\
      --name=NAME
"""


def folders_at(base):
    return Folders(config=base / "config", data=base / "data", assets=base / "assets")


def prepare(base, port):
    """Writes the folder's settings and copies the real content into it."""
    folders = folders_at(base)
    for folder in (folders.config, folders.data, folders.assets):
        folder.mkdir(parents=True, exist_ok=True)
    shutil.copy(Folders().config / config.TEMPLATE, folders.config / config.TEMPLATE)
    personal = {
        "port": port, "plugins": [PLUGIN], "origins": [f"http://127.0.0.1:{port}"],
        "argon2": CHEAP_HASH, "rate_limits": {"registrations_per_ip": MANY_REGISTRATIONS},
        "spawn": STEADY_SPAWN,
    }
    (folders.config / config.PERSONAL).write_text(json.dumps(personal))
    for name in COPIED:
        _copy_content(Folders().assets / name, folders.assets / name)
    _list_plugin_pack(folders.assets)
    return folders


def _copy_content(real, own):
    """Fills `own` with copies of the files in `real`; a link left by an older run is dropped."""
    if own.is_symlink():
        own.unlink()
    shutil.copytree(real, own, dirs_exist_ok=True)


def _list_plugin_pack(assets):
    """Copies the real list of packs with the plugin's added, so a client is told of it."""
    manifest = json.loads((Folders().assets / "manifest.json").read_text())
    manifest["packs"].setdefault(PLUGIN, UNBUILT_PACK)
    (assets / "manifest.json").write_text(json.dumps(manifest))


def serve(base, port):
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(name)s: %(message)s")
    folders = prepare(base, port)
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
        serve(Path(args.rest[0]), int(args.rest[1]))
    elif args.command == "register":
        register(int(args.rest[0]), args.rest[1:])
    else:
        admin.main(args.rest[1:], folders_at(Path(args.rest[0])))


if __name__ == "__main__":
    main(sys.argv[1:])
