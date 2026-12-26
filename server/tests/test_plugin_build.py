"""Tests the building tools' server half on a real server: rules, rights, limits, storage."""

import copy
import json
import logging
import random
import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path

from server.core import contract
from server.core.paths import Folders
from server.core.state import STATE
from server.main import build
from server.plugins.build import rules, settings
from server.plugins.build.store import FILE, Store
from server.tests.support import PlainServer, ServerCase

PLUGIN = "build"
PAGE = "/api/plugin/build/parts"
RADIUS = 637.494
REPLIES = ("accepted", "refused")
SPOILT_ROUNDS = 400
SPOILT_REF = 7
LIGHT_OFF = {
    "kind": "none", "range": 1.6, "brightness": 1.0, "color": [255, 255, 255], "angle": 90.0,
    "face": 0,
}
NOT_NUMBERS = ("1", None, True, [], {}, float("nan"), float("inf"), -float("inf"), 10**400)
JUNK = (None, True, False, 0, -1, 1.5, 10**400, float("nan"), float("inf"), "", "x" * 300, [],
        [1, 2, 3], [[]], {}, {"id": 1}, "block", "none", 2**31, -(2**31))


def part(**changes):
    """A part as a builder describes it; `changes` replaces some of its fields."""
    described = {
        "shape": "block",
        "p": [0.0, 0.0, RADIUS + 2.0],
        "q": [0.0, 0.0, 0.0, 1.0],
        "size": [0.8, 0.2, 0.4],
        "color": [163, 162, 165],
        "material": "plastic",
        "transparency": 0.0,
        "reflectance": 0.0,
        "collide": True,
        "light": LIGHT_OFF,
        "group": 0,
    }
    described.update(changes)
    return copy.deepcopy(described)


def placement(part_id, **changes):
    item = {"id": part_id, "p": [0.0, 0.0, RADIUS + 5.0], "q": [0.0, 0.0, 0.0, 1.0],
            "size": [1.0, 1.0, 1.0]}
    item.update(changes)
    return item


def finish(part_id, **changes):
    item = {"id": part_id, "color": [255, 0, 0], "material": "neon", "transparency": 0.5,
            "reflectance": 0.25, "collide": False, "group": 7}
    item.update(changes)
    return item


def lamp(part_id, **changes):
    return copy.deepcopy({"id": part_id, "light": {**LIGHT_OFF, "kind": "point", **changes}})


class Member:
    """One signed-in account in the world: its web client, its socket and what it has heard."""

    def __init__(self, case, client, wire, name):
        self.case = case
        self.client = client
        self.wire = wire
        self.name = name
        self.heard = []
        self.ref = 0

    async def ask(self, name, **data):
        """Sends one request and returns (reply name, data); changes heard meanwhile are kept."""
        self.ref += 1
        await self.send(name, ref=self.ref, **data)
        return await self.reply(self.ref)

    async def send(self, name, **data):
        await self.wire.send("plugin", id=PLUGIN, name=name, data=data)

    async def reply(self, ref):
        while True:
            name, data = await self.next()
            if name in REPLIES and data["ref"] == ref:
                return name, data
            self.heard.append((name, data))

    async def next(self):
        """The next message of the plugin, checked against its own messages.json."""
        frame = await self.wire.expect("plugin")
        self.case.assertEqual(frame["id"], PLUGIN)
        spec = self.case.state.plugins.loaded[PLUGIN].spec
        spec.checker.check_fields(spec.server[frame["name"]], frame["data"], frame["name"])
        return frame["name"], frame["data"]

    async def create(self, *parts):
        """Creates parts, which must be accepted, and returns their ids."""
        name, data = await self.ask("create", parts=list(parts) or [part()])
        self.case.assertEqual(name, "accepted", data)
        return data["ids"]

    async def refused(self, name, **data):
        """Sends a request that must be refused and returns the reason."""
        outcome, reply = await self.ask(name, **data)
        self.case.assertEqual(outcome, "refused", reply)
        return reply["reason"]

    async def say(self, text):
        """Types a chat line and returns the notice that answers it."""
        await self.wire.send("chat", text=text)
        return (await self.wire.expect("notice"))["text"]

    async def page(self, after=0, status=200):
        response = await self.client.get(f"{PAGE}?after={after}")
        self.case.assertEqual(response.status, status)
        return await response.json()

    async def parts(self):
        """Every part the server holds, by id, read page by page."""
        found, after = {}, 0
        while True:
            page = await self.page(after)
            found.update({entry["id"]: entry for entry in page["parts"]})
            if not page["more"]:
                return found
            after = page["parts"][-1]["id"]


