# Fitting worn items to other body shapes: the mapping, rigid seating, sharing and refitting.
extends "res://tests/character/harness.gd"

const BALL := "res://content/countryball/body.res"
const EYES := "res://content/countryball/eyes.res"
const HAT := "res://content/gentleman/hat.tscn"
const SCARF_MESH := "res://content/neckwear/scarf_body.res"
const FEZ := "res://content/hats/fez.tscn"
const FOUR := ["fez", "scarf", "glasses", "medals"]
const HULL := "Body/InkOutline"
const RIDE_SAMPLES := 24
const RIDE_PAUSE := 0.1

var _fitting: Script
var _shapes: Script
var _catalog: Script
var _ball: Mesh


func needs() -> Array:
	return [HAT, SCARF_MESH, FEZ]


func run() -> void:
	at_least = 64
	_fitting = part("fitting")
	_shapes = part("shapes")
	_catalog = part("catalog")
	_ball = load(BALL)
	_carries_the_skin_onto_each_shape()
	_keeps_offsets_from_the_skin()
	_follows_the_eyes()
	_finds_rigid_fits()
	_never_shears()
	await _leaves_the_ball_alone()
	await _seats_rigid_items()
	await _wraps_and_shares()
	await _previews_outfits()
	await _shares_ink()
	await _refits()
	await _wraps_eyewear_round_the_sides()
	await _rides_the_tesseract()
	await _keeps_slots()
	await _pins_over_outerwear()
	await _fits_new_items_from_data_alone()


func _cage(shape: String) -> Dictionary:
	return _fitting.cage(_ball, shape, _catalog.shape(shape))


func _solid_shapes() -> Array:
	return _catalog.shapes().keys().filter(func(id): return not id in ["auto", "ball"])


