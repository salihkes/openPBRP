# Whether the viewer, given in the planet's frame, stands under cover.
extends Node3D

const Frame := preload("res://src/planet/surface_frame.gd")
const INTERVAL := 0.25
const REACH := 60.0
const START_LIFT := 0.4
# How far the outer rays lean from straight up, as a tangent.
const LEAN := 0.35
const EASE_RATE := 3.5

# 0 under open sky to 1 fully under cover, smoothed.
var cover := 0.0
# The physics layers of what counts as cover.
var world_layers := 1

var _target := 0.0
var _since := INF


func update(delta: float, eye: Vector3) -> void:
	_since += delta
	if _since >= INTERVAL:
		_since = 0.0
		_target = _covered_share(eye)
	cover = lerpf(cover, _target, 1.0 - exp(-delta * EASE_RATE))


# The share of a few rays cast away from the planet's centre that strike something overhead.
func _covered_share(eye: Vector3) -> float:
	var up := eye.normalized()
	var east := Frame.east(up)
	var north := up.cross(east)
	var space := get_world_3d().direct_space_state
	var from := eye + up * START_LIFT
	var hits := 0
	var leans: Array[Vector3] = [Vector3.ZERO, east, -east, north, -north]
	for lean in leans:
		var toward := (up + lean * LEAN).normalized()
		# Physics works in the scene's space.
		var ray := PhysicsRayQueryParameters3D.create(
			to_global(from), to_global(from + toward * REACH), world_layers)
		hits += 0 if space.intersect_ray(ray).is_empty() else 1
	return float(hits) / leans.size()