class BuildCase(ServerCase):
    """A server with the building tools enabled; LIMITS is written as the plugin's settings."""

    SETTINGS = {"plugins": [PLUGIN]}
    PLUGINS = Folders().plugins
    LIMITS = None

    def prepare_files(self):
        folder = self.folders.data / "plugins" / PLUGIN
        folder.mkdir(parents=True)
        if self.LIMITS is not None:
            (folder / settings.FILE).write_text(json.dumps(self.LIMITS))

    async def enter(self, name, role="builder"):
        client, _ = await self.register(name)
        if role != "player":
            account = self.state.accounts.by_name(name)
            self.state.accounts.set_role(account["id"], role)
        wire = await self.connect(client)
        await wire.expect("welcome")
        return Member(self, client, wire, name)

    @property
    def plugin(self):
        return self.state.plugins.loaded[PLUGIN].hooks

    def view(self, name):
        return next(view for view in self.state.plugins.views() if view.name == name)

    def audit(self):
        return [(row["actor"], row["action"], row["detail"])
                for row in self.state.moderation.log(20)]


class CreateTest(BuildCase):
    async def test_create_gives_ids_and_an_owner_and_tells_everyone(self):
        maker = await self.enter("Maker")
        watcher = await self.enter("Watcher", "player")
        ids = await maker.create(part(), part(shape="wedge", color=[1, 2, 3]))
        self.assertEqual(ids, [1, 2])
        name, data = await watcher.next()
        self.assertEqual(name, "created")
        self.assertEqual(data["rev"], 1)
        self.assertEqual([entry["id"] for entry in data["parts"]], ids)
        self.assertEqual({entry["owner"] for entry in data["parts"]}, {"Maker"})
        self.assertEqual(data["parts"][1], {"id": 2, "owner": "Maker",
                                            **part(shape="wedge", color=[1, 2, 3])})
        self.assertEqual(maker.heard, [("created", data)])

    async def test_changes_reach_everyone_with_rising_revisions(self):
        maker = await self.enter("Maker")
        watcher = await self.enter("Watcher", "player")
        (first,) = await maker.create()
        for name, items in (("transform", [placement(first)]), ("style", [finish(first)]),
                            ("light", [lamp(first, range=3.0)])):
            self.assertEqual((await maker.ask(name, items=items))[0], "accepted")
        self.assertEqual((await maker.ask("delete", ids=[first]))[0], "accepted")
        heard = [await watcher.next() for _ in range(5)]
        self.assertEqual([name for name, _ in heard],
                         ["created", "transformed", "styled", "lit", "deleted"])
        self.assertEqual([data["rev"] for _, data in heard], [1, 2, 3, 4, 5])
        self.assertEqual(heard[1][1]["items"], [placement(first)])
        self.assertEqual(heard[2][1]["items"], [finish(first)])
        self.assertEqual(heard[3][1]["items"], [lamp(first, range=3.0)])
        self.assertEqual(heard[4][1]["ids"], [first])

    async def test_changes_are_kept_whole(self):
        maker = await self.enter("Maker")
        (first,) = await maker.create()
        await maker.ask("transform", items=[placement(first)])
        await maker.ask("style", items=[finish(first)])
        await maker.ask("light", items=[lamp(first, face=4)])
        kept = (await maker.parts())[first]
        wanted = {**part(), **placement(first), **finish(first), **lamp(first, face=4)}
        self.assertEqual(kept, {"owner": "Maker", **wanted})

    async def test_rotation_a_little_off_length_is_made_exact(self):
        maker = await self.enter("Maker")
        (first,) = await maker.create(part(q=[0.0, 0.7074, 0.0, 0.7074]))
        turn = (await maker.parts())[first]["q"]
        self.assertAlmostEqual(sum(entry * entry for entry in turn), 1.0, places=12)


