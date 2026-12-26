# Walks a viewer toward and away from a made-up district and checks what is fetched and shown.
extends "res://tests/planet/planet_test.gd"

const Districts := preload("res://src/planet/districts.gd")
const SlowPacks := preload("res://tests/planet/slow_packs.gd")
const FOLDER := "user://districts_test"
const MAP := FOLDER + "/map"
const CENTRE := Vector3(0.0, 0.0, 1000.0)
const RADIUS := 10.0
const ROOM_RADIUS := 2.0
const REACH := {"outline": 600.0, "mid": 130.0, "solid": 70.0, "near": 42.0, "rooms": 14.0}
const SETTLE_FRAMES := 4000

var _planet: StillPlanet
var _packs: SlowPacks
var _districts: Districts


class StillPlanet:
	extends Node3D

	var eye := Vector3.ZERO
	var checks: Array[Callable] = []

	func viewer() -> Vector3:
		return eye

	func wait_for_solid(check: Callable) -> void:
		checks.append(check)


func run() -> void:
	at_least = 22
	_write_district()
	root.get_node("Packs").free()
	_packs = SlowPacks.new()
	_packs.name = "Packs"
	root.add_child(_packs)
	_planet = StillPlanet.new()
	root.add_child(_planet)
	_start()
	await _check_approach()
	await _check_retreat()
	check.ok(_packs.most_at_once <= Districts.IN_FLIGHT_LIMIT,
			"never more than %d fetches at once (saw %d)" % [Districts.IN_FLIGHT_LIMIT,
			_packs.most_at_once])
	await _check_refusal()
	await _check_footing()
	await _check_box()


func _check_approach() -> void:
	await _stand(1000.0)
	check.same(_districts.shown(), 0, "nothing is held beyond every reach")
	await _stand(300.0)
	check.ok(_is_shown("a_outline"), "the outline shows from far away")
	check.same(_packs.needed, [], "the outline needs no pack of its own")
	await _stand(100.0)
	check.ok(_is_shown("a_mid"), "the simplified outside shows from the middle distance")
	check.ok(not _is_shown("a_outline"), "which hides the outline")
	check.ok("town_surfaces" in _packs.needed and "town_base" in _packs.needed,
			"a piece asks for its pack and the packs it needs")
	check.ok(not _is_held("a_solid"), "solid shapes wait until the viewer is nearer")
	await _stand(50.0)
	check.ok(_is_held("a_solid"), "solid shapes arrive before the full outside does")
	await _stand(30.0)
	check.ok(_is_shown("a_near00") and _is_shown("a_near01"), "the full outside shows up close")
	check.ok(not _is_shown("a_mid"), "which hides the simplified one")
	check.ok(not _is_held("a_room00"), "a room waits until the viewer is at the door")
	await _stand(5.0)
	check.ok(_is_shown("a_room00"), "the room shows from the door")


func _check_retreat() -> void:
	await _stand(45.0)
	check.ok(_is_shown("a_near00"), "a piece is kept a little beyond where it was fetched")
	await _stand(60.0)
	check.ok(not _is_held("a_near00") and not _is_held("a_room00"),
			"the full outside and the room are dropped farther out")
	check.ok(_is_shown("a_mid"), "and the simplified outside shows again")
	await _stand(1000.0)
	check.same(_districts.shown(), 0, "everything is dropped beyond every reach")


func _check_refusal() -> void:
	_packs.refused = ["town_base"]
	_start()
	await _stand(5.0)
	check.ok(not _is_held("a_mid") and not _is_held("a_solid"),
			"pieces of a pack that cannot be had stay out")
	check.ok(_is_shown("a_near00"), "while the others still arrive")
	check.ok(_districts.is_solid_near(_planet.eye), "and the ground does not wait for them")
	_packs.refused = []


