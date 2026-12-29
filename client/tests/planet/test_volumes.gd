# Stands on, in and beside a made-up tunnel, before and after its rock takes the ground's place.
extends "res://tests/planet/planet_test.gd"

const Volumes := preload("res://src/planet/volumes.gd")
const UP := Vector3.UP
const FLOOR := 100.0
const ROOF := 106.0
const TOP := 110.0
const HALF_WIDTH := 5.0
const ZONE_ANGLE := 0.02
const SLACK := 0.01

var _volumes: Volumes


func run() -> void:
	at_least = 15
	_volumes = Volumes.new()
	root.add_child(_volumes)
	var volume := _tunnel()
	root.add_child(volume)
	check.ok(not _volumes.holds(UP), "there is no zone before a volume is added")
	check.same(_volumes.floor_below(UP, INF), INF, "nor a floor")
	check.same(_volumes.ceiling_above(UP, FLOOR), INF, "nor a roof")
	_volumes.add(volume)
	check.ok(not _volumes.is_settled(), "a volume that has just come cannot be stood on yet")
	check.ok(not _volumes.holds(UP), "so the ground's tiles stay for now")
	await _volumes.opened
	check.ok(_volumes.is_settled(), "then it can")
	check.ok(_volumes.holds(UP), "and takes the place of the tiles")
	check.ok(not _volumes.holds(Vector3.RIGHT), "but only within its zone")
	_check_heights()


func _check_heights() -> void:
	check.near(_volumes.floor_below(UP, INF), TOP, "from the sky the ground is the top", SLACK)
	check.near(_volumes.floor_below(UP, TOP), TOP, "someone on top stands on top", SLACK)
	check.near(_volumes.floor_below(UP, FLOOR), FLOOR, "someone inside stands inside", SLACK)
	check.near(_volumes.floor_below(UP, FLOOR + 3.0), FLOOR, "even in the middle of a jump", SLACK)
	check.near(_volumes.floor_below(UP, FLOOR - 3.0), TOP, "below it all, the top counts", SLACK)
	check.near(_volumes.ceiling_above(UP, FLOOR), ROOF, "the roof is over those inside", SLACK)
	check.same(_volumes.ceiling_above(UP, TOP), INF, "and the open sky over those on top")


# Three level sheets: the passage's floor, facing up, its roof, facing down, and the top.
func _tunnel() -> Node3D:
	var volume := Node3D.new()
	volume.set_meta(Volumes.META_ZONE, Vector4(UP.x, UP.y, UP.z, cos(ZONE_ANGLE)))
	for height: float in [FLOOR, ROOF, TOP]:
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * HALF_WIDTH * 2.0
		plane.center_offset = Vector3(0.0, height, 0.0)
		plane.flip_faces = height == ROOF
		var rock := MeshInstance3D.new()
		rock.mesh = plane
		volume.add_child(rock)
	return volume
