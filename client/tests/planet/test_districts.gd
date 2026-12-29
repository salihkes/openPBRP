# Walks a viewer toward and away from a made-up district and checks what is fetched and shown.
extends "res://tests/planet/planet_test.gd"

const Districts := preload("res://src/planet/districts.gd")
const SlowPacks := preload("res://tests/planet/slow_packs.gd")
const FOLDER := "user://districts_test"
const MAP := FOLDER + "/map"
const CENTRE := Vector3(0.0, 0.0, 1000.0)
const RADIUS := 10.0
const ROOM_RADIUS := 2.0
const REACH := {
	"outline": 600.0, "ground": 200.0, "mid": 130.0, "solid": 70.0, "near": 42.0, "rooms": 14.0,
}
const SETTLE_FRAMES := 4000

var _planet: StillPlanet
var _packs: SlowPacks
var _districts: Districts


class StillPlanet:
	extends Node3D

	signal surface_ready

	var eye := Vector3.ZERO
	var checks: Array[Callable] = []
	var volumes := []

	func viewer() -> Vector3:
		return eye

	func wait_for_solid(check: Callable) -> void:
		checks.append(check)

	func add_volume(volume: Node3D) -> void:
		volumes.append(str(volume.name))


func run() -> void:
	at_least = 42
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
	await _check_draw_distance()
	await _check_room_reach()
	await _check_half()
	check.ok(_packs.most_at_once <= Districts.IN_FLIGHT_LIMIT,
			"never more than %d fetches at once (saw %d)" % [Districts.IN_FLIGHT_LIMIT,
			_packs.most_at_once])
	await _check_refusal()
	await _check_footing()
	await _check_box()
	await _check_ground_first()
	await _check_rock()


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
	check.ok(not _piece("a_room00").get_meta(&"weather", true), "and is marked as indoors")
	check.same(_districts.placed().size(), _districts.shown(), "every piece here is listed")


func _check_retreat() -> void:
	var held := _districts.shown()
	_packs.needed = []
	await _stand(1000.0)
	check.same(_districts.shown(), held, "nothing fetched is dropped, however far the viewer goes")
	check.ok(_is_shown("a_near00") and _is_shown("a_room00"), "and it all stays in sight")
	await _stand(5.0)
	check.same(_packs.needed, [], "and coming back fetches nothing again")


# Beyond the draw distance the simplified outside takes over, and nothing is fetched to return.
func _check_draw_distance() -> void:
	_districts.draw_distance = 20.0
	_packs.needed = []
	await _stand(25.0)
	check.ok(_is_held("a_near00") and not _is_shown("a_near00"), "details too far off are hidden")
	check.ok(not _is_shown("a_room00") and _is_shown("a_mid"), "the simplified outside shows")
	await _stand(15.0)
	check.ok(_is_shown("a_near00") and not _is_shown("a_mid"), "details show again closer in")
	check.same(_packs.needed, [], "without fetching anything")


# A room is fetched from as far as it is told to be, and at once on entering its building.
func _check_room_reach() -> void:
	_start()
	await _stand(30.0)
	check.ok(not _is_held("a_room00"), "a room waits beyond its reach")
	_districts.set_reach("rooms", 60.0)
	await _stand(30.0)
	check.ok(_is_held("a_room00"), "and arrives once its reach is longer")
	_start()
	_districts.set_reach("rooms", 1.0)
	await _stand(-1.0)
	check.ok(_is_held("a_room00"), "entering a building fetches rooms still out of reach")


# One full piece of two is here: it shows, with the simplified outside standing in for the other.
func _check_half() -> void:
	_packs.refused = ["town_near_b"]
	_start()
	await _stand(5.0)
	check.ok(_is_shown("a_near00") and not _is_held("a_near01"), "a full piece shows on arrival")
	check.ok(_is_shown("a_mid"), "and the simplified outside stays until the rest is here")
	_packs.refused = []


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
	_packs.needed = []
	_start()
	_planet.eye = CENTRE + Vector3(0.0, 0.0, RADIUS + 1.0)
	await create_timer(Districts.REASSESS * 2.0).timeout
	check.ok(not _planet.checks.back().call(_planet.eye),
			"the ground is not ready while solid shapes underfoot are on their way")
	await _settle()
	check.ok(_planet.checks.back().call(_planet.eye), "and is ready once they are in place")
	check.same(_packs.needed[0], "town_base", "solid shapes underfoot are fetched first")


