# What a part is on the client, and its strict translation from and to the server's messages.
extends RefCounted

const Units := preload("res://plugins/build/units.gd")
const SHAPES := ["block", "sphere", "cylinder", "wedge", "corner"]
const SHAPE_LABELS := {
	"block": "Block",
	"sphere": "Sphere",
	"cylinder": "Cylinder",
	"wedge": "Wedge",
	"corner": "Corner wedge",
}
const MATERIALS := ["smooth_plastic", "plastic", "metal", "foil", "glass", "neon", "ice"]
const MATERIAL_LABELS := {
	"smooth_plastic": "Smooth plastic",
	"plastic": "Plastic",
	"metal": "Metal",
	"foil": "Foil",
	"glass": "Glass",
	"neon": "Neon",
	"ice": "Ice",
}
const UNLIT := "none"
const POINT := "point"
const SPOT := "spot"
const LIGHT_KINDS := [UNLIT, POINT, SPOT]
const FACE_LABELS := ["Front", "Back", "Left", "Right", "Top", "Bottom"]
const FACE_NORMALS := [
	Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN,
]
const SMALLEST_SIDE := 0.01
const LARGEST_SIDE := 102.4
const FARTHEST := 1100.0
const LONGEST_LIGHT := 12.0
const BRIGHTEST_LIGHT := 10.0
const WIDEST_LIGHT := 180.0
const LARGEST_ID := 2147483647
const LARGEST_REVISION := 1 << 53
const BRIGHTEST_CHANNEL := 255.0
const CHANNELS := 3
const TURN_SLACK := 0.001
const PLACE_STEP := 0.0001
const TURN_STEP := 0.000001
const SHARE_STEP := 0.001
const DEFAULT_COLOR := Color8(163, 162, 165)
const DEFAULT_SIZES := {
	"block": Vector3(4, 1, 2),
	"sphere": Vector3(2, 2, 2),
	"cylinder": Vector3(2, 2, 2),
	"wedge": Vector3(4, 1, 2),
	"corner": Vector3(2, 2, 2),
}
const NO_LIGHT := {
	"kind": UNLIT,
	"range": 1.6,
	"brightness": 1.0,
	"color": Color.WHITE,
	"angle": 90.0,
	"face": 0,
}
const POINT_RANGE := 1.6
const SPOT_RANGE := 3.2


# A new part of a shape, as the New Part tool makes it. Its id is given later.
static func fresh(shape: String, at: Vector3, turn: Quaternion) -> Dictionary:
	return {
		"id": 0,
		"owner": "",
		"shape": shape,
		"at": at,
		"turn": turn,
		"size": Units.metres3(DEFAULT_SIZES[shape]),
		"color": DEFAULT_COLOR,
		"material": "plastic",
		"transparency": 0.0,
		"reflectance": 0.0,
		"collide": true,
		"light": NO_LIGHT.duplicate(),
		"group": 0,
	}


static func copy(part: Dictionary) -> Dictionary:
	return part.duplicate(true)


# The transform that carries the unit cube onto the part's box.
static func boxed(part: Dictionary) -> Transform3D:
	return Transform3D(Basis(part["turn"]) * Basis.from_scale(part["size"]), part["at"])


# Exact, as a nudge of a millimetre this far from the planet's centre is within the engine's
# idea of "about equal".
static func same_placement(a: Dictionary, b: Dictionary) -> bool:
	return a["at"] == b["at"] and a["turn"] == b["turn"] and a["size"] == b["size"]


static func same_finish(a: Dictionary, b: Dictionary) -> bool:
	return (a["color"] as Color).is_equal_approx(b["color"]) and a["material"] == b["material"] \
			and is_equal_approx(a["transparency"], b["transparency"]) \
			and is_equal_approx(a["reflectance"], b["reflectance"]) \
			and a["collide"] == b["collide"] and a["group"] == b["group"]


static func same_light(a: Dictionary, b: Dictionary) -> bool:
	var one: Dictionary = a["light"]
	var other: Dictionary = b["light"]
	return one["kind"] == other["kind"] and is_equal_approx(one["range"], other["range"]) \
			and is_equal_approx(one["brightness"], other["brightness"]) \
			and (one["color"] as Color).is_equal_approx(other["color"]) \
			and is_equal_approx(one["angle"], other["angle"]) and one["face"] == other["face"]


