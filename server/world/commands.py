"""Chat commands: what players and moderators may type after a slash."""

from dataclasses import dataclass
from typing import Callable

from server.accounts.moderation import banned_for
from server.accounts.roles import rank

PLAYER, MOD = rank("player"), rank("mod")
UNKNOWN = "Unknown command. Try /help."
NOT_ONLINE = "Nobody online has that name."
NO_ACCOUNT = "No account has that name."
DEFAULT_MUTE_MINUTES = 10.0
LONGEST_MUTE_MINUTES = 60.0 * 24 * 365
LONGEST_BAN_HOURS = 24.0 * 365 * 10
SECONDS_PER_MINUTE = 60
LONGEST_NOTICE = 400


@dataclass(frozen=True)
class Command:
    rank: int
    usage: str
    action: Callable


def run(world, player, text):
    """Runs the command in `text` and tells the caller the outcome, unless it answers later."""
    name, _, rest = text[1:].partition(" ")
    command = _every(world).get(name.lower())
    if command is None or rank(player.role) < command.rank:
        world.warn(player, UNKNOWN)
        return
    outcome = command.action(world, player, rest.strip())
    if outcome is not None:
        world.notify(player, (outcome or f"Usage: {command.usage}")[:LONGEST_NOTICE])


def _every(world):
    """The core commands and the ones plugins added."""
    return {**COMMANDS, **world.plugins.commands}


def _number(word, most):
    """A positive number no larger than `most`, or None when `word` is not one."""
    try:
        value = float(word)
    except ValueError:
        return None
    return value if 0 < value <= most else None


def _record(world, actor, action, target, detail=""):
    world.moderation.record(actor.name, action, target, detail)


def _target_account(world, actor, name):
    """The named account if the caller outranks it, else a message saying why not."""
    account = world.accounts.by_name(name)
    if account is None:
        return None, NO_ACCOUNT
    if rank(account["role"]) >= rank(actor.role):
        return None, f"You may not do that to {account['name']}."
    return account, ""


def _help(world, player, _rest):
    usages = [c.usage for c in _every(world).values() if c.rank <= rank(player.role)]
    return "Commands: " + ", ".join(usages)


def _players(world, _player, _rest):
    names = sorted(player.name for player in world.players.values())
    return f"{len(names)} online: " + ", ".join(names)


def _home(world, player, rest):
    if not world.locations:
        world.teleport(player, world.spawn.arrival(), 0.0)
        return "You are home."
    place = world.locations.get(rest.lower()) if rest else world.spawn
    if place is None:
        return "Places: " + ", ".join(world.locations)
    world.take_to(player, place)
    return None


def _kick(world, actor, rest):
    name, _, reason = rest.partition(" ")
    target = world.find(name)
    if target is None:
        return NOT_ONLINE if name else ""
    account, problem = _target_account(world, actor, target.name)
    if account is None:
        return problem
    world.remove(target, f"Kicked: {reason}" if reason else "Kicked.")
    _record(world, actor, "kick", target.name, reason)
    return f"Kicked {target.name}."


def _mute(world, actor, rest):
    name, _, word = rest.partition(" ")
    minutes = _number(word, LONGEST_MUTE_MINUTES) if word else DEFAULT_MUTE_MINUTES
    if not name or minutes is None:
        return ""
    account, problem = _target_account(world, actor, name)
    if account is None:
        return problem
    _set_mute(world, account, world.accounts.clock() + minutes * SECONDS_PER_MINUTE)
    _record(world, actor, "mute", account["name"], f"{minutes:g} minutes")
    return f"Muted {account['name']} for {minutes:g} minutes."


def _unmute(world, actor, rest):
    if not rest:
        return ""
    account, problem = _target_account(world, actor, rest)
    if account is None:
        return problem
    _set_mute(world, account, 0)
    _record(world, actor, "unmute", account["name"])
    return f"Unmuted {account['name']}."


def _set_mute(world, account, until):
    world.accounts.set_muted_until(account["id"], until)
    target = world.players.get(account["id"])
    if target is not None:
        target.muted_until = until


def _ban(world, actor, rest):
    name, _, rest = rest.partition(" ")
    word, _, reason = rest.partition(" ")
    hours = _number(word, LONGEST_BAN_HOURS)
    if hours is None:
        reason = rest
    if not name:
        return ""
    account, problem = _target_account(world, actor, name)
    if account is None:
        return problem
    world.moderation.ban(account["id"], hours, reason)
    world.kick(account["id"], banned_for(reason))
    span = f"{hours:g} hours" if hours else "forever"
    _record(world, actor, "ban", account["name"], f"{span}: {reason}")
    return f"Banned {account['name']} {'for ' if hours else ''}{span}."


def _unban(world, actor, rest):
    if not rest:
        return ""
    account, problem = _target_account(world, actor, rest)
    if account is None:
        return problem
    if not world.moderation.unban(account["id"]):
        return f"{account['name']} is not banned."
    _record(world, actor, "unban", account["name"])
    return f"Unbanned {account['name']}."


def _tp(world, actor, rest):
    target = world.find(rest)
    if target is None:
        return NOT_ONLINE if rest else ""
    world.teleport(actor, target.position, target.yaw)
    _record(world, actor, "tp", target.name)
    return f"You are with {target.name}."


def _announce(world, actor, rest):
    if not rest:
        return ""
    world.announce(f"Announcement: {rest}")
    _record(world, actor, "announce", "", rest)
    return "Announced."


COMMANDS = {
    "help": Command(PLAYER, "/help", _help),
    "players": Command(PLAYER, "/players", _players),
    "home": Command(PLAYER, "/home", _home),
    "kick": Command(MOD, "/kick name [reason]", _kick),
    "mute": Command(MOD, "/mute name [minutes]", _mute),
    "unmute": Command(MOD, "/unmute name", _unmute),
    "ban": Command(MOD, "/ban name [hours] [reason]", _ban),
    "unban": Command(MOD, "/unban name", _unban),
    "tp": Command(MOD, "/tp name", _tp),
    "announce": Command(MOD, "/announce text", _announce),
}