class RightsTest(BuildCase):
    async def test_players_may_change_nothing(self):
        maker = await self.enter("Maker")
        visitor = await self.enter("Visitor", "player")
        (first,) = await maker.create()
        requests = {
            "create": {"parts": [part()]},
            "transform": {"items": [placement(first)]},
            "style": {"items": [finish(first)]},
            "light": {"items": [lamp(first)]},
            "delete": {"ids": [first]},
        }
        for name, data in requests.items():
            self.assertEqual(await visitor.refused(name, **data), "Only builders may build.")
        self.assertEqual(await maker.parts(), {first: {"id": first, "owner": "Maker", **part()}})

    async def test_players_still_see_the_parts(self):
        maker = await self.enter("Maker")
        visitor = await self.enter("Visitor", "player")
        ids = await maker.create()
        self.assertEqual(list(await visitor.parts()), ids)

    async def test_builders_change_only_their_own_parts(self):
        maker = await self.enter("Maker")
        other = await self.enter("Other")
        (first,) = await maker.create()
        (second,) = await other.create()
        reason = "You may only change parts you made."
        self.assertEqual(await other.refused("transform", items=[placement(first)]), reason)
        self.assertEqual(await other.refused("style", items=[finish(first)]), reason)
        self.assertEqual(await other.refused("light", items=[lamp(first)]), reason)
        self.assertEqual(await other.refused("delete", ids=[first]), reason)
        mixed = [placement(second), placement(first)]
        self.assertEqual(await other.refused("transform", items=mixed), reason)
        kept = await maker.parts()
        self.assertEqual(kept[first], {"id": first, "owner": "Maker", **part()})
        self.assertEqual(kept[second], {"id": second, "owner": "Other", **part()})

    async def test_moderators_and_administrators_change_any_part(self):
        maker = await self.enter("Maker")
        (first, second) = await maker.create(part(), part())
        for name, role, target in (("Warden", "mod", first), ("Chief", "admin", second)):
            staff = await self.enter(name, role)
            self.assertEqual((await staff.ask("style", items=[finish(target)]))[0], "accepted")
            self.assertEqual((await staff.ask("delete", ids=[target]))[0], "accepted")
        self.assertEqual(await maker.parts(), {})

    async def test_a_missing_part_refuses_the_whole_request(self):
        maker = await self.enter("Maker")
        (first,) = await maker.create()
        items = [placement(first), placement(99)]
        self.assertEqual(await maker.refused("transform", items=items),
                         "A part no longer exists.")
        self.assertEqual(await maker.refused("delete", ids=[first, 99]),
                         "A part no longer exists.")
        self.assertEqual((await maker.parts())[first]["p"], part()["p"])

    async def test_a_demoted_builder_is_refused_at_once(self):
        maker = await self.enter("Maker")
        await maker.create()
        self.state.world.players[self.view("Maker").id].role = "player"
        self.assertEqual(await maker.refused("create", parts=[part()]),
                         "Only builders may build.")