# A whole part from the server, or {} when anything about it is not as agreed.
static func from_wire(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var part := {"id": whole(data.get("id"), 1, LARGEST_ID), "owner": data.get("owner")}
	part["shape"] = data.get("shape")
	part.merge(placement_from_wire(data))
	part.merge(finish_from_wire(data))
	part["light"] = light_from_wire(data.get("light"))
	var sound: bool = part["id"] > 0 and part["owner"] is String and part["shape"] in SHAPES
	sound = sound and part.has("at") and part.has("color") and not part["light"].is_empty()
	return part if sound else {}


# The at, turn and size of a server item, or {} when they are not sound.
static func placement_from_wire(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var at := numbers(data.get("p"), 3, -FARTHEST, FARTHEST)
	var turn := numbers(data.get("q"), 4, -1.0 - TURN_SLACK, 1.0 + TURN_SLACK)
	var size := numbers(data.get("size"), 3, SMALLEST_SIDE, LARGEST_SIDE)
	if at.is_empty() or turn.is_empty() or size.is_empty():
		return {}
	var rotation := Quaternion(turn[0], turn[1], turn[2], turn[3])
	if absf(rotation.length() - 1.0) > TURN_SLACK:
		return {}
	return {
		"at": Vector3(at[0], at[1], at[2]),
		"turn": rotation.normalized(),
		"size": Vector3(size[0], size[1], size[2]),
	}


static func finish_from_wire(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var finish := {
		"color": color_from_wire(data.get("color")),
		"material": data.get("material"),
		"transparency": number(data.get("transparency"), 0.0, 1.0),
		"reflectance": number(data.get("reflectance"), 0.0, 1.0),
		"collide": data.get("collide"),
		"group": whole(data.get("group"), 0, LARGEST_ID),
	}
	var sound: bool = finish["color"] != null and finish["material"] in MATERIALS
	sound = sound and not is_nan(finish["transparency"]) and not is_nan(finish["reflectance"])
	sound = sound and finish["collide"] is bool and finish["group"] >= 0
	return finish if sound else {}


static func light_from_wire(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var light := {
		"kind": data.get("kind"),
		"range": number(data.get("range"), 0.0, LONGEST_LIGHT),
		"brightness": number(data.get("brightness"), 0.0, BRIGHTEST_LIGHT),
		"color": color_from_wire(data.get("color")),
		"angle": number(data.get("angle"), 0.0, WIDEST_LIGHT),
		"face": whole(data.get("face"), 0, FACE_LABELS.size() - 1),
	}
	var sound: bool = light["kind"] in LIGHT_KINDS and light["color"] != null
	sound = sound and not is_nan(light["range"]) and not is_nan(light["brightness"])
	sound = sound and not is_nan(light["angle"]) and light["face"] >= 0
	return light if sound else {}


# The part as a builder describes a new one to the server.
static func to_new(part: Dictionary) -> Dictionary:
	var described := placement(part)
	described.merge(finish(part))
	described.erase("id")
	described["shape"] = part["shape"]
	described["light"] = light_to_wire(part["light"])
	return described


static func placement(part: Dictionary) -> Dictionary:
	var at: Vector3 = (part["at"] as Vector3).limit_length(FARTHEST)
	var turn: Quaternion = part["turn"]
	var size: Vector3 = clamp_size(part["size"])
	return {
		"id": int(part["id"]),
		"p": rounded([at.x, at.y, at.z], PLACE_STEP, -FARTHEST, FARTHEST),
		"q": rounded([turn.x, turn.y, turn.z, turn.w], TURN_STEP, -1.0, 1.0),
		"size": rounded([size.x, size.y, size.z], PLACE_STEP, SMALLEST_SIDE, LARGEST_SIDE),
	}


static func finish(part: Dictionary) -> Dictionary:
	return {
		"id": int(part["id"]),
		"color": color_to_wire(part["color"]),
		"material": part["material"],
		"transparency": share(part["transparency"], 1.0),
		"reflectance": share(part["reflectance"], 1.0),
		"collide": bool(part["collide"]),
		"group": int(part["group"]),
	}


static func lamp(part: Dictionary) -> Dictionary:
	return {"id": int(part["id"]), "light": light_to_wire(part["light"])}


static func light_to_wire(light: Dictionary) -> Dictionary:
	return {
		"kind": light["kind"],
		"range": share(light["range"], LONGEST_LIGHT),
		"brightness": share(light["brightness"], BRIGHTEST_LIGHT),
		"color": color_to_wire(light["color"]),
		"angle": share(light["angle"], WIDEST_LIGHT),
		"face": int(light["face"]),
	}


static func clamp_size(size: Vector3) -> Vector3:
	return size.clamp(Vector3.ONE * SMALLEST_SIDE, Vector3.ONE * LARGEST_SIDE)


static func color_to_wire(color: Color) -> Array:
	return [color.r8, color.g8, color.b8]


# A colour from three whole numbers 0 to 255, or null.
static func color_from_wire(data: Variant) -> Variant:
	var channels := numbers(data, CHANNELS, 0.0, BRIGHTEST_CHANNEL)
	if channels.is_empty() or channels.any(func(value): return value != floorf(value)):
		return null
	return Color8(int(channels[0]), int(channels[1]), int(channels[2]))


# The finite number in data within bounds, or NAN.
static func number(data: Variant, low: float, high: float) -> float:
	if not (data is float or data is int):
		return NAN
	var value := float(data)
	return value if is_finite(value) and value >= low and value <= high else NAN


# The whole number in data within bounds, or -1. JSON gives every number as a float.
static func whole(data: Variant, low: int, high: int) -> int:
	var value := number(data, low, high)
	return int(value) if not is_nan(value) and value == floorf(value) else -1


# A list of exactly count finite numbers within bounds, or [].
static func numbers(data: Variant, count: int, low: float, high: float) -> Array:
	if not data is Array or data.size() != count:
		return []
	var values := []
	for entry: Variant in data:
		var value := number(entry, low, high)
		if is_nan(value):
			return []
		values.append(value)
	return values


# Rounding may step just past a bound, and the server drops a player whose numbers do.
static func rounded(values: Array, step: float, low: float, high: float) -> Array:
	return values.map(func(value): return clampf(snappedf(value, step), low, high))


static func share(value: float, most: float) -> float:
	return clampf(snappedf(value, SHARE_STEP), 0.0, most)
