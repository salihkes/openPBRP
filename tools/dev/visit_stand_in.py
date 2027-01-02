"""A throwaway server that another game's players can visit, with a scripted player of its own."""

import asyncio
import json
import math
import shutil
import socket
import sys
import tempfile
from pathlib import Path

import aiohttp
from aiohttp import web

from server.core import config, directory
from server.core.paths import Folders
from server.main import build

USAGE = """\
.venv/bin/python -m tools.dev.visit_stand_in PUBLIC_KEY.pem [--mark=other] [--world=SERVER]
                                             [--port=N] [--plugins=a,b]

The server runs on temporary folders with the gate plugin, at 127.0.0.1. --world gives it the
map and signed content of one of the site's own servers, --plugins further plugins of that
server. What its player sees is printed, a line of JSON each; the first gives the address.

Lines on standard input steer the player:
  say TEXT          a chat line or a command
  move X Y Z YAW    walk there; "arrived" or "taken" is printed
  look FLAG [MOOD]  change look
  ask NAME [JSON]   send a gate message
  quit              stop; without it the server runs on when the input ends
"""
MARK_ARGUMENT = "--mark="
WORLD_ARGUMENT = "--world="
PORT_ARGUMENT = "--port="
PLUGINS_ARGUMENT = "--plugins="
PLUGIN_DATA = "plugins"
WORLD_KEYS = ("body", "radius", "spawn", "locations", "pads", "default_flag")
LISTING = ("manifest.json", "manifest.sig")
KEY_FILE = "visitors.pub"
LOCAL_NAME = "Web_Player"
PASSWORD = "a throwaway passphrase"
CHEAP_HASH = {"time_cost": 1, "memory_kib": 8, "parallelism": 1}
GATE = "gate"
SPEED_KEY = web.AppKey("max_speed", float)
# A walk keeps under the speed and the moves a second the server allows any player.
WALK_SHARE = 0.6
STEP_SECONDS = 0.125
# Without --world: a bare planet, with the player standing on its north pole.
RADIUS = 1280.0
SPAWN = {"latitude": 90.0, "longitude": 0.0, "altitude": 1.0, "scatter": 0.0, "heading": 0.0}


def say(event, **fields):
    print(json.dumps({"event": event, **fields}), flush=True)


def free_port():
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def world_settings(real, world):
    """The map and places of one of the site's servers."""
    for row, settings in directory.load(real.config, config.load(real.config)):
        if row["id"] == world:
            return {key: settings[key] for key in WORLD_KEYS}
    raise SystemExit(f"no server named {world}")


def link_content(real, world, assets):
    """Gives the stand-in the server's signed list, and links its flags and the site's content."""
    (assets / "blobs").symlink_to(real.assets / "blobs", target_is_directory=True)
    own = real.for_world(world).assets
    for name in LISTING:
        shutil.copy(own / name, assets / name)
    if (own / "flags").is_dir():
        (assets / "flags").symlink_to(own / "flags", target_is_directory=True)
    else:
        (assets / "flags").mkdir()


def copy_plugin_settings(real, world, data, plugins):
    """Gives each further plugin the files it keeps for that server, as copies."""
    for plugin_id in plugins:
        kept = real.for_world(world).data / PLUGIN_DATA / plugin_id
        if kept.is_dir():
            shutil.copytree(kept, data / PLUGIN_DATA / plugin_id)


def make_app(root, key_file, mark, origin, port, world, plugins=()):
    real = Folders()
    folders = Folders(config=root / "config", data=root / "data", assets=root / "assets",
                      plugins=real.plugins, web=root / "web")
    for folder in (folders.config, folders.data, folders.assets, folders.web):
        folder.mkdir(parents=True)
    if world:
        link_content(real, world, folders.assets)
        copy_plugin_settings(real, world, folders.data, plugins)
    else:
        (folders.assets / "flags").mkdir()
    shutil.copy(real.config / config.TEMPLATE, folders.config / config.TEMPLATE)
    shutil.copy(key_file, folders.config / KEY_FILE)
    settings = config.load(folders.config)
    # Plugins are not part of this repository: without gate a visitor is still let in, unseen.
    enabled = [*plugins, *([GATE] if (real.plugins / GATE).is_dir() else [])]
    if GATE not in enabled:
        print("the gate plugin is not here: visitors enter, but nothing of theirs is relayed",
              file=sys.stderr)
    settings.update(origins=[origin], port=port, argon2=CHEAP_HASH, plugins=enabled,
                    visitors=[{"mark": mark, "key": KEY_FILE}], radius=RADIUS, spawn=SPAWN)
    if world:
        settings.update(world_settings(real, world))
    app = build(settings, folders)
    app[SPEED_KEY] = settings["max_speed"]
    return app