class RulesTest(BuildCase):
    """Calls the plugin directly, past the host's own check of each frame."""

    BAD_PARTS = {
        "size too small": {"size": [0.009, 1.0, 1.0]},
        "size too large": {"size": [1.0, 102.5, 1.0]},
        "size negative": {"size": [1.0, 1.0, -1.0]},
        "size of two": {"size": [1.0, 1.0]},
        "size of four": {"size": [1.0, 1.0, 1.0, 1.0]},
        "size not a list": {"size": 1.0},
        "underground": {"p": [0.0, 0.0, RADIUS - 150.5]},
        "at the centre": {"p": [0.0, 0.0, 0.0]},
        "too high": {"p": [0.0, RADIUS + 400.5, 0.0]},
        "far off diagonally": {"p": [900.0, 900.0, 900.0]},
        "position of two": {"p": [0.0, 640.0]},
        "rotation too short": {"q": [0.0, 0.0, 0.0, 0.9]},
        "rotation too long": {"q": [1.0, 1.0, 0.0, 0.0]},
        "rotation zero": {"q": [0.0, 0.0, 0.0, 0.0]},
        "rotation of three": {"q": [0.0, 0.0, 1.0]},
        "colour too bright": {"color": [0, 0, 256]},
        "colour negative": {"color": [-1, 0, 0]},
        "colour as fractions": {"color": [0.5, 0.5, 0.5]},
        "colour with alpha": {"color": [1, 2, 3, 4]},
        "unknown shape": {"shape": "torus"},
        "shape not text": {"shape": 3},
        "unknown material": {"material": "wood"},
        "transparency above one": {"transparency": 1.01},
        "transparency negative": {"transparency": -0.01},
        "reflectance above one": {"reflectance": 2},
        "collide not a switch": {"collide": 1},
        "group negative": {"group": -1},
        "group too large": {"group": 2**31},
        "group not whole": {"group": 1.0},
        "light not an object": {"light": "point"},
        "unknown light": {"light": {**LIGHT_OFF, "kind": "surface"}},
        "light too long": {"light": {**LIGHT_OFF, "range": 12.5}},
        "light too bright": {"light": {**LIGHT_OFF, "brightness": 10.5}},
        "light too wide": {"light": {**LIGHT_OFF, "angle": 181.0}},
        "light on a seventh face": {"light": {**LIGHT_OFF, "face": 6}},
        "light colour wrong": {"light": {**LIGHT_OFF, "color": [0, 0]}},
        "light with more": {"light": {**LIGHT_OFF, "shadow": True}},
    }

    async def asyncSetUp(self):
        await super().asyncSetUp()
        self.maker = await self.enter("Maker")
        (self.first,) = await self.maker.create()
        self.before = await self.maker.parts()
        self.sent = 1

    async def direct(self, name, data):
        """Hands the plugin a message as the host would, and returns its reply."""
        await self.plugin.on_message(self.view("Maker"), name, data)
        ref = data.get("ref", 0) if isinstance(data, dict) else 0
        ref = ref if type(ref) is int and 0 <= ref < 2**31 else 0
        return await self.maker.reply(ref)

    async def assert_refused(self, name, data, label=""):
        self.sent += 1
        reply, said = await self.direct(name, {"ref": self.sent, **data})
        self.assertEqual(reply, "refused", f"{label}: {said}")
        self.assertTrue(said["reason"])
        self.assertEqual(await self.maker.parts(), self.before, label)

    async def test_bad_new_parts_are_refused(self):
        for label, change in self.BAD_PARTS.items():
            await self.assert_refused("create", {"parts": [part(**change)]}, label)

    async def test_numbers_must_be_finite_numbers(self):
        for value in NOT_NUMBERS:
            for field in ("p", "q", "size"):
                broken = part()
                broken[field] = [value] + broken[field][1:]
                await self.assert_refused("create", {"parts": [broken]}, f"{field}={value!r}")
            for field in ("transparency", "reflectance"):
                await self.assert_refused("create", {"parts": [part(**{field: value})]}, field)
            for field in ("range", "brightness", "angle"):
                light = {**LIGHT_OFF, field: value}
                await self.assert_refused("create", {"parts": [part(light=light)]}, field)

    async def test_parts_take_no_missing_and_no_extra_fields(self):
        for key in part():
            lacking = part()
            del lacking[key]
            await self.assert_refused("create", {"parts": [lacking]}, f"without {key}")
        await self.assert_refused("create", {"parts": [part(id=5)]}, "with an id")
        await self.assert_refused("create", {"parts": [part(owner="Other")]}, "with an owner")

    async def test_bad_placements_are_refused(self):
        for label, change in self.BAD_PARTS.items():
            if set(change) <= {"p", "q", "size"}:
                item = placement(self.first, **change)
                await self.assert_refused("transform", {"items": [item]}, label)
        await self.assert_refused("transform", {"items": [placement(0)]}, "id zero")
        await self.assert_refused("transform", {"items": [placement(2**31)]}, "id too large")
        await self.assert_refused("transform", {"items": [placement("1")]}, "id as text")
        extra = {**placement(self.first), "owner": "Other"}
        await self.assert_refused("transform", {"items": [extra]}, "placement with an owner")

    async def test_bad_finishes_and_lamps_are_refused(self):
        for label, change in self.BAD_PARTS.items():
            if set(change) <= set(finish(1)):
                item = finish(self.first, **change)
                await self.assert_refused("style", {"items": [item]}, label)
            if "light" in change:
                item = {"id": self.first, "light": change["light"]}
                await self.assert_refused("light", {"items": [item]}, label)
        shaped = {**finish(self.first), "shape": "sphere"}
        await self.assert_refused("style", {"items": [shaped]}, "finish with a shape")

    async def test_requests_must_list_a_fitting_number_of_distinct_parts(self):
        await self.assert_refused("create", {"parts": []}, "no parts")
        await self.assert_refused("create", {"parts": [part()] * 13}, "13 parts")
        await self.assert_refused("create", {"parts": part()}, "parts not a list")
        await self.assert_refused("transform", {"items": []}, "no items")
        await self.assert_refused("transform", {"items": [placement(self.first)] * 33}, "33")
        twice = [placement(self.first), placement(self.first)]
        await self.assert_refused("transform", {"items": twice}, "twice")
        await self.assert_refused("style", {"items": [finish(self.first)] * 2}, "twice")
        await self.assert_refused("light", {"items": [lamp(self.first)] * 25}, "25 lamps")
        await self.assert_refused("delete", {"ids": []}, "no ids")
        await self.assert_refused("delete", {"ids": [self.first, self.first]}, "twice")
        await self.assert_refused("delete", {"ids": list(range(1, 258))}, "257 ids")
        await self.assert_refused("delete", {"ids": [1.0]}, "id as a fraction")

    async def test_requests_take_exactly_their_fields(self):
        await self.assert_refused("create", {"items": [part()]}, "wrong list name")
        await self.assert_refused("create", {"parts": [part()], "owner": "x"}, "extra field")
        await self.assert_refused("delete", {}, "nothing")
        for data in (None, [], "delete", 5):
            await self.plugin.on_message(self.view("Maker"), "delete", data)
            reply, said = await self.maker.reply(0)
            self.assertEqual(reply, "refused", said)
        self.assertEqual(await self.maker.parts(), self.before)

    async def test_unknown_messages_are_ignored(self):
        await self.plugin.on_message(self.view("Maker"), "wipe", {"ref": 1})
        await self.plugin.on_message(self.view("Maker"), "accepted", {"ref": 1, "ids": []})
        self.assertFalse(await self.maker.wire.heard("plugin"))
        self.assertEqual(await self.maker.parts(), self.before)

    async def test_limits_of_what_is_allowed_are_accepted(self):
        edge = part(
            p=[0.0, RADIUS + 400.0, 0.0], size=[0.01, 102.4, 0.01], transparency=1,
            reflectance=1.0, group=2**31 - 1, color=[0, 255, 0],
            light={"kind": "spot", "range": 12, "brightness": 10, "color": [0, 0, 0],
                   "angle": 180, "face": 5},
        )
        deep = part(p=[RADIUS - 150.0, 0.0, 0.0])
        reply, said = await self.direct("create", {"ref": 2, "parts": [edge, deep]})
        self.assertEqual(reply, "accepted", said)

    async def test_hostile_values_never_break_the_plugin_or_what_it_keeps(self):
        chance = random.Random(2053)
        for round_number in range(SPOILT_ROUNDS):
            name, data = sound_request(chance, self.first)
            spoil(data, chance)
            await self.plugin.on_message(self.view("Maker"), name, data)
            reply, _ = await self.maker.reply(data["ref"] if data.get("ref") == SPOILT_REF else 0)
            self.assertIn(reply, REPLIES, round_number)
        for kept in (await self.maker.parts()).values():
            described = {key: value for key, value in kept.items() if key not in ("id", "owner")}
            self.assertEqual(rules.new_part(copy.deepcopy(described), RADIUS), described)
            self.assertEqual(kept["owner"], "Maker")


