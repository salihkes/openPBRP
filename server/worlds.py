"""Opens the worlds of a site: each has its own map and players; accounts and limits are shared."""

from server.accounts.database import open_database
from server.accounts.moderation import Moderation
from server.accounts.passwords import Passwords
from server.accounts.recovery import RecoveryCodes
from server.accounts.session_store import Sessions
from server.accounts.store import Accounts
from server.core import directory
from server.core.checker import Invalid
from server.core.contract import Contract
from server.core.limits import Limiter
from server.core.paths import BLOBS, FLAGS, RECEIVED
from server.core.state import State
from server.net import passes
from server.net.received import MIB, Received
from server.net.flags import Flags
from server.net.music import version_of
from server.net.page_build import PageBuild
from server.net.seats import Seats
from server.world.catalog import Catalog
from server.world.plugin_host import PluginError
from server.world.plugins import Plugins
from server.world.world import World

MAIN = ""
ENGINE = "engine"


def open_site(settings, folders):
    """The state of every server the site offers, the main one first."""
    unlisted = {"title": settings["title"]}
    servers = directory.load(folders.config, settings) or [(unlisted, settings)]
    rules = Contract(folders.contract)
    for row, own in servers:
        _refuse_unfit_map(rules, own)
        _refuse_unfit_engine(rules, own, row.get("id", "settings"))
    db = open_database(folders.data)
    shared = _shared(db, rules, settings, folders)
    site = []
    for row, own in servers:
        state = _open(row["id"] if site else MAIN, own, folders, db, shared)
        state.title = row["title"]
        state.description = row.get("description", "")
        state.site = site
        site.append(state)
    return site


def _refuse_unfit_map(rules, settings):
    """Stops the start when the map's name, which every player is sent, is not a key."""
    try:
        rules.check("key", settings["body"], "body")
    except Invalid as error:
        raise SystemExit(f"settings: {error}") from error


def _refuse_unfit_engine(rules, settings, server):
    """Stops the start when what a server asks of the engine is not what the contract allows."""
    try:
        rules.check(ENGINE, settings[ENGINE], f"{server}: {ENGINE}")
    except Invalid as error:
        raise SystemExit(str(error)) from error


def _shared(db, rules, settings, folders):
    """The parts of the state that are the same for every server."""
    return {
        "contract": rules,
        "sessions": Sessions(db),
        "recovery": RecoveryCodes(db),
        "moderation": Moderation(db),
        "passwords": Passwords(settings["argon2"]),
        "limits": {key: Limiter(*limit) for key, limit in settings["rate_limits"].items()},
        "blobs": folders.assets / BLOBS,
        "page_build": PageBuild(folders.web),
    }


def _open(name, settings, site_folders, db, shared):
    folders = site_folders.for_world(name) if name else site_folders
    rules = shared["contract"]
    accounts = Accounts(db, world=name)
    flags = Flags(folders.assets / FLAGS, rules.types["key"]["pattern"])
    catalog = Catalog(folders.assets, rules, settings["default_flag"])
    world = World(settings, rules, accounts, shared["moderation"], catalog, flags)
    world.plugins = _plugins(world, folders)
    world.plugins.received = Received(folders.data / RECEIVED, settings["visitor_file_mib"] * MIB,
                                      settings["visitor_files_mib"] * MIB)
    prefix = f"/{name}" if name else ""
    addresses = [origin + prefix for origin in settings["origins"]]
    return State(
        config=settings,
        folders=folders,
        prefix=prefix,
        gates=passes.load(site_folders.config, settings["visitors"], addresses),
        received=world.plugins.received,
        accounts=accounts,
        flags=flags,
        world=world,
        plugins=world.plugins,
        music=version_of(folders.assets),
        seats={
            "players": Seats(settings["sockets_per_ip"]),
            "observers": Seats(settings["observers_per_ip"]),
            "visitors": Seats(settings["visitors_per_ip"]),
        },
        **shared,
    )


def _plugins(world, folders):
    """The enabled plugins; one that is unfit to run stops the server before it starts."""
    try:
        return Plugins(world, folders)
    except PluginError as error:
        world.accounts.db.close()
        raise SystemExit(str(error)) from error
