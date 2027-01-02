# What is underfoot and in the way: the bare ground, what rays find, and decks with a plan.
extends RefCounted

const Solids := preload("res://src/core/solids.gd")
const FLOOR_LEAN := 0.7
const NO_WALL := []
const TINY := 1e-8

var _planet: Node3D
# What the decks made of the last step, while the walker is on them: the floor under it and
# the ceiling over it, as points, and the decks' own up.
var _deck := {}


# Every place and direction, given or returned, is in the planet's own metres.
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


# Where decks that moved have taken feet that stood at a point: a lift, a ship. The point
# itself where nothing carries. Ask once a frame, before the step.
func carried(at: Vector3) -> Vector3:
	if not _planet.is_inside_tree():
		return at
	for decks: Object in Solids.decks():
		var taken: Variant = decks.carry(_planet.to_global(at))
		if taken is Vector3:
			return _planet.to_local(taken)
	return at


# Where a step ends on decks, whose plan answers for the walls, or null off them. The floor
# and ceiling found there answer floor_below and ceiling until the next step is asked after.
func step_on_decks(from: Vector3, to: Vector3) -> Variant:
	_deck = {}
	if not _planet.is_inside_tree():
		return null
	for decks: Object in Solids.decks():
		var found: Dictionary = decks.walk(_planet.to_global(from), _planet.to_global(to))
		if found.is_empty():
			continue
		_deck = {"floor": _planet.to_local(found["floor"])}
		_deck["up"] = (_planet.global_basis.inverse() * (found["up"] as Vector3)).normalized()
		if found.has("ceiling"):
			_deck["ceiling"] = _planet.to_local(found["ceiling"])
		return _planet.to_local(found["feet"])
	return null


# The highest thing to stand on at or below top (a distance from the centre): a floor or the ground.
func floor_below(up: Vector3, top: float) -> float:
	if not _deck.is_empty():
		return _along(up, _deck["floor"])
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
	if not _deck.is_empty():
		var room := INF
		if _deck.has("ceiling"):
			room = _along(from.normalized(), _deck["ceiling"]) - from.length()
		return room if room <= reach else INF
	var hit := ray(from, from + from.normalized() * reach)
	return INF if hit.is_empty() else from.distance_to(hit["position"])


# How far a sight line from from toward to stays clear of buildings and of the ground.
func clear_distance(from: Vector3, to: Vector3, steps: int, margin: float) -> float:
	var length := from.distance_to(to)
	var hit := ray(from, to, Solids.cover())
	if not hit.is_empty():
		length = from.distance_to(hit["position"])
	for i in range(1, steps + 1):
		var at := from.lerp(to, float(i) / steps)
		if at.length() < terrain(at.normalized(), at.length()) + margin:
			return minf(length, from.distance_to(to) * float(i - 1) / steps)
	return length


# The distance from the centre, along a unit direction, to the deck's plane through a point.
func _along(up: Vector3, point: Vector3) -> float:
	var normal: Vector3 = _deck["up"]
	var lean := up.dot(normal)
	return point.dot(normal) / lean if absf(lean) > TINY else point.length()


# The ray is cast in the scene, where the shapes are, and what it meets is brought back.
# layers are those of what stops it: left out, whatever stops someone walking.
func ray(from: Vector3, to: Vector3, layers := 0) -> Dictionary:
	if not _planet.is_inside_tree() or from.is_equal_approx(to):
		return {}
	var query := PhysicsRayQueryParameters3D.create(
		_planet.to_global(from), _planet.to_global(to), layers if layers != 0 else Solids.walls()
	)
	var hit := _planet.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var turn := _planet.global_basis
		hit["position"] = _planet.to_local(hit["position"])
		hit["normal"] = turn.inverse() * hit["normal"] * turn.get_scale().x
	return hit