def sound_request(chance, target):
    """A well-formed request of a kind picked by `chance`, as (message name, data)."""
    requests = {
        "create": {"parts": [part()]},
        "transform": {"items": [placement(target)]},
        "style": {"items": [finish(target)]},
        "light": {"items": [lamp(target)]},
        "delete": {"ids": [target + 1000]},
    }
    name = chance.choice(list(requests))
    return name, {"ref": SPOILT_REF, **requests[name]}


def spoil(data, chance):
    """Replaces one value somewhere inside `data` with junk, or adds or removes a key."""
    holder, path = data, []
    while True:
        keys = list(holder) if isinstance(holder, dict) else list(range(len(holder)))
        key = chance.choice(keys)
        inner = holder[key]
        if not isinstance(inner, (dict, list)) or not inner or chance.random() < 0.25:
            break
        holder = inner
        path.append(key)
    action = chance.random()
    if action < 0.1 and isinstance(holder, dict):
        del holder[key]
    elif action < 0.2 and isinstance(holder, dict):
        holder["extra"] = chance.choice(JUNK)
    else:
        holder[key] = copy.deepcopy(chance.choice(JUNK))


class HostCheckTest(BuildCase):
    async def test_frames_that_break_messages_json_close_the_socket(self):
        broken = [
            ("create", {"ref": 1, "parts": [part(size=[0.0, 1.0, 1.0])]}),
            ("create", {"ref": 1, "parts": [part(shape="torus")]}),
            ("create", {"ref": 1, "parts": [part()] * 13}),
            ("transform", {"ref": 1, "items": [placement(1, p=[0.0, 0.0, 5000.0])]}),
            ("style", {"ref": 1, "items": [finish(1, color=[0, 0, 300])]}),
            ("delete", {"ref": 1, "ids": ["1"]}),
            ("created", {"rev": 1, "parts": []}),
            ("wiped", {"rev": 1}),
        ]
        for index, (name, data) in enumerate(broken):
            sender = await self.enter(f"Sender{index}")
            await sender.send(name, **data)
            self.assertTrue(await sender.wire.is_closed(), name)
        watcher = await self.enter("Watcher")
        self.assertEqual(await watcher.parts(), {})

    async def test_every_message_the_plugin_sends_fits_messages_json(self):
        spec = json.loads((Folders().plugins / PLUGIN / "messages.json").read_text())
        self.assertEqual(set(spec["client"]), {"create", "transform", "style", "light", "delete"})
        self.assertEqual(set(spec["types"]["shape"]["pattern"][2:-2].split("|")),
                         set(rules.SHAPES))
        self.assertEqual(set(spec["types"]["material"]["pattern"][2:-2].split("|")),
                         set(rules.MATERIALS))
        self.assertEqual(spec["types"]["extent"]["array"]["float"],
                         [rules.SMALLEST_SIDE, rules.LARGEST_SIDE])


