"""Takes builders' changes: checks who may make them, saves them and tells every player."""

import time

from . import rules, settings
from .store import Store

BUILDER, MOD, ADMIN = "builder", "mod", "admin"
COMMAND = "build"
USAGE = "/build count | clear NAME | wipe"
SNAPSHOT_PAGE = "/parts"
PARTS_PER_PAGE = 500
LONGEST_ID_TEXT = 10
DELETED_AT_ONCE = 4096
PRUNE_EVERY = 1024
NOT_A_BUILDER = "Only builders may build."
NOT_YOURS = "You may only change parts you made."
GONE = "A part no longer exists."
TOO_FAST = "You are changing parts too fast. Wait a moment."
WORLD_FULL = "The world holds as many parts as it may ({})."
BUILDER_FULL = "You have as many parts as a builder may ({})."
MODS_ONLY = "Only moderators may do that."
ADMINS_ONLY = "Only administrators may do that."
REQUEST_KEYS = {
    "create": {"ref", "parts"},
    "transform": {"ref", "items"},
    "style": {"ref", "items"},
    "light": {"ref", "items"},
    "delete": {"ref", "ids"},
}
MOST = {"create": 12, "transform": 32, "style": 32, "light": 24, "delete": 256}


class Plugin:
    def __init__(self, host, clock=time.monotonic):
        self.host = host
        self.clock = clock
        self.store = None
        self.limits = dict(settings.DEFAULTS)
        self.budget = None
        self._handled = 0
        self._changes = {
            "create": self._create,
            "transform": self._transform,
            "style": self._style,
            "light": self._light,
            "delete": self._delete,
        }
        host.command(COMMAND, BUILDER, self._command, USAGE)

    async def start(self):
        self.limits = settings.load(self.host.folder, self.host.log)
        self.budget = settings.Budget(
            self.limits["change_burst"], self.limits["changes_per_second"], self.clock
        )
        self.store = Store(self.host.folder, self.host.radius, self.host.log)
        self.host.log.info("%d parts at revision %d", len(self.store.parts), self.store.revision)

    async def stop(self):
        if self.store is not None:
            self.store.close()

    def routes(self):
        return [("GET", SNAPSHOT_PAGE, self._snapshot)]

    async def on_message(self, player, name, data):
        """Makes one requested change whole, or refuses it whole and says why to its sender."""
        change = self._changes.get(name)
        if change is None:
            return
        ref = data.get("ref") if isinstance(data, dict) else None
        ref = ref if type(ref) is int and 0 <= ref <= rules.LARGEST_ID else 0
        try:
            rules.record(data, REQUEST_KEYS[name], "A request")
            if not self.host.allows(player, BUILDER):
                raise rules.Refused(NOT_A_BUILDER)
            ids = await change(player, data)
        except rules.Refused as problem:
            await self.host.send(player, "refused", {"ref": ref, "reason": str(problem)})
            return
        await self.host.send(player, "accepted", {"ref": ref, "ids": ids})
        self._tidy()

    async def _snapshot(self, call):
        """One page of parts in id order after ?after=, with the revision it is true at."""
        after = call.query.get("after", "0")
        if not (after.isascii() and after.isdigit() and len(after) <= LONGEST_ID_TEXT):
            return 400, {"error": "after must be a part id."}
        ids = sorted(key for key in self.store.parts if key > int(after))
        return {
            "rev": self.store.revision,
            "parts": [self.store.parts[key] for key in ids[:PARTS_PER_PAGE]],
            "more": len(ids) > PARTS_PER_PAGE,
            "limits": self.limits,
        }

    async def _create(self, player, data):
        listed = rules.entries(data["parts"], MOST["create"], "A request")
        described = [rules.new_part(part, self.host.radius) for part in listed]
        self._check_room(player, len(described))
        self._spend(player, len(described))
        made = self.store.create(player.name, described)
        await self._announce("created", parts=made)
        return [part["id"] for part in made]

    async def _transform(self, player, data):
        listed = rules.entries(data["items"], MOST["transform"], "A request")
        items = [rules.placement(item, self.host.radius) for item in listed]
        return await self._apply(player, "transformed", items)

    async def _style(self, player, data):
        listed = rules.entries(data["items"], MOST["style"], "A request")
        return await self._apply(player, "styled", [rules.finish(item) for item in listed])

    async def _light(self, player, data):
        listed = rules.entries(data["items"], MOST["light"], "A request")
        return await self._apply(player, "lit", [rules.lamp(item) for item in listed])

    async def _apply(self, player, message, items):
        """Overwrites fields of existing parts the player may change."""
        self._check_may_change(player, [item["id"] for item in items])
        self._spend(player, len(items))
        self.store.change(items)
        await self._announce(message, items=items)
        return []

    async def _delete(self, player, data):
        listed = rules.entries(data["ids"], MOST["delete"], "A request")
        ids = [rules.part_id(key) for key in listed]
        self._check_may_change(player, ids)
        self._spend(player, len(ids))
        self.store.delete(ids)
        await self._announce("deleted", ids=ids)
        return []

    async def _announce(self, message, **fields):
        await self.host.broadcast(message, {"rev": self.store.revision, **fields})

    def _check_room(self, player, count):
        most = self.limits["max_parts"]
        if len(self.store.parts) + count > most:
            raise rules.Refused(WORLD_FULL.format(most))
        if self.host.allows(player, MOD):
            return
        most = self.limits["max_parts_per_builder"]
        if len(self.store.owned_by(player.name)) + count > most:
            raise rules.Refused(BUILDER_FULL.format(most))

    def _check_may_change(self, player, ids):
        rules.distinct(ids)
        if any(key not in self.store.parts for key in ids):
            raise rules.Refused(GONE)
        if self.host.allows(player, MOD):
            return
        if any(self.store.parts[key]["owner"] != player.name for key in ids):
            raise rules.Refused(NOT_YOURS)

    def _spend(self, player, cost):
        if not self.budget.spend(player.name, cost):
            raise rules.Refused(TOO_FAST)

    def _tidy(self):
        self._handled += 1
        if self._handled % PRUNE_EVERY == 0:
            self.budget.prune()

    async def _command(self, player, arguments):
        """Answers /build; an empty answer makes the server show the usage."""
        action, _, rest = arguments.partition(" ")
        if action == "count" and not rest:
            return self._count(player)
        if action == "clear" and rest.strip():
            return await self._clear(player, rest.strip())
        if action == "wipe" and not rest:
            return await self._wipe(player)
        return ""

    def _count(self, player):
        mine = len(self.store.owned_by(player.name))
        return f"{len(self.store.parts)} of {self.limits['max_parts']} parts; {mine} are yours."

    async def _clear(self, player, name):
        if not self.host.allows(player, MOD):
            return MODS_ONLY
        ids = self.store.owned_by(name)
        if not ids:
            return f"{name} has no parts."
        for start in range(0, len(ids), DELETED_AT_ONCE):
            chunk = ids[start:start + DELETED_AT_ONCE]
            self.store.delete(chunk)
            await self._announce("deleted", ids=chunk)
        self.host.audit(player.name, "clear", f"{name}: {len(ids)} parts")
        return f"Deleted {len(ids)} parts made by {name}."

    async def _wipe(self, player):
        if not self.host.allows(player, ADMIN):
            return ADMINS_ONLY
        count = len(self.store.parts)
        self.store.wipe()
        await self._announce("wiped")
        self.host.audit(player.name, "wipe", f"{count} parts")
        return f"Deleted all {count} parts."
