"""What a part may be: every number finite and in range, every name one of the known ones."""

import math

SHAPES = ("block", "sphere", "cylinder", "wedge", "corner")
MATERIALS = ("smooth_plastic", "plastic", "metal", "foil", "glass", "neon", "ice")
LIGHT_KINDS = ("none", "point", "spot")
SMALLEST_SIDE = 0.01
LARGEST_SIDE = 102.4
DEPTH_BELOW = 150.0
HEIGHT_ABOVE = 400.0
LONGEST_LIGHT = 12.0
BRIGHTEST_LIGHT = 10.0
WIDEST_LIGHT = 180.0
LAST_FACE = 5
LARGEST_ID = 2**31 - 1
TURN_SLACK = 1e-3
NEW_PART_KEYS = {
    "shape", "p", "q", "size", "color", "material", "transparency", "reflectance", "collide",
    "light", "group",
}
PLACEMENT_KEYS = {"id", "p", "q", "size"}
FINISH_KEYS = {"id", "color", "material", "transparency", "reflectance", "collide", "group"}
LAMP_KEYS = {"id", "light"}
LIGHT_KEYS = {"kind", "range", "brightness", "color", "angle", "face"}


class Refused(ValueError):
    """A change the server will not make; its text is told to the builder."""


def number(value, low, high, what):
    """A finite number within bounds, as a float."""
    if type(value) not in (int, float):
        raise Refused(f"{what} is not a number.")
    try:
        value = float(value)
    except OverflowError:
        raise Refused(f"{what} is not a finite number.") from None
    if not math.isfinite(value) or not low <= value <= high:
        raise Refused(f"{what} is out of range.")
    return value


def whole(value, low, high, what):
    if type(value) is not int or not low <= value <= high:
        raise Refused(f"{what} is not a whole number in range.")
    return value


def choice(value, known, what):
    if not isinstance(value, str) or value not in known:
        raise Refused(f"{what} is not known.")
    return value


def switch(value, what):
    if type(value) is not bool:
        raise Refused(f"{what} is not yes or no.")
    return value


def record(value, keys, what):
    """An object holding exactly the named keys."""
    if not isinstance(value, dict) or value.keys() != keys:
        raise Refused(f"{what} has the wrong fields.")
    return value


def numbers(value, count, low, high, what):
    if not isinstance(value, list) or len(value) != count:
        raise Refused(f"{what} needs {count} numbers.")
    return [number(entry, low, high, what) for entry in value]


def position(value, radius):
    """Metres from the planet's centre, within the shell where building is allowed."""
    reach = radius + HEIGHT_ABOVE
    point = numbers(value, 3, -reach, reach, "A position")
    if not radius - DEPTH_BELOW <= math.hypot(*point) <= reach:
        raise Refused("A part is too deep underground or too high.")
    return point


def turn(value):
    """A rotation as a unit quaternion; one a little off length is made exact."""
    quaternion = numbers(value, 4, -1.0 - TURN_SLACK, 1.0 + TURN_SLACK, "A rotation")
    length = math.hypot(*quaternion)
    if abs(length - 1.0) > TURN_SLACK:
        raise Refused("A rotation is not a unit quaternion.")
    return [entry / length for entry in quaternion]


def size(value):
    return numbers(value, 3, SMALLEST_SIDE, LARGEST_SIDE, "A size")


def color(value):
    if not isinstance(value, list) or len(value) != 3:
        raise Refused("A colour needs red, green and blue.")
    return [whole(entry, 0, 255, "A colour") for entry in value]


def light(value):
    record(value, LIGHT_KEYS, "A light")
    return {
        "kind": choice(value["kind"], LIGHT_KINDS, "A light's kind"),
        "range": number(value["range"], 0.0, LONGEST_LIGHT, "A light's range"),
        "brightness": number(value["brightness"], 0.0, BRIGHTEST_LIGHT, "A light's brightness"),
        "color": color(value["color"]),
        "angle": number(value["angle"], 0.0, WIDEST_LIGHT, "A light's angle"),
        "face": whole(value["face"], 0, LAST_FACE, "A light's face"),
    }


def part_id(value):
    return whole(value, 1, LARGEST_ID, "A part's id")


def placement(value, radius):
    record(value, PLACEMENT_KEYS, "A placement")
    return {
        "id": part_id(value["id"]),
        "p": position(value["p"], radius),
        "q": turn(value["q"]),
        "size": size(value["size"]),
    }


def finish(value):
    record(value, FINISH_KEYS, "A finish")
    return {
        "id": part_id(value["id"]),
        "color": color(value["color"]),
        "material": choice(value["material"], MATERIALS, "A material"),
        "transparency": number(value["transparency"], 0.0, 1.0, "Transparency"),
        "reflectance": number(value["reflectance"], 0.0, 1.0, "Reflectance"),
        "collide": switch(value["collide"], "Collision"),
        "group": whole(value["group"], 0, LARGEST_ID, "A group"),
    }


def lamp(value):
    record(value, LAMP_KEYS, "A lamp")
    return {"id": part_id(value["id"]), "light": light(value["light"])}


def new_part(value, radius):
    """A part as a builder describes it, before the server gives it an id and an owner."""
    record(value, NEW_PART_KEYS, "A part")
    look = finish({**{key: value[key] for key in FINISH_KEYS - {"id"}}, "id": 1})
    del look["id"]
    return {
        "shape": choice(value["shape"], SHAPES, "A shape"),
        "p": position(value["p"], radius),
        "q": turn(value["q"]),
        "size": size(value["size"]),
        **look,
        "light": light(value["light"]),
    }


def entries(value, most, what):
    """A list of at most `most` things, none of them missing."""
    if not isinstance(value, list) or not 0 < len(value) <= most:
        raise Refused(f"{what} must list 1 to {most} parts.")
    return value


def distinct(ids):
    if len(set(ids)) != len(ids):
        raise Refused("A part is listed twice.")
    return ids