func _points(mesh: Mesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _carries_the_skin_onto_each_shape() -> void:
	var skin := _points(_ball)
	for shape: String in _solid_shapes():
		var against := _cage(shape)
		var worst := 0.0
		for i in range(0, skin.size(), 7):
			var target: Vector3 = _shapes.on_body(skin[i], against["measures"])
			worst = maxf(worst, _fitting.carried(skin[i], against).distance_to(target))
		check.ok(worst < 0.002, "%s: the ball's skin lands on the shape's: %.5f" % [shape, worst])
	var cube: Mesh = _shapes.body(_ball, "cube", _catalog.shape("cube"))
	var apart: float = _fitting.carried(skin[100], _cage("cube")).distance_to(_points(cube)[100])
	check.ok(apart < 0.002, "and that is where the reshaped body itself is: %.5f" % apart)


func _keeps_offsets_from_the_skin() -> void:
	var probe: TriangleMesh = _ball.generate_triangle_mesh()
	for shape: String in _solid_shapes():
		var against := _cage(shape)
		var worst := 0.0
		for i in 40:
			var turn := Vector2(i * 1.7, i * 0.9)
			var along := Vector3(sin(turn.x) * cos(turn.y), sin(turn.y), cos(turn.x) * cos(turn.y))
			var skin: Vector3 = probe.intersect_ray(along * 10.0, -along)["position"]
			var point := skin + along * (0.05 + 0.03 * i)
			var moved: Vector3 = _fitting.carried(point, against)
			var onto: Vector3 = _shapes.on_body(point, against["measures"])
			worst = maxf(worst, ((moved - onto) - (point - skin)).length())
		check.ok(worst < 0.002, "%s: a point keeps its offset from the skin: %.5f" % [shape, worst])


func _follows_the_eyes() -> void:
	for shape: String in ["triangle", "rectangle_vertical", "tesseract"]:
		var off := _eye_drift(shape)
		check.ok(off.x < 0.001, "%s: what is before the eyes moves and shrinks with them" % shape)
		check.ok(off.y < 0.3, "%s: and stays just proud of the new face: %.3f" % [shape, off.y])


# How far points of the eyes land from the reshaped eyes: Vector2(across the face, in depth).
func _eye_drift(shape: String) -> Vector2:
	var eyes: Mesh = load(EYES)
	var drawn := _points(eyes)
	var moved := _points(_shapes.eyes(eyes, _ball.get_aabb(), shape, _catalog.shape(shape)))
	var worst := Vector2.ZERO
	for i in range(0, drawn.size(), 5):
		if drawn[i].z > -1.0 or absf(drawn[i].x) > 1.5 or absf(drawn[i].y + 0.18) > 0.7:
			continue
		var carried: Vector3 = _fitting.carried_by_eyes(drawn[i], _cage(shape))
		var across := Vector2(carried.x - moved[i].x, carried.y - moved[i].y).length()
		worst = Vector2(maxf(worst.x, across), maxf(worst.y, absf(carried.z - moved[i].z)))
	return worst


func _scattered(flat: bool) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in 30:
		var height := 0.0 if flat else cos(i * 1.3) * 0.7
		points.append(Vector3(sin(i * 2.1), height, sin(i * 0.7 + 1.0)))
	return points


func _weights() -> PackedFloat32Array:
	var weights := PackedFloat32Array()
	for i in 30:
		weights.append(0.2 + 0.1 * (i % 5))
	return weights


func _finds_rigid_fits() -> void:
	var turn := Basis(Vector3(0.3, 1.0, -0.2).normalized(), 0.7) * 1.4
	var known := Transform3D(turn, Vector3(0.5, -2.0, 3.0))
	var from := _scattered(false)
	var found: Transform3D = _fitting.similarity(from, known * from, _weights())
	check.ok(_differ(found, known) < 0.03, "a turn, scale and shift are found again")
	var gentle := Transform3D(Basis(Vector3.RIGHT, 0.2) * 0.8, Vector3(0.0, 1.0, 0.0))
	var flat := _scattered(true)
	found = _fitting.similarity(flat, gentle * flat, _weights())
	check.ok(_differ(found, gentle) < 0.05, "also from points that all lie in one plane")
	var one := PackedVector3Array([Vector3.ONE])
	var moved := PackedVector3Array([Vector3(3.0, 1.0, 1.0)])
	found = _fitting.similarity(one, moved, PackedFloat32Array([1.0]))
	check.ok(found.is_equal_approx(Transform3D(Basis.IDENTITY, Vector3(2.0, 0.0, 0.0))),
			"one point only shifts")


func _never_shears() -> void:
	var from := _scattered(false)
	var stretched := Transform3D(Basis.from_scale(Vector3(2.0, 0.5, 1.0))) * from
	var found: Transform3D = _fitting.similarity(from, stretched, _weights())
	check.ok(_is_even(found.basis), "a rigid fit never stretches one way more than another")


static func _differ(a: Transform3D, b: Transform3D) -> float:
	var turned := (a.basis.x - b.basis.x).length() + (a.basis.y - b.basis.y).length()
	return turned + (a.origin - b.origin).length()


static func _is_even(turn: Basis) -> bool:
	var lengths := Vector3(turn.x.length(), turn.y.length(), turn.z.length())
	var square := absf(turn.x.normalized().dot(turn.y.normalized())) < 0.001
	return square and absf(lengths.x - lengths.y) < 0.001 and absf(lengths.y - lengths.z) < 0.001


func _leaves_the_ball_alone() -> void:
	var ball: Node3D = await dressed({"shape": "ball", "items": ["scarf", "fez"]})
	var scarf: MeshInstance3D = ball.worn("scarf").get_node("Body")
	check.same(scarf.mesh.resource_path, SCARF_MESH, "on the ball an item keeps its own mesh")
	check.ok(ball.worn("fez").transform == Transform3D.IDENTITY and ball.worn("scarf").visible,
			"and stays where it was made")
	ball.free()


func _seats_rigid_items() -> void:
	var made: Node3D = load(HAT).instantiate()
	var sizes := {}
	for shape: String in ["rectangle_vertical", "cube", "triangle"]:
		var ball: Node3D = await dressed({"shape": shape, "items": ["gentleman_hat"]})
		var hat: Node3D = ball.worn("gentleman_hat")
		sizes[shape] = hat.transform.basis.x.length()
		check.ok(_is_even(hat.transform.basis), "%s: the hat is moved whole, not bent" % shape)
		check.ok(hat.get_node("Hat").mesh == made.get_node("Hat").mesh,
				"%s: with the mesh it was made with" % shape)
		ball.free()
	made.free()
	check.ok(sizes["rectangle_vertical"] < 0.97 and sizes["cube"] > 1.03
			and sizes["triangle"] < sizes["cube"], "the hat takes the size of the top: %s" % sizes)
	for shape: String in ["rectangle_vertical", "cube", "triangle"]:
		await _puts_the_brim_on_top(shape, "gentleman_hat", "Hat")
	for shape: String in ["rectangle_horizontal", "triangle"]:
		await _puts_the_brim_on_top(shape, "beaded_crown", "Body")
		await _puts_the_brim_on_top(shape, "sun_crown", "Body")


func _puts_the_brim_on_top(shape: String, id: String, piece: String) -> void:
	var ball: Node3D = await dressed({"shape": shape, "items": [id]})
	var hat: Node3D = ball.worn(id)
	var top: float = _shapes.on_body(Vector3.UP, _cage(shape)["measures"]).y
	var brim := INF
	for point in _points(hat.get_node(piece).mesh):
		brim = minf(brim, (hat.transform * point).y)
	check.near(brim, top, "%s: %s rests on its brim" % [shape, id], 0.12)
	ball.free()


func _previews_outfits() -> void:
	var stage: SubViewport = load("res://src/ui/avatar_stage.gd").new(192)
	root.add_child(stage)
	var outfits := {
		"cube": ["pickelhaube", "prussian_tunic", "gentleman_monocle", "bow_tie"],
		"triangle": ["camo_helmet", "woodland_camo"],
		"ball": ["crown", "glasses", "necktie", "business_suit", "royal_cape", "medals"],
	}
	for shape: String in outfits:
		var look := {"flag": "uk", "shape": shape, "items": outfits[shape]}
		var shown: bool = await stage.show_look(look)
		check.ok(shown and stage.avatar.is_dressed(), "%s: fitting finishes before capture" % shape)
		check.same(stage.avatar.look()["items"], outfits[shape], "%s: outfit slots" % shape)
	stage.free()


func _scarf_on(shape: String) -> Node3D:
	return await dressed({"shape": shape, "items": ["scarf"]})


func _wraps_and_shares() -> void:
	var first: Node3D = await _scarf_on("cube")
	var second: Node3D = await _scarf_on("cube")
	var other: Node3D = await _scarf_on("triangle")
	var made: Mesh = load(SCARF_MESH)
	var mesh: Mesh = first.worn("scarf").get_node("Body").mesh
	check.ok(mesh != made and mesh == second.worn("scarf").get_node("Body").mesh,
			"two wearers of one shape share one fitted mesh")
	check.ok(mesh != other.worn("scarf").get_node("Body").mesh, "another shape gets its own")
	var before := made.surface_get_arrays(0)
	var after := mesh.surface_get_arrays(0)
	check.ok(after[Mesh.ARRAY_VERTEX].size() == before[Mesh.ARRAY_VERTEX].size()
			and after[Mesh.ARRAY_COLOR] == before[Mesh.ARRAY_COLOR]
			and mesh.surface_get_material(0) == made.surface_get_material(0),
			"the fitted mesh keeps its colours and material")
	_faces_out(after)
	for ball: Node3D in [first, second, other]:
		ball.free()


func _faces_out(arrays: Array) -> void:
	var measures: Dictionary = _cage("cube")["measures"]
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var outward := 0
	var unit := true
	var reach := Vector3.ZERO
	for i in points.size():
		var normal: Vector3 = arrays[Mesh.ARRAY_NORMAL][i]
		unit = unit and absf(normal.length() - 1.0) < 0.01
		outward += int(normal.dot(points[i] - _shapes.on_body(points[i], measures)) > -0.02)
		reach = reach.max(points[i].abs())
	var size: Vector3 = measures["dimensions"]
	check.ok(unit and outward > points.size() * 0.6, "its normals are whole and face out")
	check.ok(reach.x > size.x and reach.z > size.z and reach.x < size.x + 0.6,
			"the scarf goes round the cube's outline: reaches %s of %s" % [reach, size])


func _shares_ink() -> void:
	var first: Node3D = await _scarf_on("cube")
	var second: Node3D = await _scarf_on("cube")
	for i in FIT_FRAMES:
		if first.worn("scarf").has_node(HULL) and second.worn("scarf").has_node(HULL):
			break
		await process_frame
	var hull: MeshInstance3D = first.worn("scarf").get_node(HULL)
	var scarf: Mesh = first.worn("scarf").get_node("Body").mesh
	check.ok(hull.mesh == second.worn("scarf").get_node(HULL).mesh,
			"two wearers share one ink hull made from the fitted mesh")
	var wider: bool = hull.mesh.get_aabb().size.x > scarf.get_aabb().size.x
	check.ok(wider, "the ink follows the fitted mesh")
	first.free()
	second.free()


func _refits() -> void:
	var ball: Node3D = await dressed({"shape": "cube", "items": FOUR})
	check.ok(ball.worn("fez").transform != Transform3D.IDENTITY, "a hat on a cube has been moved")
	ball.apply_look({"shape": "ball", "items": FOUR})
	check.ok(ball.worn("fez").transform == Transform3D.IDENTITY and ball.worn("fez").visible,
			"back on the ball it is as made")
	ball.free()


func _wraps_eyewear_round_the_sides() -> void:
	var ball: Node3D = await dressed({"shape": "cube", "items": ["sunglasses"]})
	var measures: Dictionary = _cage("cube")["measures"]
	var centre: Vector3 = measures["center"]
	var sunk := 0
	var behind := 0
	for point in _points(ball.worn("sunglasses").get_node("Trim").mesh):
		var skin: Vector3 = _shapes.on_body(point, measures)
		sunk += int(centre.distance_to(point) < centre.distance_to(skin) - 0.02)
		behind += int(point.z > centre.z)
	check.same(sunk, 0, "eyewear stays outside the body where it turns the corner")
	check.ok(behind > 0, "and its arms reach past the middle of the sides")
	ball.free()


# How far each worn item of a ball travels over a little while, by item id.
func _travel(ball: Node3D) -> Dictionary:
	var low := {}
	var high := {}
	for sample in RIDE_SAMPLES:
		for id: String in FOUR:
			var at: Vector3 = ball.worn(id).global_position
			low[id] = at.min(low.get(id, at))
			high[id] = at.max(high.get(id, at))
		await create_timer(RIDE_PAUSE).timeout
	var travel := {}
	for id: String in FOUR:
		travel[id] = high[id] - low[id]
	return travel


func _rides_the_tesseract() -> void:
	var ball: Node3D = await dressed({"shape": "tesseract", "items": FOUR})
	var travel: Dictionary = await _travel(ball)
	check.ok(travel["fez"].y > 0.02, "on the tesseract a hat rides the top of the frame")
	check.ok(travel["glasses"].z > 0.02 and travel["medals"].z > 0.02,
			"what is before the eyes rides the leading face")
	check.ok(travel["scarf"].length() < 0.0001, "what is wrapped round stays with the cube")
	ball.free()


func _keeps_slots() -> void:
	var crowded := ["no_longer_made", "fez", "ushanka", "scarf", "bow_tie", "glasses"]
	crowded.append_array(["gentleman_monocle", "medals"])
	var ball: Node3D = await dressed({"shape": "cube", "items": crowded})
	check.same(ball.look()["items"], FOUR, "one item to a slot, gone ones dropped")
	ball.apply_look({"items": ["no_longer_made"]})
	check.ok(ball.look()["items"].is_empty() and ball.worn("fez") == null,
			"a look naming only a removed item wears nothing")
	ball.free()


func _pins_over_outerwear() -> void:
	var alone := {"shape": "cube", "items": ["order_star"]}
	var layers := {"shape": "cube", "items": ["royal_cape", "order_star"]}
	var first: Node3D = await dressed(alone)
	var second: Node3D = await dressed(layers)
	var shift: Vector3 = second.worn("order_star").position
	check.ok(shift.z < 0.0 and first.worn("order_star").position == Vector3.ZERO,
			"lifting the pin above the cape leaves other wearers alone")
	first.apply_look(layers)
	await fitted(first)
	check.same(first.worn("order_star").position, shift, "a cape lifts an existing pin")
	first.apply_look(alone)
	check.same(first.worn("order_star").position, Vector3.ZERO, "removing the cape lowers the pin")
	first.free()
	second.free()


func _fits_new_items_from_data_alone() -> void:
	var items: Dictionary = root.get_node("Packs").catalog()["items"]
	items["party_hat"] = {"pack": "hats", "scene": FEZ, "slot": "head"}
	var ball: Node3D = await dressed({"shape": "rectangle_horizontal", "items": ["party_hat"]})
	var hat: Node3D = ball.worn("party_hat")
	var reshaped: bool = hat.get_node("Body").mesh.resource_path == ""
	check.ok(reshaped and hat.transform == Transform3D.IDENTITY,
			"a new catalog entry with no fit named is wrapped onto the shape")
	items["party_hat"]["fit"] = "seat"
	var seated: Node3D = await dressed({"shape": "triangle", "items": ["party_hat"]})
	check.ok(seated.worn("party_hat").transform != Transform3D.IDENTITY,
			"and naming seat in the catalog seats it")
	items.erase("party_hat")
	ball.free()
	seated.free()
