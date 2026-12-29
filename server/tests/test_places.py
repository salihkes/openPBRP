"""Tests the places a server lets players go to, its pads, and a server that has neither."""

import math
import unittest

from server.tests.support import ServerCase
from server.world.places import Pad, Place

RADIUS = 1000.0
SQUARE = {"latitude": 0.0, "longitude": 90.0, "altitude": 0.0, "heading": 90.0, "scatter": 0.0}
TOWER = {"latitude": 0.0, "longitude": 0.0, "altitude": 50.0, "heading": 180.0, "scatter": 0.0}
LOCATIONS = [
    {"id": "tower", "title": "The Tower", **TOWER},
    {"id": "square", "title": "The Square", **SQUARE},
]
PADS = [
    {"latitude": 0.0, "longitude": 0.2, "altitude": 50.0, "size": [2.0, 1.0], "to": SQUARE},
    {"latitude": 0.0, "longitude": -0.2, "altitude": 50.0, "size": [2.0, 1.0], "opens": "help"},
]
BESIDE = {"latitude": 0.0, "longitude": -0.1, "altitude": 50.0, "scatter": 0.0}


def spot(settings):
    return list(Place({"scatter": 0.0, **settings}, RADIUS).point)


class PlacesCase(ServerCase):
    SETTINGS = {"radius": RADIUS, "locations": LOCATIONS, "pads": PADS}

    async def step_to(self, wire, settings):
        await wire.send("move", p=spot(settings), yaw=0.0, s=1)

    def assert_at(self, frame, settings):
        self.assertLess(math.dist(frame["p"], spot(settings)), 0.01)
        self.assertAlmostEqual(frame["yaw"], math.radians(settings["heading"]))


class LocationsTest(PlacesCase):
    async def test_players_are_told_the_places_and_arrive_at_the_first(self):
        _, welcome = await self.join("First_One")
        self.assertEqual(welcome["locations"], [
            {"id": "tower", "title": "The Tower"}, {"id": "square", "title": "The Square"},
        ])
        self.assert_at({"p": welcome["you"]["p"], "yaw": welcome["you"]["yaw"]}, TOWER)

    async def test_home_takes_a_player_to_a_place(self):
        wire, _ = await self.join("First_One")
        await wire.send("chat", text="/home square")
        self.assert_at(await wire.expect("teleport"), SQUARE)
        await wire.send("chat", text="/home")
        self.assert_at(await wire.expect("teleport"), TOWER)
        self.assertEqual(await self.command(wire, "/home moon"), "Places: tower, square")


class PadsTest(PlacesCase):
    async def test_a_pad_takes_a_player_to_its_place(self):
        wire, _ = await self.join("First_One")
        await self.step_to(wire, PADS[0])
        self.assert_at(await wire.expect("teleport"), SQUARE)

    async def test_a_pad_opens_its_window_once_until_the_player_steps_off(self):
        wire, _ = await self.join("First_One")
        await self.step_to(wire, PADS[1])
        self.assertEqual((await wire.expect("open"))["window"], "help")
        await self.step_to(wire, PADS[1])
        self.assertFalse(await wire.heard("open"))
        await self.step_to(wire, BESIDE)
        await self.step_to(wire, PADS[1])
        self.assertEqual((await wire.expect("open"))["window"], "help")

    async def test_a_pad_ends_at_its_edges(self):
        pad = Pad(PADS[0], RADIUS)
        x, y, z = pad.point
        self.assertTrue(pad.holds((x, y + 0.4, z)))
        self.assertFalse(pad.holds((x, y + 0.6, z)))
        self.assertTrue(pad.holds((x, y, z - 0.9)) or pad.holds((x - 0.9, y, z)))
        self.assertFalse(pad.holds(spot({**PADS[0], "altitude": 51.0})))


class NoPlacesTest(ServerCase):
    async def test_home_goes_home_whatever_follows_it(self):
        wire, welcome = await self.join("First_One")
        self.assertEqual(welcome["locations"], [])
        for text in ("/home", "/home square"):
            await wire.send("chat", text=text)
            self.assertEqual((await wire.expect("teleport"))["yaw"], 0.0)
            self.assertEqual(await self.notice(wire), "You are home.")


if __name__ == "__main__":
    unittest.main()
