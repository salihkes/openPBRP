"""Tests the in-memory rate limits."""

import unittest

from server.core.limits import Limiter, Window


class Clock:
    def __init__(self):
        self.now = 1000.0

    def __call__(self):
        return self.now


class WindowTest(unittest.TestCase):
    def test_allows_a_count_per_span(self):
        window = Window(3, 10)
        self.assertEqual([window.allow(0), window.allow(1), window.allow(2)], [True] * 3)
        self.assertFalse(window.allow(3))
        self.assertEqual(window.wait(4), 6)
        self.assertTrue(window.allow(10))
        self.assertFalse(window.allow(10.5))
        self.assertTrue(window.allow(11))

    def test_refused_events_are_not_counted(self):
        window = Window(1, 10)
        self.assertTrue(window.allow(0))
        for moment in range(1, 10):
            self.assertFalse(window.allow(moment))
        self.assertTrue(window.allow(10))


class LimiterTest(unittest.TestCase):
    def test_keys_are_limited_apart(self):
        clock = Clock()
        limiter = Limiter(2, 60, clock)
        self.assertEqual([limiter.wait("a"), limiter.wait("a")], [0, 0])
        self.assertEqual(limiter.wait("a"), 60)
        self.assertEqual(limiter.wait("b"), 0)
        clock.now += 59
        self.assertEqual(limiter.wait("a"), 1)
        clock.now += 1
        self.assertEqual(limiter.wait("a"), 0)

    def test_prune_forgets_idle_keys_only(self):
        clock = Clock()
        limiter = Limiter(2, 60, clock)
        limiter.wait("old")
        clock.now += 30
        limiter.wait("new")
        clock.now += 31
        limiter.prune()
        self.assertEqual(list(limiter.windows), ["new"])
        clock.now += 60
        limiter.prune()
        self.assertEqual(limiter.windows, {})


if __name__ == "__main__":
    unittest.main()
