# Inside the real editor (--editor): places a scene, drives the dock, saves; the file is flat.
extends "res://tests/planet/planet_test.gd"

const Frame := preload("res://src/planet/surface_frame.gd")
const Dock := preload("res://addons/planet_designer/dock.gd")
const HouseScene := preload("res://tests/planet/house_scene.gd")
const EARTH := "res://content/earth/earth.tscn"
const SCRATCH := "res://tests/planet/scratch"
const EARTH_COPY := SCRATCH + "/earth_edit.tscn"
const HOUSE := SCRATCH + "/house.tscn"
const PATIENCE := 600
const SEAT_SLACK := 0.004
const PLACE_SLACK := 0.001
const FAR_ABOVE := 900.0

var _planet: Node3D
var _house: Node3D
var _floor: MeshInstance3D
var _flat: Mesh
var _dock: Dock


func run() -> void:
	if not Engine.is_editor_hint():
		print("SKIPPED: run this test with --editor")
		at_least = 0
		return
	at_least = 20
	_write_scratch()
	EditorInterface.get_resource_filesystem().scan()
	await _frames(30)
	EditorInterface.open_scene_from_path(EARTH_COPY)
	await _frames(30)
	_planet = EditorInterface.get_edited_scene_root() as Node3D
	check.ok(_planet != null and _planet.has_method("spawn_transform"),
			"the Earth scene opens in the editor")
	if _planet != null:
		await _place_house(Frame.direction(39.5, 36.0))
		await _move_with_the_dock()
		await _toggle_the_preview()
		await _seat_with_the_dock()
		await _save_with_the_editor()
		_dock.queue_free()
	_remove_scratch()


func _place_house(site: Vector3) -> void:
	_house = load(HOUSE).instantiate()
	_house.position = site * FAR_ABOVE
	_house.set_meta("curve", true)
	_planet.get_node("Placements").add_child(_house)
	_house.owner = _planet
	_floor = _house.get_node(HouseScene.FLOOR)
	_flat = _floor.mesh
	await _until(func() -> bool: return _floor.mesh is ArrayMesh)
	check.near(_house.position.length(), _planet.base_surface_radius(site),
			"the editor seats a dropped scene", SEAT_SLACK)
	check.ok(_floor.mesh is ArrayMesh, "the editor shows a curved scene bent")
	check.ok(_planet.get_node("Terrain").patch_count() > 0, "the editor shows the Earth preview")
	_dock = Dock.new()
	_dock.undo_redo = EditorInterface.get_editor_undo_redo()
	root.add_child(_dock)


func _move_with_the_dock() -> void:
	_select_house()
	await _frames(3)
	check.ok(_dock.selected() == [_house] and _dock.planet_of(_house) == _planet,
			"the dock sees the selection and its planet")
	_dock.move_selection_to(48.86, 2.35)
	await _frames(5)
	var place := Frame.coordinates(_house.position.normalized())
	check.near(place.x, 48.86, "the dock moves the selection to a latitude", PLACE_SLACK)
	check.near(place.y, 2.35, "the dock moves the selection to a longitude", PLACE_SLACK)
	check.near(_house.position.length(), _ground_under_house(), "the moved scene is seated",
			SEAT_SLACK)
	check.ok(_dock.readout().contains("Latitude 48.86"),
			"the dock reads out latitude and longitude: %s" % _dock.readout())


func _toggle_the_preview() -> void:
	_dock.set_preview(false)
	await _until(func() -> bool: return _floor.mesh == _flat)
	check.ok(_floor.mesh == _flat, "the dock switches the curvature preview off")
	_dock.set_preview(true)
	await _until(func() -> bool: return _floor.mesh is ArrayMesh)
	check.ok(_floor.mesh is ArrayMesh, "the dock switches the curvature preview back on")


func _seat_with_the_dock() -> void:
	_house.position += _house.basis.y * 25.0
	_select_house()
	_dock.seat_selection()
	await _frames(3)
	check.near(_house.position.length(), _ground_under_house(),
			"seat selection puts it back on the ground", SEAT_SLACK)


func _save_with_the_editor() -> void:
	check.same(EditorInterface.save_scene(), OK, "the editor saves the scene")
	await _frames(3)
	check.ok(_floor.mesh is ArrayMesh, "the bent preview is back after the save")
	var text := FileAccess.get_file_as_string(EARTH_COPY)
	for word: String in HouseScene.GENERATED:
		check.ok(not text.contains(word), "the file the editor wrote holds no '%s'" % word)
	check.ok(text.contains("house.tscn") and text.contains("metadata/curve = true"),
			"the file holds the instance and its setting")
	print("editor round trip: saved %d characters:\n%s" % [text.length(), text])


func _select_house() -> void:
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(_house)


func _ground_under_house() -> float:
	return _planet.base_surface_radius(_house.position.normalized())


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _until(is_done: Callable) -> void:
	for i in PATIENCE:
		if is_done.call():
			return
		await process_frame


# A copy of the Earth scene to edit and save, pointed at the real Earth's data, and a house.
func _write_scratch() -> void:
	DirAccess.make_dir_recursive_absolute(SCRATCH)
	var earth := FileAccess.get_file_as_string(EARTH)
	earth = earth.replace('script = ExtResource("1")\n',
			'script = ExtResource("1")\ndata_folder = "res://content/earth"\n')
	FileAccess.open(EARTH_COPY, FileAccess.WRITE).store_string(earth)
	HouseScene.write(HOUSE)


func _remove_scratch() -> void:
	for file in DirAccess.get_files_at(SCRATCH):
		DirAccess.remove_absolute(SCRATCH.path_join(file))
	DirAccess.remove_absolute(SCRATCH)
