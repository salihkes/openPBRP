# What a pointer ray meets: parts by their true shapes, and the ground or the sea.
extends RefCounted

const Store := preload("res://plugins/build/store.gd")
const Solids := preload("res://plugins/build/solids.gd")
const REACH := 400.0
const GROUND_STEPS := 200
const SMALLEST_STEP := 0.25
const STEP_SHARE := 0.5
const BISECTIONS := 14

var _store: Store
var _planet: Node3D


func _init(store: Store, planet: Node3D) -> void:
	_store = store
	_planet = planet


# The nearest part a ray enters among those `allow` (part -> bool) accepts:
# {id, at, normal, distance}, or {} when it meets none.
func part_under(from: Vector3, dir: Vector3, allow: Callable) -> Dictionary:
	var found := {}
	var nearest := REACH
	for id: int in _store.ids():
		var part := _store.part(id)
		if part.is_empty() or not allow.call(part):
			continue
		var hit := meet(part, from, dir)
		if not hit.is_empty() and hit[0] < nearest:
			nearest = hit[0]
			found = {"id": id, "at": from + dir * nearest, "normal": hit[1], "distance": nearest}
	return found


# Where a ray reaches the ground or the water: {id: 0, at, normal, distance}, or {}.
func ground_under(from: Vector3, dir: Vector3) -> Dictionary:
	var travelled := 0.0
	var before := 0.0
	for step in GROUND_STEPS:
		var height := _height(from + dir * travelled)
		if height <= 0.0:
			return _ground_hit(from, dir, before, travelled)
		before = travelled
		travelled += maxf(SMALLEST_STEP, height * STEP_SHARE)
		if travelled > REACH:
			break
	return {}


# Whichever of a part and the ground the ray meets first.
func surface_under(from: Vector3, dir: Vector3, allow: Callable) -> Dictionary:
	var part := part_under(from, dir, allow)
	var ground := ground_under(from, dir)
	if part.is_empty() or (not ground.is_empty() and ground["distance"] < part["distance"]):
		return ground
	return part


# The parts `allow` accepts whose centres show inside a rectangle of the screen.
func parts_inside(area: Rect2, camera: Camera3D, allow: Callable) -> Array:
	var inside := []
	for id: int in _store.ids():
		var part := _store.part(id)
		if part.is_empty() or not allow.call(part) or camera.is_position_behind(part["at"]):
			continue
		if camera.global_position.distance_to(part["at"]) > REACH:
			continue
		if area.has_point(camera.unproject_position(part["at"])):
			inside.append(id)
	return inside


# [distance, outward normal] where a ray with a unit direction enters a part, or [].
static func meet(part: Dictionary, from: Vector3, dir: Vector3) -> Array:
	var to_centre: Vector3 = part["at"] - from
	var size: Vector3 = part["size"]
	var along := to_centre.dot(dir)
	if to_centre.length_squared() - along * along > size.length_squared() * 0.25:
		return []
	var own := Basis(part["turn"])
	var hit := Solids.ray(part["shape"], (-to_centre * own) / size, (dir * own) / size)
	if hit.is_empty():
		return []
	return [hit[0], (own * (hit[1] / size)).normalized()]


func _ground_radius(up: Vector3) -> float:
	return maxf(_planet.surface_radius(up), _planet.water_radius(up))


func _height(at: Vector3) -> float:
	return at.length() - _ground_radius(at.normalized())


func _ground_hit(from: Vector3, dir: Vector3, above: float, below: float) -> Dictionary:
	for i in BISECTIONS:
		var middle := (above + below) * 0.5
		if _height(from + dir * middle) > 0.0:
			above = middle
		else:
			below = middle
	var at := from + dir * above
	var up := at.normalized()
	var is_dry: bool = _planet.surface_radius(up) >= _planet.water_radius(up)
	var normal: Vector3 = _planet.surface_normal(up) if is_dry else up
	return {"id": 0, "at": at, "normal": normal, "distance": above}