async def walk(wire, me, target, yaw, speed):
    """Walks the player to a place in steps the server accepts: one far move it sends back."""
    me["taken"] = False
    step = speed * WALK_SHARE * STEP_SECONDS
    while (left := math.dist(me["p"], target)) > step and not me["taken"]:
        share = step / left
        ahead = [a + (b - a) * share for a, b in zip(me["p"], target, strict=True)]
        # Along the ground, not through it: the height eases from here to there.
        height = math.hypot(*me["p"]) + (math.hypot(*target) - math.hypot(*me["p"])) * share
        me["p"] = [part * height / math.hypot(*ahead) for part in ahead]
        await wire.send_json({"t": "move", "p": me["p"], "yaw": yaw, "s": 1})
        await asyncio.sleep(STEP_SECONDS)
    if me["taken"]:
        say("taken", p=me["p"])
        return
    me["p"] = list(target)
    await wire.send_json({"t": "move", "p": me["p"], "yaw": yaw, "s": 1})
    say("arrived", p=me["p"])


def frame_for(verb, rest):
    """The message a line on standard input stands for, or None."""
    first, _, more = rest.partition(" ")
    if verb == "say":
        return {"t": "chat", "text": rest}
    if verb == "look":
        look = {"flag": first, "shape": "auto", "mood": more or "neutral", "items": []}
        return {"t": "look", "look": look}
    if verb == "ask":
        return {"t": "plugin", "id": GATE, "name": first, "data": json.loads(more or "{}")}
    return None


async def steer(wire, me, speed):
    """Does what the lines on standard input say, until "quit" or the input ends."""
    loop = asyncio.get_running_loop()
    while line := await loop.run_in_executor(None, sys.stdin.readline):
        verb, _, rest = line.strip().partition(" ")
        if verb == "quit":
            return
        if verb == "move":
            *target, yaw = (float(part) for part in rest.split())
            me["walk"].cancel()
            me["walk"] = asyncio.create_task(walk(wire, me, target, yaw, speed))
        if frame := frame_for(verb, rest):
            await wire.send_json(frame)
    # With nobody steering, the server runs until it is stopped.
    await asyncio.Event().wait()


def keep_place(me, frame):
    """Where the server says the player stands: as it arrives, and when it is taken somewhere."""
    if frame["t"] == "welcome":
        me["p"] = list(frame["you"]["p"])
    elif frame["t"] == "teleport":
        me.update(p=list(frame["p"]), taken=True)


async def watch(wire, me):
    async for message in wire:
        if message.type is aiohttp.WSMsgType.TEXT:
            frame = json.loads(message.data)
            keep_place(me, frame)
            say(frame.pop("t"), **frame)


async def play(wire, speed):
    """Steers the player while what it is told is printed."""
    me = {"p": [0.0, RADIUS, 0.0], "taken": False, "walk": asyncio.create_task(asyncio.sleep(0))}
    watching = asyncio.create_task(watch(wire, me))
    await steer(wire, me, speed)
    watching.cancel()


async def run(key_file, mark, world, port, plugins):
    port = port or free_port()
    origin = f"http://127.0.0.1:{port}"
    with tempfile.TemporaryDirectory(prefix="visit-stand-in-") as root:
        app = make_app(Path(root), key_file, mark, origin, port, world, plugins)
        runner = web.AppRunner(app, handler_cancellation=False)
        await runner.setup()
        await web.TCPSite(runner, "127.0.0.1", port).start()
        await join(origin, app[SPEED_KEY])
        await runner.cleanup()


async def join(origin, speed):
    """Registers the scripted player and plays it until it is told to quit."""
    # The address is a bare number, which a cookie jar refuses unless told otherwise.
    jar = aiohttp.CookieJar(unsafe=True)
    async with aiohttp.ClientSession(headers={"Origin": origin}, cookie_jar=jar) as session:
        body = {"name": LOCAL_NAME, "password": PASSWORD}
        async with session.post(f"{origin}/api/register", json=body) as answer:
            answer.raise_for_status()
        async with session.ws_connect(f"{origin}/ws") as wire:
            say("ready", address=origin, name=LOCAL_NAME)
            await play(wire, speed)


def main():
    arguments = sys.argv[1:]
    files = [a for a in arguments if not a.startswith("--")]
    if len(files) != 1:
        raise SystemExit(USAGE)
    port = int(option(arguments, PORT_ARGUMENT, "0"))
    plugins = [name for name in option(arguments, PLUGINS_ARGUMENT, "").split(",") if name]
    asyncio.run(run(Path(files[0]), option(arguments, MARK_ARGUMENT, "other"),
                    option(arguments, WORLD_ARGUMENT, ""), port, plugins))


def option(arguments, name, default):
    return next((a.removeprefix(name) for a in arguments if a.startswith(name)), default)


if __name__ == "__main__":
    main()