class CapsTest(BuildCase):
    LIMITS = {"max_parts": 6, "max_parts_per_builder": 3}

    async def test_a_builder_has_a_cap(self):
        maker = await self.enter("Maker")
        await maker.create(part(), part())
        reason = await maker.refused("create", parts=[part(), part()])
        self.assertEqual(reason, "You have as many parts as a builder may (3).")
        await maker.create()
        self.assertIn("as a builder may", await maker.refused("create", parts=[part()]))
        self.assertEqual(len(await maker.parts()), 3)

    async def test_deleting_makes_room_again(self):
        maker = await self.enter("Maker")
        ids = await maker.create(part(), part(), part())
        await maker.ask("delete", ids=ids[:1])
        await maker.create()

    async def test_the_world_has_a_cap_that_binds_staff_too(self):
        for name in ("Maker", "Other"):
            await (await self.enter(name)).create(part(), part(), part())
        chief = await self.enter("Chief", "admin")
        reason = await chief.refused("create", parts=[part()])
        self.assertEqual(reason, "The world holds as many parts as it may (6).")

    async def test_staff_are_not_bound_by_the_builders_cap(self):
        warden = await self.enter("Warden", "mod")
        await warden.create(part(), part(), part(), part())


class RateTest(BuildCase):
    LIMITS = {"change_burst": 5, "changes_per_second": 1}

    async def test_changes_beyond_the_budget_are_refused(self):
        self.plugin.budget.clock = lambda: 100.0
        maker = await self.enter("Maker")
        ids = await maker.create(part(), part(), part())
        self.assertEqual((await maker.ask("delete", ids=ids[:2]))[0], "accepted")
        reason = await maker.refused("create", parts=[part()])
        self.assertEqual(reason, "You are changing parts too fast. Wait a moment.")
        self.assertEqual(await maker.refused("delete", ids=ids[2:]), reason)
        self.plugin.budget.clock = lambda: 101.5
        self.assertEqual((await maker.ask("delete", ids=ids[2:]))[0], "accepted")

    async def test_each_builder_has_their_own_budget(self):
        self.plugin.budget.clock = lambda: 100.0
        maker = await self.enter("Maker")
        other = await self.enter("Other")
        await maker.create(part(), part(), part(), part(), part())
        await maker.refused("create", parts=[part()])
        await other.create()

    async def test_refused_requests_cost_nothing(self):
        self.plugin.budget.clock = lambda: 100.0
        maker = await self.enter("Maker")
        for _ in range(8):
            await maker.refused("delete", ids=[50])
        await maker.create(part(), part(), part(), part(), part())


class BudgetTest(unittest.TestCase):
    def test_bucket_refills_steadily_up_to_its_burst(self):
        now = [0.0]
        budget = settings.Budget(10, 2, lambda: now[0])
        self.assertTrue(budget.spend("a", 10))
        self.assertFalse(budget.spend("a", 1))
        now[0] = 2.0
        self.assertTrue(budget.spend("a", 4))
        self.assertFalse(budget.spend("a", 1))
        now[0] = 1000.0
        self.assertFalse(budget.spend("a", 11))
        self.assertTrue(budget.spend("a", 10))

    def test_prune_forgets_full_buckets_only(self):
        now = [0.0]
        budget = settings.Budget(10, 1, lambda: now[0])
        budget.spend("a", 10)
        budget.spend("b", 1)
        now[0] = 2.0
        budget.prune()
        self.assertFalse(budget.spend("a", 5))
        now[0] = 20.0
        budget.prune()
        self.assertTrue(budget.spend("a", 10))


class SettingsTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folder = Path(self.temp.name)
        self.log = logging.getLogger("plugin.build.test")

    def test_defaults_are_written_the_first_time(self):
        self.assertEqual(settings.load(self.folder, self.log), settings.DEFAULTS)
        written = json.loads((self.folder / settings.FILE).read_text())
        self.assertEqual(written, settings.DEFAULTS)
        self.assertEqual(written["max_parts"], 2000)

    def test_known_counts_override_and_the_rest_is_ignored(self):
        written = {"max_parts": 50, "max_parts_per_builder": "many", "change_burst": 0,
                   "changes_per_second": True, "unknown": 5}
        (self.folder / settings.FILE).write_text(json.dumps(written))
        self.assertEqual(settings.load(self.folder, self.log),
                         {**settings.DEFAULTS, "max_parts": 50})

    def test_unreadable_file_means_the_defaults(self):
        for text in ("{", "[1, 2]", ""):
            (self.folder / settings.FILE).write_text(text)
            self.assertEqual(settings.load(self.folder, self.log), settings.DEFAULTS)


