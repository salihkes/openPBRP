"""Makes a project folder that starts the native client with what a server asks of the engine."""

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

from server.core import config, directory  # noqa: E402
from server.core.checker import Invalid  # noqa: E402
from server.core.contract import Contract  # noqa: E402
from server.core.paths import Folders  # noqa: E402

USAGE = """
    .venv/bin/python tools/dev/engine_twin.py SERVER
    .venv/bin/python tools/dev/engine_twin.py NAME=NUMBER [NAME=NUMBER ...]

SERVER is the id of a server in server/config/servers.json; a NAME is one the contract lists
under engine, as lights_per_object is. Prints a folder to give Godot as --path in place of
client: it holds links to everything in client and a settings file of its own, which the engine
reads when it starts. Nothing in client is written.
"""
ENGINE = "engine"
CLIENT = "client"
OUTPUT = "output"
SETTINGS_FILE = "override.cfg"


def asked_of(arguments, folders):
    """What the engine is to start with: a server's own, or the engine's with what is named."""
    settings = config.load(folders.config)
    if len(arguments) == 1 and "=" not in arguments[0]:
        servers = {row["id"]: own for row, own in directory.load(folders.config, settings)}
        if arguments[0] not in servers:
            raise SystemExit(f"{arguments[0]} is not a server of {directory.FILE}")
        return servers[arguments[0]][ENGINE]
    asked = dict(settings[ENGINE])
    for argument in arguments:
        name, _, number = argument.partition("=")
        asked[name] = int(number) if number.isdecimal() else number
    return asked


def settings_text(asked, names):
    """The lines of the engine's settings file, each under the section its setting belongs to."""
    lines = []
    for name, value in asked.items():
        section, _, key = names[name].partition("/")
        lines.append(f"[{section}]\n\n{key}={value}\n")
    return "\n".join(lines)


def link(target, place):
    if not place.is_symlink():
        place.symlink_to(target, target_is_directory=target.is_dir())


def make(root, asked, names):
    """The twin of root's client folder, beside links to the folders the client reads."""
    label = "-".join(f"{name}_{value}" for name, value in sorted(asked.items()))
    twin = root / OUTPUT / ENGINE / label
    (twin / CLIENT).mkdir(parents=True, exist_ok=True)
    for entry in root.iterdir():
        if entry.name not in (CLIENT, OUTPUT) and not entry.name.startswith("."):
            link(entry, twin / entry.name)
    for entry in (root / CLIENT).iterdir():
        if entry.name != SETTINGS_FILE:
            link(entry, twin / CLIENT / entry.name)
    (twin / CLIENT / SETTINGS_FILE).write_text(settings_text(asked, names), encoding="utf-8")
    return twin / CLIENT


def main():
    arguments = sys.argv[1:]
    if not arguments or arguments[0] in ("-h", "--help"):
        raise SystemExit(USAGE)
    folders = Folders()
    asked = asked_of(arguments, folders)
    try:
        Contract(folders.contract).check(ENGINE, asked, ENGINE)
    except Invalid as error:
        raise SystemExit(str(error)) from error
    names = json.loads(folders.contract.read_text(encoding="utf-8"))[ENGINE]["settings"]
    print(make(ROOT, asked, names))


if __name__ == "__main__":
    main()
