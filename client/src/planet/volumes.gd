# Rock with passages through it, in the planet's frame: its floors, its roofs and where it is.
extends Node3D

# Emitted once a volume just added can be stood on, and the tiles in its place may go.
signal opened(volume: Node3D)

# The physics layer of rock alone; buildings share the world's layer but not this one.
const LAYER := 1 << 19
const WORLD_LAYER := 1
# How many the ground shader has room for.
const MOST := 8
const META_ZONE := &"zone"
# A ray that starts on a surface can miss it, so rays start this far off.
const CONTACT := 0.02
# Physics answers for a new shape only after the step that follows its arrival.
const STEPS_TO_SETTLE := 2
# How many things of another scene a ray passes through on its way to the rock.
const MOST_STRANGERS := 8

# Of each open volume: the direction of its middle, and the cosine of its angular radius.
var zones := PackedVector4Array()

var _outermost := 0.0
var _arriving := 0
# The instance ids of the rock's own bodies. A scene that holds the planet may keep other things
# on the rock's physics layer, and a ray must not take them for rock.
var _bodies := {}


# Takes in a scene of rock that has just been placed; its shapes are made one a frame.
func add(volume: Node3D) -> void:
	if zones.size() + _arriving >= MOST:
		push_error("a map may have %d volumes at most" % MOST)
		return
	_arriving += 1
	var outermost := _outermost
	for rock: MeshInstance3D in volume.find_children("*", "MeshInstance3D", true, false):
		rock.create_trimesh_collision()
		var body := rock.get_child(-1) as StaticBody3D
		body.collision_layer = LAYER | WORLD_LAYER
		_bodies[body.get_instance_id()] = true
		outermost = maxf(outermost, _reach(rock.get_aabb()))
		await get_tree().process_frame
	for i in STEPS_TO_SETTLE:
		await get_tree().physics_frame
	_arriving -= 1
	_outermost = outermost
	zones.append(volume.get_meta(META_ZONE))
	opened.emit(volume)


# False while a volume that is here cannot yet be stood on.
func is_settled() -> bool:
	return _arriving == 0


func holds(direction: Vector3) -> bool:
	for zone in zones:
		if direction.dot(Vector3(zone.x, zone.y, zone.z)) >= zone.w:
			return true
	return false


# Distance from the centre to the rock underfoot at a height, or INF where there is none.
func floor_below(direction: Vector3, height: float) -> float:
	if not holds(direction):
		return INF
	var top := minf(height + CONTACT, _outermost)
	var found := _hit(direction, top, 0.0)
	return found if found < INF or top == _outermost else _hit(direction, _outermost, 0.0)


# Distance from the centre to the rock overhead, or INF under open sky.
func ceiling_above(direction: Vector3, height: float) -> float:
	if height >= _outermost or not holds(direction):
		return INF
	return _hit(direction, height - CONTACT, _outermost)


func _hit(direction: Vector3, from: float, to: float) -> float:
	# Physics works in the scene's space; the hit comes back to the planet's.
	var query := PhysicsRayQueryParameters3D.create(
		to_global(direction * from), to_global(direction * to), LAYER)
	query.hit_back_faces = false
	var space := get_world_3d().direct_space_state
	var strangers: Array[RID] = []
	for attempt in MOST_STRANGERS:
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return INF
		if _bodies.has(hit["collider_id"]):
			return to_local(hit["position"]).length()
		strangers.append(hit["rid"])
		query.exclude = strangers
	return INF


# A distance from the centre that is past every corner of a box.
static func _reach(box: AABB) -> float:
	return box.position.abs().max(box.end.abs()).length()