# The reach is measured from the district's box, not from a ball round it.
func _check_box() -> void:
	_packs.wait_frames = Vector2i(2, 8)
	_start()
	var corner := Vector3(RADIUS, 0.0, RADIUS)
	_planet.eye = CENTRE + corner + corner.normalized() * (REACH["near"] + 2.0)
	await create_timer(Districts.REASSESS * 2.0).timeout
	await _settle()
	check.ok(not _is_held("a_near00"), "a viewer off a corner of the box is as far as off a side")
	_planet.eye = CENTRE + corner + corner.normalized() * (REACH["near"] - 2.0)
	await create_timer(Districts.REASSESS * 2.0).timeout
	await _settle()
	check.ok(_is_shown("a_near00"), "and as near")


# On arrival nothing but what stands underfoot competes with the ground.
func _check_ground_first() -> void:
	_packs.needed = []
	_start(false)
	await _stand(5.0)
	check.ok(_is_held("a_solid"), "solid shapes underfoot arrive before the ground is ready")
	check.same(_packs.needed, ["town_base"], "and nothing else is fetched until then")
	check.ok(not _is_held("a_outline"), "nor is anything else loaded")
	_planet.surface_ready.emit()
	await _stand(5.0)
	check.ok(_is_shown("a_near00") and _is_shown("a_room00"), "the rest follows the ground")


# Rock with a passage comes like a building's solid shape, but from farther off.
func _check_rock() -> void:
	_write_index([_rock()])
	_start()
	await _stand(REACH["ground"] + 20.0)
	check.ok(not _is_held("a_rock"), "rock waits beyond its reach")
	await _stand(REACH["ground"] - 20.0)
	check.ok(_is_shown("a_rock"), "and shows from within it")
	check.same(_planet.volumes, ["a_rock"], "the planet is given the rock to stand on")
	_start(false)
	await _stand(1.0)
	check.ok(_is_held("a_rock"), "rock underfoot arrives before the ground is ready")


# Replaces the streamer with a new one that has fetched nothing yet.
func _start(has_ground := true) -> void:
	if _districts != null:
		_districts.free()
	_districts = Districts.new()
	_districts.index_folder = MAP
	_districts.content_folder = FOLDER
	_planet.add_child(_districts)
	if has_ground:
		_planet.surface_ready.emit()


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
	var base := {"pack": "town_base", "needs": ["town_surfaces"]}
	var near := {"pack": "town_near", "needs": []}
	var near_b := {"pack": "town_near_b", "needs": []}
	var room := {"pack": "town_rooms", "needs": []}.merged(_box("room"))
	room["half"] = [ROOM_RADIUS, ROOM_RADIUS, ROOM_RADIUS]
	var district := {
		"outline": "districts/a_outline.scn",
		"mid": base.merged({"file": "a_mid.scn"}),
		"solid": {"pack": "town_base", "needs": [], "file": "a_solid.scn"},
		"near": [near.merged({"file": "a_near00.scn"}), near_b.merged({"file": "a_near01.scn"})],
		"rooms": [room.merged({"file": "a_room00.scn"})],
	}.merged(_box("a"))
	_write_piece(MAP + "/districts", "a_outline")
	var pieces: Array = [district["mid"], district["solid"]] + district["near"] + district["rooms"]
	for entry: Dictionary in pieces:
		_write_piece(FOLDER.path_join(entry["pack"]), entry["file"].get_basename())
	_write_index([district])


func _rock() -> Dictionary:
	_write_piece(FOLDER.path_join("town_rock"), "a_rock")
	var rock := {"pack": "town_rock", "needs": [], "file": "a_rock.scn"}
	return {"near": [], "rooms": [], "ground": rock}.merged(_box("rock"))


func _box(id: String) -> Dictionary:
	return {
		"id": id, "centre": [CENTRE.x, CENTRE.y, CENTRE.z], "axes": [1, 0, 0, 0, 1, 0, 0, 0, 1],
		"half": [RADIUS, RADIUS, RADIUS],
	}


func _write_index(districts: Array) -> void:
	var index := {"version": 1, "reach": REACH, "districts": districts}
	FileAccess.open(MAP + "/districts.json", FileAccess.WRITE).store_string(JSON.stringify(index))


func _write_piece(folder: String, title: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var piece := Node3D.new()
	piece.name = title
	var scene := PackedScene.new()
	scene.pack(piece)
	ResourceSaver.save(scene, folder.path_join(title + ".scn"))
	piece.free()
