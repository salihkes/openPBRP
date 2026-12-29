# What is underfoot and in the way: the planet's bare ground, and buildings found by rays.
extends RefCounted

const WORLD_LAYER := 1
const FLOOR_LEAN := 0.7
const NO_WALL := []
const TINY := 1e-8

var _planet: Node3D


func _init(planet: Node3D) -> void:
	_planet = planet


# Distance from the centre to the bare ground along a unit direction: the outermost, or what is
# under someone at a height.
func terrain(up: Vector3, height := INF) -> float:
	return _planet.floor_radius(up, height)


# Distance from the centre to the rock over someone at a height, or INF under open sky.
func roof(up: Vector3, height: float) -> float:
	return _planet.ceiling_radius(up, height)


# True where the ground has passages through it.
func is_hollow(up: Vector3) -> bool:
	return _planet.has_volume_at(up)


# Distance from the centre to the water surface, or 0.0 where the ground is dry.
func water(up: Vector3, height := INF) -> float:
	var level: float = _planet.water_radius(up)
	return level if level > terrain(up, height) and level < roof(up, height) else 0.0


# The highest thing to stand on at or below top (a distance from the centre): a floor or the ground.
func floor_below(up: Vector3, top: float) -> float:
	var ground := terrain(up, top)
	if top <= ground:
		return ground
	var hit := ray(up * top, up * ground)
	return ground if hit.is_empty() else maxf(ground, (hit["position"] as Vector3).length())


# [distance, outward normal lying in the ground plane] of a wall within reach, or NO_WALL.
func wall(from: Vector3, toward: Vector3, reach: float) -> Array:
	var hit := ray(from, from + toward * reach)
	if hit.is_empty():
		return NO_WALL
	var up := from.normalized()
	var normal: Vector3 = hit["normal"]
	var flat := normal - up * normal.dot(up)
	if absf(normal.dot(up)) > FLOOR_LEAN or flat.length_squared() < TINY:
		return NO_WALL
	return [from.distance_to(hit["position"]), flat.normalized()]


# Distance to whatever hangs overhead within reach, or INF.
func ceiling(from: Vector3, reach: float) -> float:
	var hit := ray(from, from + from.normalized() * reach)
	return INF if hit.is_empty() else from.distance_to(hit["position"])


# How far a sight line from from toward to stays clear of buildings and of the ground.
func clear_distance(from: Vector3, to: Vector3, steps: int, margin: float) -> float:
	var length := from.distance_to(to)
	var hit := ray(from, to)
	if not hit.is_empty():
		length = from.distance_to(hit["position"])
	for i in range(1, steps + 1):
		var at := from.lerp(to, float(i) / steps)
		if at.length() < terrain(at.normalized(), at.length()) + margin:
			return minf(length, from.distance_to(to) * float(i - 1) / steps)
	return length


func ray(from: Vector3, to: Vector3) -> Dictionary:
	if not _planet.is_inside_tree() or from.is_equal_approx(to):
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_LAYER)
	return _planet.get_world_3d().direct_space_state.intersect_ray(query)
