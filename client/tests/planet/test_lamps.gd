# Takes lamps into the lamps' texture and looks each up as lamps.gdshaderinc does.
extends "res://tests/planet/planet_test.gd"

const Lamps := preload("res://src/planet/lamps.gd")
const Districts := preload("res://src/planet/districts.gd")
const WebSurface := preload("res://src/sky/web_surface.gd")
const FOLDER := "user://lamps_test"
const FAR := Vector3(0.0, 5000.0, 0.0)
const LAMPS := 300
const SPREAD := 120.0
const POINTS := 400
const SEED := 20270102


class StillPlanet:
	extends Node3D

	func viewer() -> Vector3:
		return FAR


func run() -> void:
	at_least = 21
	Lamps.forced = Lamps.EVERY
	Lamps.clear()
	var home := Node3D.new()
	root.add_child(home)
	var pieces := _pieces(home)
	for piece in pieces:
		await Lamps.take(piece, home)
	check.ok(Lamps.count() == LAMPS, "every plain lamp is taken: %d" % Lamps.count())
	check.ok(_engine_lamps(home) == 1, "a taken lamp leaves the engine's lights; one that "
		+ "casts shadows stays")
	var rows := _rows(home)
	_check_lookup(rows)
	var order := _data_of(rows)
	# The same lamps arriving in another order give the same lists.
	Lamps.clear()
	var again := _pieces(home)
	again.reverse()
	for piece in again:
		await Lamps.take(piece, home)
	check.ok(_data_of(_rows(home)) == order, "the lamps of a point come in one order whatever "
		+ "order their pieces arrived in")
	Lamps.show(again[0], false)
	var hidden := Lamps.near(Vector3.ZERO, SPREAD * 2.0).size()
	check.ok(hidden < LAMPS and hidden > 0, "a hidden piece's lamps are put out: %d lit" % hidden)
	Lamps.show(again[0], true)
	check.ok(Lamps.near(Vector3.ZERO, SPREAD * 2.0).size() == LAMPS, "and lit again when shown")
	_check_pool(home)
	await _check_warm_up(home)
	Lamps.clear()
	check.ok(Lamps.count() == 0, "another world starts with no lamp")
	Lamps.forced = 0
	check.ok(not Lamps.is_on(), "a server that says nothing leaves its lamps to the engine")
	_check_players_choice()
	home.queue_free()


# Where the server asks for every lamp, the player may have them lit only near themselves.
func _check_players_choice() -> void:
	var packs := root.get_node_or_null("Packs")
	var settings := root.get_node_or_null("Settings")
	if packs == null or settings == null:
		check.ok(false, "the game's Packs and Settings are there to ask")
		return
	var kept: Variant = packs.get("_manifest")
	packs.set("_manifest", {"packs": {}, "catalog": {"lighting": {"lamps": "every"}}})
	check.ok(Lamps.mode() == Lamps.EVERY and Lamps.asks_every(), "a server's own word lights "
		+ "every lamp")
	settings.override("lamps_near", true)
	check.ok(Lamps.mode() == Lamps.NEAR and Lamps.asks_every(), "the player's choice lights "
		+ "them only near")
	settings.clear_override("lamps_near")
	packs.set("_manifest", {"packs": {}, "catalog": {}})
	settings.override("lamps_near", true)
	check.ok(Lamps.mode() == Lamps.OFF and not Lamps.asks_every(), "and is nothing where the "
		+ "server does not ask")
	settings.clear_override("lamps_near")
	packs.set("_manifest", kept)


