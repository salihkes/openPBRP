"""Places on the body: where players arrive, and the pads that act on whoever steps on them."""

import math

from server.world.sphere import offset, scattered, surface_point

# How far above or below a pad's surface someone still stands on it.
PAD_HEIGHT = 0.6


def _point(settings, radius):
    height = radius + settings["altitude"]
    return surface_point(settings["latitude"], settings["longitude"], height)


class Place:
    """Somewhere to arrive: near a point, not on it, and facing one way."""

    def __init__(self, settings, radius):
        self.point = _point(settings, radius)
        self.scatter = settings["scatter"]
        self.yaw = math.radians(settings.get("heading", 0.0))

    def arrival(self):
        return scattered(self.point, self.scatter)


class Pad:
    """Takes whoever steps on it to a place, or opens a window for them."""

    def __init__(self, settings, radius):
        self.point = _point(settings, radius)
        width, depth = settings["size"]
        self.half = (width / 2, depth / 2, PAD_HEIGHT)
        self.destination = Place(settings["to"], radius) if "to" in settings else None
        self.window = settings.get("opens", "")

    def holds(self, position):
        away = offset(self.point, position)
        return all(abs(axis) <= half for axis, half in zip(away, self.half, strict=True))
