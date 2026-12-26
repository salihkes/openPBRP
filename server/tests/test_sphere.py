"""Tests the geometry on the body: surface points and points scattered near one."""

import math
import unittest

from server.world.sphere import length, scattered, surface_point

RADIUS = 639.494
REACH = 6.0
SAMPLES = 500
SLACK = 1e-9


class GeometryTest(unittest.TestCase):
    def test_surface_point_follows_the_shared_convention(self):
        for (latitude, longitude), expected in {
            (0, 0): (0, 0, 1),
            (0, 90): (1, 0, 0),
            (90, 0): (0, 1, 0),
            (0, 180): (0, 0, -1),
            (-90, 50): (0, -1, 0),
        }.items():
            point = surface_point(latitude, longitude, 1.0)
            for got, wanted in zip(point, expected, strict=True):
                self.assertAlmostEqual(got, wanted)


class ScatterTest(unittest.TestCase):
    def assert_scattered_around(self, centre):
        """Every point lands within reach of the centre, as far from the body's centre as it is."""
        points = [scattered(centre, REACH) for _ in range(SAMPLES)]
        for point in points:
            self.assertLessEqual(math.dist(point, centre), REACH)
            self.assertAlmostEqual(length(point), length(centre), delta=SLACK * RADIUS)
        self.assertGreater(max(math.dist(point, centre) for point in points), REACH / 2)
        self.assertGreater(len(set(points)), SAMPLES // 2)

    def test_points_stay_within_reach_at_the_same_distance_from_the_centre(self):
        self.assert_scattered_around(surface_point(38.9, 30.6, RADIUS))
        self.assert_scattered_around(surface_point(-33.0, -151.0, RADIUS))

    def test_scatter_works_at_and_near_the_poles(self):
        for latitude in (90.0, -90.0, 89.9, -89.9, 82.0):
            self.assert_scattered_around(surface_point(latitude, 12.0, RADIUS))

    def test_scatter_spreads_to_every_side(self):
        centre = surface_point(0.0, 0.0, RADIUS)
        points = [scattered(centre, REACH) for _ in range(SAMPLES)]
        for axis in (0, 1):
            self.assertLess(min(point[axis] for point in points), -REACH / 2)
            self.assertGreater(max(point[axis] for point in points), REACH / 2)

    def test_zero_reach_returns_the_centre(self):
        centre = surface_point(38.9, 30.6, RADIUS)
        self.assertEqual(scattered(centre, 0.0), centre)
        self.assertEqual(scattered(centre, -1.0), centre)


if __name__ == "__main__":
    unittest.main()
