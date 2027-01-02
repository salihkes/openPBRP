"""One player in the world: who they are, where they stand and how fast they may act."""

import math
from collections import deque

from server.core.limits import Window

MOVE_BURST_SECONDS = 2
PLUGIN_BURST_SECONDS = 2
CHAT_SPAN_SECONDS = 10
LOOK_SPAN_SECONDS = 10
SPEED_SPAN_SECONDS = 2.0
SPEED_GRACE_SECONDS = 0.5
ROW_DIGITS = 3


class Player:
    def __init__(self, account, link, look, position, yaw, limits, now):
        self.id = account["id"]
        self.name = account["name"]
        self.role = account["role"]
        self.muted_until = account["muted_until"]
        self.link = link
        self.look = look
        self.position = position
        self.yaw = yaw
        self.state = 0
        self.moved = False
        self.unsaved = False
        self.pad = None
        # Set by a plugin for a player who may go faster or higher than the server lets others.
        self.max_speed = None
        self.height_above = None
        self.trail = deque([(now, position)])
        self.moves = Window(limits["moves_per_second"] * MOVE_BURST_SECONDS, MOVE_BURST_SECONDS)
        self.chats = Window(limits["chat_per_10_seconds"], CHAT_SPAN_SECONDS)
        self.looks = Window(limits["looks_per_10_seconds"], LOOK_SPAN_SECONDS)
        self.plugin_messages = Window(
            limits["plugin_messages_per_second"] * PLUGIN_BURST_SECONDS, PLUGIN_BURST_SECONDS
        )

    def record(self):
        """The player as the contract's `player` type."""
        return {
            "id": self.id,
            "name": self.name,
            "role": self.role,
            "look": self.look,
            "p": list(self.position),
            "yaw": self.yaw,
            "s": self.state,
        }

    def row(self):
        """The player as one row of a `moves` message."""
        x, y, z = (round(value, ROW_DIGITS) for value in self.position)
        return [self.id, x, y, z, round(self.yaw, ROW_DIGITS), self.state]

    def can_reach(self, position, now, max_speed):
        """Whether `position` is within what `max_speed` allows since a moment ago."""
        since, origin = self._earlier(now)
        seconds = min(now - since, SPEED_SPAN_SECONDS) + SPEED_GRACE_SECONDS
        return math.dist(position, origin) <= max_speed * seconds

    def step(self, position, yaw, state, now):
        """Accepts a move the player made."""
        self.position, self.yaw, self.state = position, yaw, state
        self.moved = self.unsaved = True
        self.trail.append((now, position))

    def _earlier(self, now):
        """When and where the player last was, at least a short while before `now`."""
        while len(self.trail) > 1 and self.trail[1][0] <= now - SPEED_SPAN_SECONDS:
            self.trail.popleft()
        return self.trail[0]

    def jump(self, position, yaw, now):
        """Puts the player somewhere at once, forgetting where they were."""
        self.position, self.yaw = position, yaw
        self.moved = self.unsaved = True
        self.trail = deque([(now, position)])
