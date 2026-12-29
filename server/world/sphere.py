"""Geometry on the body: points on its surface and points scattered near one of them."""

import math
import random

POLE = (0.0, 1.0, 0.0)
SIDE = (1.0, 0.0, 0.0)
NEAR_POLE = 0.99


def surface_point(latitude, longitude, distance):
    """A point `distance` from the centre, above the given degrees of latitude and longitude."""
    lat, lon = math.radians(latitude), math.radians(longitude)
    direction = (math.cos(lat) * math.sin(lon), math.sin(lat), math.cos(lat) * math.cos(lon))
    return scaled(direction, distance)


def scattered(centre, reach):
    """A point as far from the body's centre as `centre`, up to `reach` metres from it."""
    if reach <= 0.0:
        return centre
    east, north = _tangents(centre)
    distance = reach * math.sqrt(random.random())
    angle = random.uniform(0.0, math.tau)
    along, across = distance * math.cos(angle), distance * math.sin(angle)
    moved = added(added(centre, scaled(east, along)), scaled(north, across))
    return scaled(unit(moved), length(centre))


def offset(centre, point):
    """How far `point` is from `centre` to the east, to the north and upward, in metres."""
    away = added(point, scaled(centre, -1.0))
    east, north = _tangents(centre)
    return dot(away, east), dot(away, north), dot(away, unit(centre))


def length(vector):
    return math.sqrt(sum(axis * axis for axis in vector))


def added(a, b):
    return tuple(x + y for x, y in zip(a, b, strict=True))


def scaled(vector, factor):
    return tuple(factor * axis for axis in vector)


def unit(vector):
    size = length(vector)
    return tuple(axis / size for axis in vector)


def dot(a, b):
    return sum(x * y for x, y in zip(a, b, strict=True))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _tangents(point):
    """Unit vectors pointing east and north along the surface at `point`."""
    up = unit(point)
    pole = POLE if abs(up[1]) < NEAR_POLE else SIDE
    east = unit(cross(pole, up))
    return east, cross(up, east)
