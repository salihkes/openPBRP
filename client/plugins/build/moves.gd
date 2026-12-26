# The arithmetic of moving, resizing and rotating parts.
extends RefCounted

const Parts := preload("res://plugins/build/parts.gd")
const Units := preload("res://plugins/build/units.gd")
const GLOBAL := "global"
const LOCAL := "local"
const LAST := "last"
const CENTER := "center"
const HANDLES := 6
const PARALLEL := 1.0e-6
const GRAZING := 1.0e-4


# Handles are numbered 0 to 5: +x, -x, +y, -y, +z, -z of the frame they sit on.
static func axis(handle: int) -> int:
	return handle >> 1


static func direction(basis: Basis, handle: int) -> Vector3:
	return basis[axis(handle)] * (1.0 if handle % 2 == 0 else -1.0)


# How far a part reaches from its centre along a unit direction, taking it for its box.
static func reach(part: Dictionary, along: Vector3) -> float:
	var own := Basis(part["turn"])
	var half: Vector3 = part["size"] * 0.5
	return absf(along.dot(own.x)) * half.x + absf(along.dot(own.y)) * half.y \
			+ absf(along.dot(own.z)) * half.z


# The box around parts along a basis' axes: {centre, half}.
static func bounds(parts: Array, basis: Basis) -> Dictionary:
	var low := Vector3.INF
	var high := -Vector3.INF
	for part: Dictionary in parts:
		for i in 3:
			var middle: float = basis[i].dot(part["at"])
			var extent := reach(part, basis[i])
			low[i] = minf(low[i], middle - extent)
			high[i] = maxf(high[i], middle + extent)
	return {"centre": basis * ((low + high) * 0.5), "half": (high - low) * 0.5}


# The frame handles sit on: the planet's east, up, south at the parts in global mode, else
# the axes of the focus part.
static func frame(mode: String, parts: Array, focus: Dictionary) -> Basis:
	if mode == GLOBAL or mode == CENTER:
		var middle := Vector3.ZERO
		for part: Dictionary in parts:
			middle += part["at"]
		return Units.frame(middle / maxf(parts.size(), 1.0))
	return Basis(focus["turn"])


# Copies of parts moved by distance along a handle: every part along the frame's axis, or
# in local mode each along its own.
static func moved(parts: Array, mode: String, basis: Basis, handle: int, distance: float) -> Array:
	var shifted := []
	for part: Dictionary in parts:
		var axes := Basis(part["turn"]) if mode == LOCAL else basis
		shifted.append(shift(part, direction(axes, handle) * distance))
	return shifted


static func shift(part: Dictionary, offset: Vector3) -> Dictionary:
	var copy := Parts.copy(part)
	copy["at"] = part["at"] + offset
	return copy


# The growth of an axis that keeps every part's side within what the server allows.
static func limit_growth(parts: Array, axis_index: int, growth: float) -> float:
	for part: Dictionary in parts:
		var side: float = part["size"][axis_index]
		growth = clampf(growth, Parts.SMALLEST_SIDE - side, Parts.LARGEST_SIDE - side)
	return growth


# Copies of parts with the face under a handle pulled out by distance; with both, the opposite
# face moves as far the other way and the centre stays.
static func resized(parts: Array, both: bool, handle: int, distance: float) -> Array:
	var index := axis(handle)
	var growth := limit_growth(parts, index, distance * (2.0 if both else 1.0))
	var sized := []
	for part: Dictionary in parts:
		var copy := Parts.copy(part)
		copy["size"][index] += growth
		if not both:
			copy["at"] += direction(Basis(part["turn"]), handle) * growth * 0.5
		sized.append(copy)
	return sized


# Copies of parts turned by angle (radians, right-handed) about an axis of the frame through
# pivot; in local mode each part turns about its own axis and centre.
static func rotated(parts: Array, mode: String, basis: Basis, pivot: Vector3, axis_index: int,
		angle: float) -> Array:
	var turned := []
	for part: Dictionary in parts:
		var copy := Parts.copy(part)
		var own: Quaternion = part["turn"]
		if mode == LOCAL:
			copy["turn"] = (Quaternion(Basis(own)[axis_index], angle) * own).normalized()
		else:
			var spin := Quaternion(basis[axis_index], angle)
			copy["turn"] = (spin * own).normalized()
			copy["at"] = pivot + spin * (part["at"] - pivot)
		turned.append(copy)
	return turned


# Where along an axis line a pointer ray comes nearest: metres from axis_from along axis_dir.
# Both directions are unit vectors.
static func along_axis(ray_from: Vector3, ray_dir: Vector3, axis_from: Vector3,
		axis_dir: Vector3) -> float:
	var apart := ray_from - axis_from
	var lean := ray_dir.dot(axis_dir)
	var slack := 1.0 - lean * lean
	if slack < PARALLEL:
		return axis_dir.dot(apart)
	return (axis_dir.dot(apart) - lean * ray_dir.dot(apart)) / slack


# The angle around an axis through centre at which a pointer ray crosses the axis' plane,
# measured right-handed from a reference direction in that plane; NAN when it never does.
static func angle_about(ray_from: Vector3, ray_dir: Vector3, centre: Vector3, around: Vector3,
		reference: Vector3) -> float:
	var steepness := ray_dir.dot(around)
	if absf(steepness) < GRAZING:
		return NAN
	var reached := (centre - ray_from).dot(around) / steepness
	if reached < 0.0:
		return NAN
	var arm := ray_from + ray_dir * reached - centre
	return atan2(arm.dot(around.cross(reference)), arm.dot(reference))


# A unit direction square to an axis, to measure angles from.
static func square_to(around: Vector3) -> Vector3:
	var other := Vector3.UP if absf(around.y) < 0.9 else Vector3.RIGHT
	return around.cross(other).normalized()


# The offset that rests a grabbed part on a surface point with that normal, its slide along
# the surface since start snapped to the increment.
static func rest_offset(grabbed: Dictionary, point: Vector3, normal: Vector3,
		increment: float) -> Vector3:
	var offset: Vector3 = point + normal * reach(grabbed, normal) - grabbed["at"]
	var across := square_to(normal)
	var along := normal.cross(across)
	return normal * offset.dot(normal) + across * Units.snap(offset.dot(across), increment) \
			+ along * Units.snap(offset.dot(along), increment)