class RestartTest(BuildCase):
    async def restart(self):
        """Stops the server and starts another on the same folders."""
        for client in self.clients:
            await client.close()
        self.clients = []
        await self.server.close()
        self.app = build(self.settings(), self.folders)
        self.state = self.app[STATE]
        self.server = PlainServer(self.app)
        await self.server.start_server()

    async def again(self, name):
        """Signs an existing account in again and puts it in the world."""
        client = self.client()
        await self.post(client, "/api/login", {"name": name, "password": "correct horse battery"})
        wire = await self.connect(client)
        await wire.expect("welcome")
        return Member(self, client, wire, name)

    async def test_parts_and_revisions_outlive_a_restart(self):
        maker = await self.enter("Maker")
        ids = await maker.create(part(), part(shape="sphere"), part(shape="corner"))
        await maker.ask("style", items=[finish(ids[1])])
        await maker.ask("delete", ids=ids[2:])
        before = await maker.parts()
        await self.restart()
        maker = await self.again("Maker")
        page = await maker.page()
        self.assertEqual(page["rev"], 3)
        self.assertEqual({entry["id"]: entry for entry in page["parts"]}, before)
        self.assertEqual(before[ids[1]]["material"], "neon")
        self.assertEqual(await maker.create(), [4])
        self.assertEqual(maker.heard[-1][1]["rev"], 4)

    async def test_a_part_spoilt_on_disk_is_left_out(self):
        maker = await self.enter("Maker")
        ids = await maker.create(part(), part(), part())
        file = self.folders.data / "plugins" / PLUGIN / FILE
        await self.restart()
        await self.server.close()
        db = sqlite3.connect(file)
        with db:
            db.execute("UPDATE parts SET body = ? WHERE id = ?", ("{not json", ids[0]))
            huge = json.dumps(part(size=[9000.0, 1.0, 1.0]))
            db.execute("UPDATE parts SET body = ? WHERE id = ?", (huge, ids[1]))
        db.close()
        self.app = build(self.settings(), self.folders)
        self.state = self.app[STATE]
        self.server = PlainServer(self.app)
        await self.server.start_server()
        maker = await self.again("Maker")
        self.assertEqual(list(await maker.parts()), ids[2:])

    async def test_the_file_is_written_ahead(self):
        maker = await self.enter("Maker")
        await maker.create()
        db = sqlite3.connect(self.folders.data / "plugins" / PLUGIN / FILE)
        self.addCleanup(db.close)
        self.assertEqual(db.execute("PRAGMA journal_mode").fetchone()[0], "wal")
        self.assertEqual(db.execute("SELECT COUNT(*) FROM parts").fetchone()[0], 1)


class FullPageTest(BuildCase):
    async def test_a_full_page_is_small_enough_for_the_host_to_serve(self):
        maker = await self.enter("Maker")
        self.plugin.store.create("Maker", [part() for _ in range(520)])
        first = await maker.page()
        self.assertEqual(len(first["parts"]), 500)
        self.assertTrue(first["more"])
        last = await maker.page(first["parts"][-1]["id"])
        self.assertEqual(len(last["parts"]), 20)
        self.assertFalse(last["more"])
        self.assertEqual(len(await maker.parts()), 520)


class StoreTest(unittest.TestCase):
    def test_a_failed_write_changes_nothing(self):
        with tempfile.TemporaryDirectory() as folder:
            store = Store(Path(folder), RADIUS, logging.getLogger("plugin.build.test"))
            self.addCleanup(store.close)
            (made,) = store.create("Maker", [part()])
            with self.assertRaises(KeyError):
                store.change([{"id": made["id"] + 1, "p": [0.0, 0.0, 640.0]}])
            self.assertEqual(store.parts, {made["id"]: made})
            self.assertEqual(store.revision, 1)
            self.assertEqual(store.owned_by("maker"), [made["id"]])


class SnapshotTest(BuildCase):
    def setUp(self):
        module = sys.modules["server.plugins.build.plugin"]
        self.addCleanup(setattr, module, "PARTS_PER_PAGE", module.PARTS_PER_PAGE)

    async def asyncSetUp(self):
        await super().asyncSetUp()
        sys.modules["server.plugins.build.plugin"].PARTS_PER_PAGE = 3

    async def test_pages_follow_each_other_in_id_order(self):
        maker = await self.enter("Maker")
        ids = await maker.create(*[part() for _ in range(7)])
        first = await maker.page()
        self.assertEqual([entry["id"] for entry in first["parts"]], ids[:3])
        self.assertTrue(first["more"])
        self.assertEqual(first["limits"], settings.DEFAULTS)
        last = await maker.page(ids[5])
        self.assertEqual([entry["id"] for entry in last["parts"]], ids[6:])
        self.assertFalse(last["more"])
        self.assertEqual(list(await maker.parts()), ids)

    async def test_changes_between_pages_leave_no_gap_and_no_duplicate(self):
        maker = await self.enter("Maker")
        watcher = await self.enter("Watcher", "player")
        ids = await maker.create(*[part() for _ in range(8)])
        await watcher.next()
        pages = [await watcher.page()]
        await maker.ask("transform", items=[placement(ids[0])])
        await maker.ask("delete", ids=[ids[4]])
        pages.append(await watcher.page(pages[-1]["parts"][-1]["id"]))
        new = await maker.create(part(shape="sphere"))
        await maker.ask("style", items=[finish(ids[5])])
        while pages[-1]["more"]:
            pages.append(await watcher.page(pages[-1]["parts"][-1]["id"]))
        await maker.ask("light", items=[lamp(new[0])])
        heard = [await watcher.next() for _ in range(5)]
        self.assertEqual([data["rev"] for _, data in heard], [2, 3, 4, 5, 6])
        self.assertEqual(replay(pages, heard), await maker.parts())

    async def test_the_page_needs_a_session_and_a_sound_question(self):
        maker = await self.enter("Maker")
        response = await self.client().get(PAGE)
        self.assertEqual(response.status, 401)
        for after in ("-1", "x", "1.5", "99999999999", ""):
            await maker.page(after, status=400)
        self.assertEqual((await maker.page(2**31))["parts"], [])


