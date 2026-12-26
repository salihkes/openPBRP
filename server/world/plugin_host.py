"""What a plugin is given: the players, its own messages and a few of the server's services."""

import logging

from server.accounts.roles import is_role, rank
from server.core import contract

MESSAGE = "plugin"


class PluginError(ValueError):
    """A plugin asked for something it may not have, or is not fit to run."""


class PlayerView:
    """A player as plugins see one: who and where, to read only."""

    __slots__ = ("_player",)

    def __init__(self, player):
        self._player = player

    @property
    def id(self):
        return self._player.id

    @property
    def name(self):
        return self._player.name

    @property
    def role(self):
        return self._player.role

    @property
    def position(self):
        return self._player.position


def link_of(view, players):
    """The link of the player behind a view, or None once that player has left."""
    player = view._player
    return player.link if players.get(player.id) is player else None


class Host:
    """Everything of the server one plugin may use."""

    def __init__(self, hub, plugin_id, folder, spec):
        self.id = plugin_id
        self.folder = folder
        self.log = logging.getLogger(f"plugin.{plugin_id}")
        self.radius = hub.radius
        self._hub = hub
        self._spec = spec

    async def send(self, player, name, data):
        self._hub.send(self._frame(name, data), [player])

    async def broadcast(self, name, data, skip=None):
        """Sends to every player but `skip`; observers never get plugin messages."""
        text = self._frame(name, data)
        self._hub.send(text, [player for player in self._hub.views() if player is not skip])

    def players(self):
        return self._hub.views()

    def allows(self, player, role):
        """Whether the player's role is `role` or a higher one."""
        if not is_role(role):
            raise PluginError(f"{role!r} is not a role")
        return rank(player.role) >= rank(role)

    def audit(self, actor_name, action, detail):
        self._hub.audit(self.id, actor_name, action, detail)

    def command(self, name, minimum_role, handler, usage):
        self._hub.add_command(self.id, name, minimum_role, handler, usage)

    def _frame(self, name, data):
        """The encoded frame of one of this plugin's server messages; unfit data raises."""
        fields = self._spec.server.get(name)
        if fields is None:
            raise PluginError(f"{self.id} has no server message {name!r}")
        try:
            self._spec.checker.check_fields(fields, data, name)
            text = contract.encode(MESSAGE, {"id": self.id, "name": name, "data": data})
        except ValueError as error:
            raise PluginError(f"{self.id}: {error}") from error
        if len(text.encode()) > self._hub.frame_bytes:
            raise PluginError(f"{self.id}: {name} is too large to send")
        return text
