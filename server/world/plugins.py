"""Runs the enabled plugins: loads them, hands them events in order and carries their messages."""

import asyncio
import inspect
import re
from dataclasses import dataclass, field
from typing import Any

from server.accounts.roles import is_role, rank
from server.core.checker import FREE_OBJECT, Invalid
from server.core.contract import NAME_FIELD
from server.world import plugin_loader
from server.world.commands import COMMANDS, LONGEST_NOTICE, Command
from server.world.plugin_host import MESSAGE, Host, PlayerView, PluginError, link_of

DATA_FOLDER = "plugins"
BACKLOG = 4096
STOP_SECONDS = 10
LONGEST_USAGE = 100
LONGEST_AUDIT = 400
PAGE_STATUS = {"int": [200, 599]}
PAGE_FAILED = "The plugin failed."
COMMAND_FAILED = "That command failed."


@dataclass
class Plugin:
    host: Host
    spec: plugin_loader.Spec
    hooks: Any
    pages: dict
    jobs: asyncio.Queue = field(default_factory=asyncio.Queue)
    worker: Any = None
    behind: bool = False


class Plugins:
    def __init__(self, world, folders):
        self.world = world
        self.radius = world.config["radius"]
        self.frame_bytes = world.rules.limits["plugin_frame_bytes"]
        self.commands = {}
        # The store of files other games sent for their visitors, once the server has one.
        self.received = None
        self.loaded = {}
        self._folders = folders
        self._key = re.compile(world.rules.types["key"]["pattern"])
        self._views = {}
        for plugin_id in self._enabled(world.config["plugins"]):
            try:
                self.loaded[plugin_id] = self._load(plugin_id)
            except PluginError as error:
                raise PluginError(f"plugin {plugin_id}: {error}") from error

    def listed(self):
        """The enabled plugins that have a client half: a code pack of the same name."""
        packs = self.world.catalog.code_packs()
        return [plugin_id for plugin_id in self.loaded if plugin_id in packs]

    def required(self):
        """The plugins a client must have started to stay; one with no pack lets nobody stay."""
        return [
            plugin_id for plugin_id, plugin in self.loaded.items()
            if getattr(plugin.hooks, "required", False) is True
        ]

    async def start(self):
        """Starts every plugin; one that cannot start is an error for the whole server."""
        for plugin_id, plugin in self.loaded.items():
            try:
                await self._hook(plugin, "start")()
            except Exception as error:
                raise PluginError(f"plugin {plugin_id}: start failed: {error!r}") from error
            plugin.worker = asyncio.create_task(self._work(plugin))

    async def stop(self):
        """Lets each started plugin finish what is queued, then tells it to stop."""
        for plugin in self.loaded.values():
            if plugin.worker is None:
                continue
            plugin.jobs.put_nowait(None)
            _, late = await asyncio.wait({plugin.worker}, timeout=STOP_SECONDS)
            for task in late:
                task.cancel()
            plugin.worker = None
            await self._guarded(plugin, "stop", self._hook(plugin, "stop"))

    def joined(self, player):
        view = self._views[player.id] = PlayerView(player)
        for plugin in self.loaded.values():
            self._queue(plugin, "on_join", self._hook(plugin, "on_join", view))

    def left(self, player):
        view = self._views.pop(player.id, None)
        if view is None:
            return
        for plugin in self.loaded.values():
            self._queue(plugin, "on_leave", self._hook(plugin, "on_leave", view))

    def check(self, frame):
        """Raises Invalid unless a plugin frame names a message of an enabled plugin and fits it."""
        if frame[NAME_FIELD] != MESSAGE:
            return
        plugin = self.loaded.get(frame["id"])
        fields = plugin.spec.client.get(frame["name"]) if plugin else None
        if fields is None:
            raise Invalid("plugin: unknown message")
        plugin.spec.checker.check_fields(fields, frame["data"], frame["name"])

    def receive(self, player, frame):
        """Hands a checked plugin frame to its plugin, unless that plugin is too far behind."""
        plugin, view = self.loaded[frame["id"]], self._views.get(player.id)
        if view is not None and self._has_room(plugin):
            arguments = (view, frame["name"], frame["data"])
            self._queue(plugin, "on_message", self._hook(plugin, "on_message", *arguments))

    def views(self):
        return list(self._views.values())

    def send(self, text, views):
        for view in views:
            link = link_of(view, self.world.players)
            if link is not None:
                link.send(text)

    def set_limits(self, view, max_speed, height_above):
        player = self._present(view)
        if player is not None:
            player.max_speed, player.height_above = max_speed, height_above

    def place(self, view, position, yaw):
        player = self._present(view)
        return player is not None and self.world.place(player, position, yaw)

    def _present(self, view):
        """The player behind a view, or None once they have left."""
        player = view._player
        return player if self.world.players.get(player.id) is player else None

    def audit(self, plugin_id, actor_name, action, detail):
        action = f"{plugin_id}.{action}"[:LONGEST_AUDIT]
        self.world.moderation.record(str(actor_name), action, "", str(detail)[:LONGEST_AUDIT])

    def add_command(self, plugin_id, name, minimum_role, handler, usage):
        if not isinstance(name, str) or not self._key.fullmatch(name):
            raise PluginError(f"{name!r} is not a command name")
        if name in COMMANDS or name in self.commands:
            raise PluginError(f"command /{name} is taken")
        if not is_role(minimum_role) or not inspect.iscoroutinefunction(handler):
            raise PluginError(f"command /{name} needs a role and an async handler")
        if not isinstance(usage, str) or not 0 < len(usage) <= LONGEST_USAGE:
            raise PluginError(f"command /{name} needs a short usage text")

        def ask(_world, player, arguments):
            self._ask(plugin_id, player, lambda view: handler(view, arguments), usage)

        self.commands[name] = Command(rank(minimum_role), usage, ask)

    def page(self, plugin_id, method, path):
        """The plugin and handler of one of its pages, or None."""
        plugin = self.loaded.get(plugin_id)
        handler = plugin.pages.get((method, path)) if plugin else None
        return (plugin, handler) if handler else None

    async def serve(self, plugin, handler, call):
        """The status and JSON data of a page; a handler that fails or misbehaves gives a 500."""
        try:
            result = await handler(call)
            status, data = result if isinstance(result, tuple) else (200, result)
            self.world.rules.check(PAGE_STATUS, status)
            self.world.rules.check(FREE_OBJECT, data)
        except Exception:
            plugin.host.log.exception("%s %s failed", call.method, call.path)
            return 500, {"error": PAGE_FAILED}
        return status, data

    def _enabled(self, ids):
        most = self.world.rules.messages["welcome"]["fields"]["plugins"]["max"]
        if not isinstance(ids, list) or len(ids) > most or len(set(map(str, ids))) != len(ids):
            raise PluginError(f"plugins setting: must list at most {most} different ids")
        for plugin_id in ids:
            if not isinstance(plugin_id, str) or not self._key.fullmatch(plugin_id):
                raise PluginError(f"plugins setting: {plugin_id!r} is not a plugin id")
        return ids

    def _load(self, plugin_id):
        source = self._folders.plugins / plugin_id
        if not (source / plugin_loader.ENTRY).is_file():
            raise PluginError(f"no package at {source}")
        spec = plugin_loader.read_spec(source, self.world.rules)
        folder = self._folders.data / DATA_FOLDER / plugin_id
        folder.mkdir(parents=True, exist_ok=True)
        host = Host(self, plugin_id, folder, spec)
        hooks = plugin_loader.make(plugin_loader.load_package(plugin_id, source), host)
        return Plugin(host, spec, hooks, plugin_loader.pages_of(hooks))

    def _hook(self, plugin, name, *arguments):
        """A call of one of the plugin's optional hooks, to be awaited later."""
        action = getattr(plugin.hooks, name, None)

        async def run():
            if action is not None:
                await action(*arguments)

        return run

    def _queue(self, plugin, label, run):
        plugin.jobs.put_nowait((label, run))

    def _has_room(self, plugin):
        """False while the plugin has too much waiting; said once in its log each time."""
        full = plugin.jobs.qsize() >= BACKLOG
        if full and not plugin.behind:
            plugin.host.log.error("too far behind: dropping messages")
        plugin.behind = full
        return not full

    def _ask(self, plugin_id, player, call, usage):
        """Queues a plugin's command; its answer reaches the caller as a notice."""
        plugin, view = self.loaded[plugin_id], self._views.get(player.id)

        async def answer():
            try:
                text = await call(view)
            except Exception:
                self.world.warn(player, COMMAND_FAILED)
                raise
            self.world.notify(player, str(text or f"Usage: {usage}")[:LONGEST_NOTICE])

        if view is not None and self._has_room(plugin):
            self._queue(plugin, "command", answer)

    async def _work(self, plugin):
        while (job := await plugin.jobs.get()) is not None:
            await self._guarded(plugin, *job)

    async def _guarded(self, plugin, label, run):
        """Runs one of a plugin's hooks; its failure is logged and goes no further."""
        try:
            await run()
        except Exception:
            plugin.host.log.exception("%s failed", label)
