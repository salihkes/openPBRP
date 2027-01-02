"""The shared world: who is on the body, where they are, what they say and wear."""

import asyncio
import json
import math
import time

from server.accounts.moderation import ban_text
from server.core import contract
from server.world import commands
from server.world.chat_text import clean_text
from server.world.places import Pad, Place
from server.world.player import Player
from server.world.seed import stored_seed

TICK_SECONDS = 0.1
DEPTH_BELOW = 150.0
HEIGHT_ABOVE = 400.0
OBSERVER_ID = 2147483647
OBSERVER_NAME = "observer"
OBSERVER_ROLE = "observer"
INFO, WARN, KICK = "info", "warn", "kick"
COMMAND_MARK = "/"
SAVED_POSITION = {"array": "float", "len": 4}


def notice(text, kind=INFO):
    """The frame that tells one client something in words."""
    return contract.encode("notice", {"text": text, "kind": kind})


class World:
    def __init__(self, config, rules, accounts, moderation, catalog, flags):
        self.config = config
        self.rules = rules
        self.accounts = accounts
        self.moderation = moderation
        self.catalog = catalog
        self.flags = flags
        self.plugins = None
        self.players = {}
        self.observers = set()
        self.seed = stored_seed(accounts.db)
        self.clock = time.monotonic
        radius = config["radius"]
        self.locations = {spot["id"]: Place(spot, radius) for spot in config["locations"]}
        self.pads = [Pad(pad, radius) for pad in config["pads"]]
        self.spawn = next(iter(self.locations.values()), None) or Place(config["spawn"], radius)
        self._handlers = {
            "move": self._on_move,
            "chat": self._on_chat,
            "look": self._on_look,
            "ping": self._on_ping,
            "plugin": self._on_plugin,
        }

    def is_full(self, account_id):
        return account_id not in self.players and len(self.players) >= self.config["capacity"]

    def enter(self, account_id, link):
        """Adds the account's player, replacing its earlier connection if there is one."""
        self.kick(account_id, "You signed in somewhere else.")
        account = self.accounts.by_id(account_id)
        position, yaw = self._saved_position(account)
        player = Player(account, link, self._saved_look(account), position, yaw,
                        self.rules.limits, self.clock())
        link.send(self._welcome(player.record()))
        self.broadcast("join", player=player.record())
        self.players[player.id] = player
        self.plugins.joined(player)
        return player

    def remove(self, player, reason=""):
        """Takes a player out, once; with a reason they are told and disconnected."""
        if self.players.get(player.id) is not player:
            return
        del self.players[player.id]
        self._save(player)
        if reason:
            self.notify(player, reason, KICK)
            player.link.close()
        self.broadcast("leave", id=player.id)
        self.plugins.left(player)

    def kick(self, account_id, reason):
        player = self.players.get(account_id)
        if player is not None:
            self.remove(player, reason)

    def find(self, name):
        """The online player with this name, in any letter case."""
        wanted = name.lower()
        return next((p for p in self.players.values() if p.name.lower() == wanted), None)

    def watch(self, link):
        link.send(self._welcome(self._observer_record()))
        self.observers.add(link)

    def unwatch(self, link):
        self.observers.discard(link)

    def receive(self, player, frame):
        """Acts on one checked message from a player."""
        self._handlers[frame[contract.NAME_FIELD]](player, frame)

    def broadcast(self, name, /, **fields):
        """Sends a message to every player and every observer."""
        text = contract.encode(name, fields)
        for player in self.players.values():
            player.link.send(text)
        for link in self.observers:
            link.send(text)

    def notify(self, player, text, kind=INFO):
        player.link.send(notice(text, kind))

    def warn(self, player, text):
        self.notify(player, text, WARN)

    def announce(self, text):
        for player in self.players.values():
            self.notify(player, text)

    def teleport(self, player, position, yaw):
        player.jump(position, yaw, self.clock())
        self._send_back(player)

    def place(self, player, position, yaw):
        """Puts a player where they say they already are; False when that is outside the world."""
        if not self._is_inside(position, player.height_above):
            return False
        player.jump(position, yaw, self.clock())
        return True

    def take_to(self, player, place):
        self.teleport(player, place.arrival(), place.yaw)

    def flush_moves(self):
        """Sends one batch holding everyone who moved since the last batch."""
        rows = []
        for player in self.players.values():
            if player.moved:
                player.moved = False
                rows.append(player.row())
        if rows:
            self.broadcast("moves", m=rows)

    def save_positions(self):
        for player in self.players.values():
            self._save(player)

    def refresh_accounts(self):
        """Applies bans, roles and mutes changed outside the game to players who are online."""
        for player in list(self.players.values()):
            account = self.accounts.by_id(player.id)
            ban = self.moderation.ban_of(player.id)
            if account is None or ban is not None:
                self.remove(player, ban_text(ban))
                continue
            player.role, player.muted_until = account["role"], account["muted_until"]

    def close(self):
        for player in list(self.players.values()):
            self.remove(player, "The server is restarting.")
        for link in list(self.observers):
            link.close()

    async def run(self):
        while True:
            await asyncio.sleep(TICK_SECONDS)
            self.flush_moves()

    def _welcome(self, you):
        return contract.encode("welcome", {
            "you": you,
            "body": self.config["body"],
            "seed": self.seed,
            "clock": time.time(),
            "players": [player.record() for player in self.players.values()],
            "plugins": self.plugins.listed(),
            "required": self.plugins.required(),
            "catalog": self.catalog.keys(),
            "locations": [
                {"id": spot["id"], "title": spot["title"]} for spot in self.config["locations"]
            ],
        })

    def _observer_record(self):
        return {
            "id": OBSERVER_ID,
            "name": OBSERVER_NAME,
            "role": OBSERVER_ROLE,
            "look": self.catalog.default_look(),
            "p": list(self.spawn.point),
            "yaw": self.spawn.yaw,
            "s": 0,
        }

    def _saved_look(self, account):
        try:
            look = json.loads(account["look"] or "null")
            self.rules.check("look", look)
        except ValueError:
            return self.catalog.default_look()
        return look if self.catalog.allows(look, self.flags) else self.catalog.default_look()

    def _saved_position(self, account):
        try:
            spot = json.loads(account["position"] or "null")
            self.rules.check(SAVED_POSITION, spot)
        except ValueError:
            return self.spawn.arrival(), self.spawn.yaw
        position = tuple(spot[:3])
        if self._is_inside(position):
            return position, spot[3]
        return self.spawn.arrival(), self.spawn.yaw

    def _save(self, player):
        if player.unsaved:
            player.unsaved = False
            self.accounts.save_position(player.id, player.position, player.yaw)

    def _is_inside(self, position, height_above=None):
        radius = self.config["radius"]
        top = radius + (HEIGHT_ABOVE if height_above is None else height_above)
        return radius - DEPTH_BELOW <= math.hypot(*position) <= top

    def _send_back(self, player):
        fields = {"p": list(player.position), "yaw": player.yaw}
        player.link.send(contract.encode("teleport", fields))

    def _on_move(self, player, frame):
        now = self.clock()
        if not player.moves.allow(now):
            return
        position = tuple(frame["p"])
        max_speed = player.max_speed or self.config["max_speed"]
        is_inside = self._is_inside(position, player.height_above)
        if is_inside and player.can_reach(position, now, max_speed):
            player.step(position, frame["yaw"], frame["s"], now)
            self._feel_pads(player)
        else:
            self._send_back(player)

    def _feel_pads(self, player):
        """Sets off the pad the player has stepped on, once until they step off it."""
        pad = next((pad for pad in self.pads if pad.holds(player.position)), None)
        is_new = pad is not player.pad
        player.pad = pad
        if pad is None or not is_new:
            return
        if pad.destination is not None:
            self.take_to(player, pad.destination)
        else:
            player.link.send(contract.encode("open", {"window": pad.window}))

    def _on_chat(self, player, frame):
        text = clean_text(frame["text"])
        if not text:
            return
        if not player.chats.allow(self.clock()):
            self.warn(player, "You are talking too fast.")
            return
        if text.startswith(COMMAND_MARK):
            commands.run(self, player, text)
        elif player.muted_until > time.time():
            self.warn(player, "You are muted.")
        else:
            self.broadcast("said", id=player.id, name=player.name, text=text)

    def _on_look(self, player, frame):
        look = frame["look"]
        if not player.looks.allow(self.clock()):
            self.warn(player, "You are changing too fast.")
        elif not self.catalog.allows(look, self.flags):
            self.warn(player, "That look is not available.")
        else:
            player.look = look
            self.accounts.save_look(player.id, look)
            self.broadcast("looked", id=player.id, look=look)

    def _on_plugin(self, player, frame):
        if player.plugin_messages.allow(self.clock()):
            self.plugins.receive(player, frame)

    def _on_ping(self, player, frame):
        fields = {"n": frame["n"], "clock": time.time()}
        player.link.send(contract.encode("pong", fields))