func _check_footing() -> void:
	_packs.wait_frames = Vector2i(400, 400)
	_start()
	_planet.eye = CENTRE + Vector3(0.0, 0.0, RADIUS + 1.0)
	await create_timer(Districts.REASSESS * 2.0).timeout
	check.ok(not _planet.checks.back().call(_planet.eye),
			"the ground is not ready while solid shapes underfoot are on their way")
	await _settle()
	check.ok(_planet.checks.back().call(_planet.eye), "and is ready once they are in place")


# The reach is measured from the district's box, not from a ball round it.
func _check_box() -> void:
	_packs.wait_frames = Vector2i(2, 8)
	_start()
	var corner := Vector3(RADIUS, 0.0, RADIUS)
	_planet.eye = CENTRE + corner + corner.normalized() * (REACH["near"] - 2.0)
	await create_timer(Districts.REASSESS * 2.0).timeout
	await _settle()
	check.ok(_is_shown("a_near00"), "a viewer off a corner of the box is as near as off a side")
	_planet.eye = CENTRE + corner + corner.normalized() * (REACH["near"] * Districts.KEEP + 2.0)
	await create_timer(Districts.REASSESS * 2.0).timeout
	await _settle()
	check.ok(not _is_held("a_near00"), "and as far")


# Replaces the streamer with a new one that has fetched nothing yet.
func _start() -> void:
	if _districts != null:
		_districts.free()
	_districts = Districts.new()
	_districts.index_folder = MAP
	_districts.content_folder = FOLDER
	_planet.add_child(_districts)


func _stand(distance: float) -> void:
	_planet.eye = CENTRE + Vector3(0.0, 0.0, RADIUS + distance)
	await create_timer(Districts.REASSESS * 2.0).timeout
	await _settle()


func _settle() -> void:
	for i in SETTLE_FRAMES:
		if _districts.is_settled():
			break
		await process_frame
	await process_frame


func _is_held(title: String) -> bool:
	return _piece(title) != null


func _is_shown(title: String) -> bool:
	var piece := _piece(title)
	return piece != null and piece.visible


func _piece(title: String) -> Node3D:
	for child in _districts.get_children(true):
		if child.name == title and not child.is_queued_for_deletion():
			return child
	return null


func _write_district() -> void:
	var upright := [1, 0, 0, 0, 1, 0, 0, 0, 1]
	var centre := [CENTRE.x, CENTRE.y, CENTRE.z]
	var base := {"pack": "town_base", "needs": ["town_surfaces"]}
	var near := {"pack": "town_near", "needs": []}
	var room := {"pack": "town_rooms", "needs": [], "centre": centre, "axes": upright}
	room["half"] = [ROOM_RADIUS, ROOM_RADIUS, ROOM_RADIUS]
	var district := {
		"id": "a", "centre": centre, "axes": upright, "half": [RADIUS, RADIUS, RADIUS],
		"outline": "districts/a_outline.scn",
		"mid": base.merged({"file": "a_mid.scn"}),
		"solid": {"pack": "town_base", "needs": [], "file": "a_solid.scn"},
		"near": [near.merged({"file": "a_near00.scn"}), near.merged({"file": "a_near01.scn"})],
		"rooms": [room.merged({"file": "a_room00.scn"})],
	}
	_write_piece(MAP + "/districts", "a_outline")
	var pieces: Array = [district["mid"], district["solid"]] + district["near"] + district["rooms"]
	for entry: Dictionary in pieces:
		_write_piece(FOLDER.path_join(entry["pack"]), entry["file"].get_basename())
	var index := {"version": 1, "reach": REACH, "districts": [district]}
	FileAccess.open(MAP + "/districts.json", FileAccess.WRITE).store_string(JSON.stringify(index))


func _write_piece(folder: String, title: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var piece := Node3D.new()
	piece.name = title
	var scene := PackedScene.new()
	scene.pack(piece)
	ResourceSaver.save(scene, folder.path_join(title + ".scn"))
	piece.free()
