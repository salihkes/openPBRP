"""Starts the game server: one aiohttp application for the site, the API and the sockets."""

import asyncio
import contextlib
import logging

from aiohttp import web

from server.accounts import api
from server.core import config
from server.core.paths import Folders
from server.core.state import STATE
from server.net import plugin_pages, site, sockets, static, visit_files
from server.net.guard import Guard
from server.world.plugin_host import PluginError
from server.worlds import open_site

LOG = logging.getLogger("server")
UPKEEP_SECONDS = 30
# A second address of the front page, for links that name it.
OTHER_ENTRANCE = "/play"


def build(settings, folders):
    """The whole application, ready to run; tests build it on temporary folders."""
    main_server, *further = open_site(settings, folders)
    guard = Guard(settings, main_server.contract, main_server.moderation)
    app = web.Application(
        middlewares=[guard.middleware],
        client_max_size=main_server.contract.limits["request_bytes"],
    )
    app.on_response_prepare.append(guard.harden)
    app.cleanup_ctx.append(_background)
    app.on_shutdown.append(_shutdown)
    for state in further:
        app.add_subapp(state.prefix, _further(state))
    _answer(app, main_server)
    app.router.add_get(OTHER_ENTRANCE, static.to_front_page)
    app.add_routes(static.page_routes())
    return app


def _further(state):
    """A server beside the main one: the same addresses under its own prefix, without the page."""
    app = web.Application()
    _answer(app, state)
    app.router.add_get("/", static.to_front_page)
    return app


def _answer(app, state):
    app[STATE] = state
    app.router.add_get("/ws", sockets.play)
    app.router.add_get("/observe", sockets.observe)
    app.router.add_get("/visit", sockets.visit)
    app.router.add_put(visit_files.ROUTE, visit_files.take)
    for module in (api, site, plugin_pages):
        app.add_routes(module.routes())
    app.add_routes(static.content_routes())


async def _background(app):
    """Runs the worlds, their plugins and the upkeep for as long as the application lives."""
    servers = app[STATE].site
    tasks = [asyncio.create_task(state.world.run()) for state in servers]
    tasks.append(asyncio.create_task(_upkeep(servers)))
    try:
        for state in servers:
            state.flags.listing()
            await state.plugins.start()
        yield
    except PluginError as error:
        raise SystemExit(str(error)) from error
    finally:
        await _wind_down(servers, tasks)


async def _wind_down(servers, tasks):
    """Stops the plugins while the database is still open, then closes it."""
    for state in reversed(servers):
        await state.plugins.stop()
    for task in tasks:
        task.cancel()
        with contextlib.suppress(asyncio.CancelledError):
            await task
    for state in servers:
        state.world.save_positions()
    servers[0].accounts.db.close()


async def _shutdown(app):
    for state in app[STATE].site:
        state.world.close()


async def _upkeep(servers):
    main_server = servers[0]
    while True:
        await asyncio.sleep(UPKEEP_SECONDS)
        for state in servers:
            state.world.save_positions()
            state.world.refresh_accounts()
        main_server.sessions.prune()
        main_server.moderation.prune()
        for limiter in main_server.limits.values():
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