def replay(pages, heard):
    """What a client holds after reading `pages` and then applying the changes it heard."""
    held = {entry["id"]: dict(entry) for page in pages for entry in page["parts"]}
    oldest = min(page["rev"] for page in pages)
    for _, data in heard:
        if data["rev"] > oldest:
            apply_change(held, data)
    return held


def apply_change(held, data):
    """Makes, alters and removes the parts one heard change names."""
    for entry in data.get("parts", []):
        held[entry["id"]] = dict(entry)
    for item in data.get("items", []):
        if item["id"] in held:
            held[item["id"]].update(item)
    for key in data.get("ids", []):
        held.pop(key, None)


class CommandTest(BuildCase):
    async def test_count_says_how_many_and_whose(self):
        maker = await self.enter("Maker")
        other = await self.enter("Other")
        await maker.create(part(), part())
        await other.create()
        self.assertEqual(await maker.say("/build count"), "3 of 2000 parts; 2 are yours.")
        self.assertEqual(await other.say("/build count"), "3 of 2000 parts; 1 are yours.")

    async def test_anything_else_shows_the_usage(self):
        maker = await self.enter("Maker")
        for text in ("/build", "/build clear", "/build count now", "/build wipe all", "/build x"):
            self.assertEqual(await maker.say(text), "Usage: /build count | clear NAME | wipe")

    async def test_players_have_no_build_command(self):
        visitor = await self.enter("Visitor", "player")
        self.assertEqual(await visitor.say("/build count"), "Unknown command. Try /help.")
        self.assertEqual(await visitor.say("/build wipe"), "Unknown command. Try /help.")

    async def test_clear_is_for_moderators_and_is_audited(self):
        maker = await self.enter("Maker")
        other = await self.enter("Other")
        warden = await self.enter("Warden", "mod")
        ids = await maker.create(part(), part())
        kept = await other.create()
        self.assertEqual(await other.say("/build clear Maker"), "Only moderators may do that.")
        self.assertEqual(len(await other.parts()), 3)
        self.assertEqual(self.audit(), [])
        self.assertEqual(await warden.say("/build clear maker"),
                         "Deleted 2 parts made by maker.")
        self.assertEqual(list(await warden.parts()), kept)
        self.assertEqual(self.audit(), [("Warden", "build.clear", "maker: 2 parts")])
        while (heard := await other.next())[0] != "deleted":
            pass
        self.assertEqual(heard[1], {"rev": 3, "ids": ids})
        self.assertEqual(await warden.say("/build clear Nobody"), "Nobody has no parts.")

    async def test_wipe_is_for_administrators_and_is_audited(self):
        maker = await self.enter("Maker")
        warden = await self.enter("Warden", "mod")
        chief = await self.enter("Chief", "admin")
        await maker.create(part(), part(), part())
        self.assertEqual(await warden.say("/build wipe"), "Only administrators may do that.")
        self.assertEqual(await maker.say("/build wipe"), "Only administrators may do that.")
        self.assertEqual(len(await maker.parts()), 3)
        self.assertEqual(await chief.say("/build wipe"), "Deleted all 3 parts.")
        self.assertEqual(await maker.parts(), {})
        self.assertEqual(self.audit(), [("Chief", "build.wipe", "3 parts")])
        while (heard := await warden.next())[0] != "wiped":
            pass
        self.assertEqual(heard[1], {"rev": 2})
        self.assertEqual(await maker.create(), [4])


class RulesUnitTest(unittest.TestCase):
    def test_new_part_returns_what_it_was_given_when_sound(self):
        self.assertEqual(rules.new_part(part(), RADIUS), part())

    def test_numbers_are_floats_and_never_booleans(self):
        self.assertIsInstance(rules.number(1, 0, 2, "x"), float)
        for value in NOT_NUMBERS:
            with self.assertRaises(rules.Refused):
                rules.number(value, -1e9, 1e9, "x")
        with self.assertRaises(rules.Refused):
            rules.whole(True, 0, 5, "x")

    def test_contract_refuses_what_json_cannot_say(self):
        with self.assertRaises(contract.Invalid):
            contract.parse('{"size": [NaN, 1, 1]}')


if __name__ == "__main__":
    unittest.main()
