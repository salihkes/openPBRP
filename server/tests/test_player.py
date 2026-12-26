"""Tests one player's speed allowance without a server."""

import unittest

from server.core.contract import Contract
from server.core.paths import Folders
from server.world.player import Player


class SpeedTest(unittest.TestCase):
    def test_speed_is_averaged_over_a_short_while(self):
        account = {"id": 1, "name": "abc", "role": "player", "muted_until": 0}
        limits = Contract(Folders().contract).limits
        player = Player(account, None, {}, (0.0, 0.0, 0.0), 0.0, limits, 100.0)
        speed = 10.0
        self.assertTrue(player.can_reach((5.0, 0, 0), 100.0, speed))
        self.assertFalse(player.can_reach((5.1, 0, 0), 100.0, speed))
        for tenth in range(1, 41):
            now, spot = 100.0 + tenth / 10, (tenth * 1.0, 0.0, 0.0)
            self.assertTrue(player.can_reach(spot, now, speed), tenth)
            player.step(spot, 0.0, 0, now)
        self.assertLessEqual(len(player.trail), 22)
        self.assertFalse(player.can_reach((70.0, 0, 0), 104.1, speed))
        self.assertTrue(player.can_reach((45.0, 0, 0), 104.1, speed))
        self.assertFalse(player.can_reach((70.0, 0, 0), 500.0, speed))
        self.assertTrue(player.can_reach((64.0, 0, 0), 500.0, speed))

if __name__ == "__main__":
    unittest.main()
