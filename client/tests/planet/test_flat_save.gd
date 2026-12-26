# Saves the Earth scene as the editor does while a placed scene is shown bent: the file is flat.
extends "res://tests/planet/planet_test.gd"

const Frame := preload("res://src/planet/surface_frame.gd")
const HouseScene := preload("res://tests/planet/house_scene.gd")
const EARTH := "res://content/earth/earth.tscn"
const FOLDER := "user://planet_tests"
const HOUSE := FOLDER + "/house.tscn"
const SAVED := FOLDER + "/earth_saved.tscn"
const AUTHORED_NODES := ["Earth", "Placements", "House", "Floor", "Wall", "Spawn"]
const SEAT_SLACK := 0.004
const FAR_ABOVE := 900.0

var _planet: Node3D
var _placements: Node3D
var _house: Node3D
var _floor: MeshInstance3D
var _flat: Mesh


func run() -> void:
	at_least = 20
	DirAccess.make_dir_recursive_absolute(FOLDER)
	HouseScene.write(HOUSE)
	var house_hash := FileAccess.get_sha256(HOUSE)
	var earth_hash := FileAccess.get_sha256(EARTH)
	await _place_house(Frame.direction(39.5, 36.0))
	await _drag_house()
	_save_as_the_editor_does()
	_check_saved_file()
	check.same(FileAccess.get_sha256(HOUSE), house_hash, "the placed scene's own file is untouched")
	check.same(FileAccess.get_sha256(EARTH), earth_hash, "the Earth scene on disk is untouched")


# Drops a curved scene far above the ground while editing: it is seated and shown bent.
func _place_house(site: Vector3) -> void:
	_planet = load(EARTH).instantiate()
	_placements = _planet.get_node("Placements")
	_placements.is_editing = true
	root.add_child(_planet)
	_house = load(HOUSE).instantiate()
	_house.position = site * FAR_ABOVE
	_house.set_meta("curve", true)
	_floor = _house.get_node(HouseScene.FLOOR)
	_flat = _floor.mesh
	check.ok(_flat is PlaneMesh, "the placed scene was authored with a flat plane")
	_placements.add_child(_house)
	_house.owner = _planet
	await _settle()
	check.near(_house.position.length(), _planet.base_surface_radius(site),
			"while editing, a dropped scene is seated by itself", SEAT_SLACK)
	check.ok(_house.basis.y.is_equal_approx(site), "while editing, a dropped scene stands upright")
	check.ok(_floor.mesh is ArrayMesh, "while editing, a curved scene is shown bent")


func _drag_house() -> void:
	var shown := _floor.mesh
	var site := _house.position.normalized()
	var moved := Frame.walk(site, Frame.east(site), 40.0, _planet.radius)
	_house.position = moved * FAR_ABOVE
	await process_frame
	await process_frame
	check.near(_house.position.length(), _planet.base_surface_radius(moved),
			"a dragged scene is seated again within a frame", SEAT_SLACK)
	check.ok(_floor.mesh == shown, "dragging at the same height does not bend again")


func _save_as_the_editor_does() -> void:
	var shown := _floor.mesh
	_planet.propagate_notification(Node.NOTIFICATION_EDITOR_PRE_SAVE)
	check.ok(_floor.mesh == _flat, "the flat mesh is back for the moment of saving")
	var packed := PackedScene.new()
	check.ok(packed.pack(_planet) == OK and ResourceSaver.save(packed, SAVED) == OK,
			"the scene saves")
	_planet.propagate_notification(Node.NOTIFICATION_EDITOR_POST_SAVE)
	check.ok(_floor.mesh == shown, "the bent preview returns after saving")


func _check_saved_file() -> void:
	var text := FileAccess.get_file_as_string(SAVED)
	for word: String in HouseScene.GENERATED:
		check.ok(not text.contains(word), "the saved scene holds no '%s'" % word)
	check.ok(text.contains("house.tscn"), "the saved scene refers to the placed scene by path")
	var reloaded: Node3D = load(SAVED).instantiate()
	check.same(_node_names(reloaded), AUTHORED_NODES, "only authored nodes were saved")
	var saved_floor: MeshInstance3D = reloaded.get_node("Placements/House/Floor")
	check.ok(saved_floor.mesh is PlaneMesh, "the saved floor is the flat plane")
	check.ok(saved_floor.mesh.get_faces() == _flat.get_faces(),
			"the saved floor's triangles are the flat ones")
	check.same(reloaded.get_node("Placements/House").get_meta("curve"), true,
			"the curve setting is saved")
	reloaded.free()
	print("flat save: %d characters saved, no generated node or bent mesh" % text.length())


func _settle() -> void:
	for i in 4:
		await process_frame
	while not _placements.is_settled():
		await process_frame
	for i in 30:
		await process_frame


func _node_names(node: Node) -> Array:
	var names := [String(node.name)]
	for child in node.get_children():
		names.append_array(_node_names(child))
	return names
