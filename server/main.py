"""Starts the game server: one aiohttp application for the site, the API and the sockets."""

import asyncio
import contextlib
import logging

from aiohttp import web

from server.accounts import api
from server.accounts.database import open_database
from server.accounts.moderation import Moderation
from server.accounts.passwords import Passwords
from server.accounts.recovery import RecoveryCodes
from server.accounts.session_store import Sessions
from server.accounts.store import Accounts
from server.core import config
from server.core.checker import Invalid
from server.core.contract import Contract
from server.core.limits import Limiter
from server.core.paths import Folders
from server.core.state import STATE, State
from server.net import plugin_pages, site, sockets, static
from server.net.flags import Flags
from server.net.guard import Guard
from server.net.page_build import PageBuild
from server.net.seats import Seats
from server.world.catalog import Catalog
from server.world.plugin_host import PluginError
from server.world.plugins import Plugins
from server.world.world import World

LOG = logging.getLogger("server")
UPKEEP_SECONDS = 30
FLAGS_FOLDER = "flags"


def build(settings, folders):
    """The whole application, ready to run; tests build it on temporary folders."""
    state = _state(settings, folders)
    guard = Guard(settings, state.contract, state.moderation)
    app = web.Application(
        middlewares=[guard.middleware],
        client_max_size=state.contract.limits["request_bytes"],
    )
    app[STATE] = state
    app.on_response_prepare.append(guard.harden)
    app.cleanup_ctx.append(_background)
    app.on_shutdown.append(_shutdown)
    app.router.add_get("/ws", sockets.play)
    app.router.add_get("/observe", sockets.observe)
    app.add_routes(api.routes() + site.routes() + plugin_pages.routes() + static.routes())
    return app


def _state(settings, folders):
    rules = Contract(folders.contract)
    _refuse_unfit_map(rules, settings)
    db = open_database(folders.data)
    accounts, moderation = Accounts(db), Moderation(db)
    flags = Flags(folders.assets / FLAGS_FOLDER, rules.types["key"]["pattern"])
    catalog = Catalog(folders.assets, rules, settings["default_flag"])
    world = World(settings, rules, accounts, moderation, catalog, flags)
    world.plugins = _plugins(world, folders)
    return State(
        config=settings,
        folders=folders,
        contract=rules,
        accounts=accounts,
        sessions=Sessions(db),
        recovery=RecoveryCodes(db),
        moderation=moderation,
        passwords=Passwords(settings["argon2"]),
        limits={name: Limiter(*limit) for name, limit in settings["rate_limits"].items()},
        flags=flags,
        world=world,
        plugins=world.plugins,
        page_build=PageBuild(folders.web),
        seats={
            "players": Seats(settings["sockets_per_ip"]),
            "observers": Seats(settings["observers_per_ip"]),
        },
    )


def _refuse_unfit_map(rules, settings):
    """Stops the start when the map's name, which every player is sent, is not a key."""
    try:
        rules.check("key", settings["body"], "body")
    except Invalid as error:
        raise SystemExit(f"settings: {error}") from error


def _plugins(world, folders):
    """The enabled plugins; one that is unfit to run stops the server before it starts."""
    try:
        return Plugins(world, folders)
    except PluginError as error:
        world.accounts.db.close()
        raise SystemExit(str(error)) from error


async def _background(app):
    """Runs the world, the plugins and the upkeep for as long as the application lives."""
    state = app[STATE]
    tasks = [asyncio.create_task(state.world.run()), asyncio.create_task(_upkeep(state))]
    try:
        await state.plugins.start()
        yield
    except PluginError as error:
        raise SystemExit(str(error)) from error
    finally:
        await _wind_down(state, tasks)


async def _wind_down(state, tasks):
    """Stops the plugins while the database is still open, then closes it."""
    await state.plugins.stop()
    for task in tasks:
        task.cancel()
        with contextlib.suppress(asyncio.CancelledError):
            await task
    state.world.save_positions()
    state.accounts.db.close()


async def _shutdown(app):
    app[STATE].world.close()


async def _upkeep(state):
    while True:
        await asyncio.sleep(UPKEEP_SECONDS)
        state.world.save_positions()
        state.world.refresh_accounts()
        state.sessions.prune()
        state.moderation.prune()
        for limiter in state.limits.values():
            limiter.prune()


def main():
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(name)s: %(message)s")
    folders = Folders()
    settings = config.load(folders.config)
    app = build(settings, folders)
    LOG.info("%s on http://%s:%s", settings["title"], settings["host"], settings["port"])
    web.run_app(app, host=settings["host"], port=settings["port"], access_log=None, print=None)


if __name__ == "__main__":
    main()