# Behind the loading screen the shaders of a region's materials are noted from the materials'
# own files, before any of their pictures is here, and each is drawn once.
func _check_warm_up(home: Node3D) -> void:
	var shown := _write_materials()
	var planet := StillPlanet.new()
	home.add_child(planet)
	var districts := Districts.new()
	districts.index_folder = FOLDER.path_join("map")
	districts.content_folder = FOLDER
	planet.add_child(districts)
	await districts.note_shaders_near(FAR)
	var noted := WebSurface.noted()
	check.ok(noted.size() == shown.size(), "a shader is noted for each kind of material in the "
		+ "nearest piece's pack: %d" % noted.size())
	check.ok(shown.all(func(code: String) -> bool: return noted.has(code)), "and it is the "
		+ "shader the material is shown with once its pictures are here")
	var camera := Camera3D.new()
	home.add_child(camera)
	camera.make_current()
	check.ok(await WebSurface.warmed(home) == shown.size(), "each is drawn once before the camera")
	await process_frame
	check.ok(camera.get_child_count() == 0, "and nothing of it stays in the scene")
	check.ok(await WebSurface.warmed(home) == 0, "a shader drawn once is not drawn for it again")
	planet.queue_free()
	camera.queue_free()


# Two kinds of standard material in a pack of materials, one with a picture kept in a pack that
# is not here, and a map whose one piece needs them; returns the shaders they are shown with.
func _write_materials() -> Array:
	var folder := FOLDER.path_join("town_materials")
	DirAccess.make_dir_recursive_absolute(folder)
	DirAccess.make_dir_recursive_absolute(FOLDER.path_join("map"))
	var picture := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	ResourceSaver.save(picture, FOLDER.path_join("picture.res"))
	picture.take_over_path(FOLDER.path_join("picture.res"))
	var plain := StandardMaterial3D.new()
	var cut := StandardMaterial3D.new()
	cut.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	cut.albedo_texture = picture
	ResourceSaver.save(plain, folder.path_join("plain.res"))
	ResourceSaver.save(cut, folder.path_join("cut.res"))
	ResourceSaver.save(Gradient.new(), folder.path_join("other.res"))
	var shown := [WebSurface.shader_of(plain).code, WebSurface.shader_of(cut).code]
	picture.resource_path = ""
	DirAccess.remove_absolute(FOLDER.path_join("picture.res"))
	var box := {"centre": [0, 0, 0], "axes": [1, 0, 0, 0, 1, 0, 0, 0, 1], "half": [5, 5, 5]}
	var near := {"pack": "town_near", "needs": ["town_materials"], "file": "a_near.scn"}
	var district := {"id": "a", "near": [near], "rooms": []}.merged(box)
	var index := {"version": 1, "reach": {"near": 40.0, "rooms": 12.0}, "districts": [district]}
	var file := FileAccess.open(FOLDER.path_join("map/districts.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(index))
	return shown


# Three pieces of lamps at fixed places, and one lamp that casts shadows, which the engine keeps.
func _pieces(home: Node3D) -> Array[Node3D]:
	var random := RandomNumberGenerator.new()
	random.seed = SEED
	var pieces: Array[Node3D] = []
	for i in 3:
		var piece := Node3D.new()
		piece.position = Vector3(i * 7.0, 0.0, 3.0)
		home.add_child(piece)
		pieces.append(piece)
	for i in LAMPS:
		var lamp := OmniLight3D.new()
		lamp.omni_range = random.randf_range(2.2, 15.0)
		lamp.light_energy = random.randf_range(0.2, 1.5)
		pieces[i % 3].add_child(lamp)
		lamp.position = Vector3(random.randf_range(-SPREAD, SPREAD),
			random.randf_range(-8.0, 8.0), random.randf_range(-SPREAD, SPREAD))
	var shadowed := OmniLight3D.new()
	shadowed.shadow_enabled = true
	pieces[0].add_child(shadowed)
	return pieces


func _engine_lamps(home: Node3D) -> int:
	var lit := 0
	for lamp: OmniLight3D in home.find_children("*", "OmniLight3D", true, false):
		lit += 1 if lamp.visible and not lamp.is_queued_for_deletion() else 0
	return lit


# For points of the planet's frame: the lamps the shader's own walk of the texture finds
# within reach, as [place, reach] in the order it meets them, and those truly within reach.
func _rows(home: Node3D) -> Array:
	Lamps.place(home.global_transform.affine_inverse())
	var data := Lamps.data()
	var random := RandomNumberGenerator.new()
	random.seed = SEED + 1
	var rows := []
	for i in POINTS:
		var at := Vector3(random.randf_range(-SPREAD, SPREAD), random.randf_range(-9.0, 9.0),
			random.randf_range(-SPREAD, SPREAD))
		rows.append([at, _walk(data, at)])
	return rows


# lamps_light() of lamps.gdshaderinc, in this language: the cell's slot, its list, each lamp.
func _walk(data: PackedFloat32Array, at: Vector3) -> Array:
	var cell := Vector3i((at / Lamps.CELL).floor()) + Vector3i.ONE * Lamps.BIAS
	var slot := (cell.x * 73856093 ^ cell.y * 19349663 ^ cell.z * 83492791) & (Lamps.SLOTS - 1)
	var found := -1
	for probe in Lamps.MOST_PROBES:
		var start := (Lamps.LAMP_ROWS * Lamps.WIDTH + slot) * 4
		if data[start + 3] < 0.5:
			break
		if data[start] == cell.x + cell.y * 1024 and data[start + 1] == cell.z:
			found = start
			break
		slot = (slot + 1) & (Lamps.SLOTS - 1)
	var lamps := []
	for i in int(data[found + 3]) if found >= 0 else 0:
		var lists := (Lamps.LAMP_ROWS + Lamps.CELL_ROWS) * Lamps.WIDTH * 4
		var entry := lists + int(data[found + 2]) + i
		var lamp := (Lamps.FIRST_LAMP + int(data[entry]) * Lamps.LAMP_TEXELS) * 4
		var place := Vector3(data[lamp], data[lamp + 1], data[lamp + 2])
		if at.distance_to(place) < data[lamp + 3]:
			lamps.append([place, data[lamp + 3]])
	return lamps


func _check_lookup(rows: Array) -> void:
	var missed := 0
	var most := 0
	var lit := 0
	for row: Array in rows:
		var true_count := Lamps.near(row[0], 0.0).size()
		missed += absi(true_count - row[1].size())
		most = maxi(most, row[1].size())
		lit += 1 if not row[1].is_empty() else 0
	check.ok(missed == 0, "the texture gives each point every lamp that reaches it, and no other")
	check.ok(lit > POINTS / 4 and most > 3, "the points are among lamps: %d lit, up to %d lamps"
		% [lit, most])


func _data_of(rows: Array) -> Array:
	return rows.map(func(row: Array) -> Array: return row[1])


# A thing another game draws is lit by engine lights at the lamps nearest it.
func _check_pool(home: Node3D) -> void:
	var body := MeshInstance3D.new()
	body.mesh = SphereMesh.new()
	home.add_child(body)
	body.position = Lamps.made(0)[0] + Vector3(0.5, 0.0, 0.0)
	Lamps.follow(body, 1.0)
	Lamps.place(home.global_transform.affine_inverse())
	var reach := Lamps.near(body.position, 1.0)
	var lights := []
	for lamp: OmniLight3D in home.find_children("*", "OmniLight3D", true, false):
		if lamp.visible and lamp.light_cull_mask == Lamps.Pool.LAYER:
			lights.append(lamp)
	check.ok(not reach.is_empty() and lights.size() == mini(reach.size(), Lamps.Pool.MOST_EACH),
		"a visitor has a light at each lamp that reaches it: %d of %d"
		% [lights.size(), reach.size()])
	check.ok(body.layers & Lamps.Pool.LAYER != 0, "and is on the layer those lights shine on")
	var nearest: Array = Lamps.made(reach[0][2])
	var matched := 0
	for light: OmniLight3D in lights:
		var is_there := light.position.is_equal_approx(nearest[0])
		matched += 1 if is_there and is_equal_approx(light.omni_range, nearest[1]) else 0
	check.ok(matched == 1, "the nearest lamp among them, with its own reach")
	Lamps.forget(body)
	Lamps.place(home.global_transform.affine_inverse())
	var left := lights.filter(func(light: OmniLight3D) -> bool: return light.visible)
	check.ok(left.is_empty(), "the lights go out when the visitor leaves")
	body.queue_free()
