# Renders the countryball in every mood, shape and outfit to output/character/ for looking at.
extends "res://tests/character/render_stage.gd"

const SPACING := 1.7
const MOODS_PER_ROW := 6
const SETTLE_FRAMES := 6
const ITEM_FRAMES := 200
const SUN_FROM := Vector3(3.0, 5.0, -4.0)
const VIEW_SPREAD := 1.12
const EYE_HEIGHT := 1.1
const AIM_HEIGHT := 0.75
const FOV := 35.0

var _radius := 0.0
var _up := Vector3.BACK
var _frames := SETTLE_FRAMES


func run() -> void:
	var planet := add_planet()
	_radius = planet.radius
	build_stage(_radius)
	await _shoot_looks()
	await _shoot_flags()
	await _shoot_items()
	await _shoot_speech()
	await _shoot_places()


func _shapes() -> Array:
	var shapes: Array = root.get_node("Packs").catalog()["shapes"].keys()
	shapes.erase("auto")
	return shapes


func _shoot_looks() -> void:
	var moods: Dictionary = root.get_node("Packs").catalog()["moods"]
	for first in range(0, moods.size(), MOODS_PER_ROW):
		var row := []
		for mood in moods.keys().slice(first, first + MOODS_PER_ROW):
			row.append({"mood": mood, "label": moods[mood].get("label", mood)})
		var title := "moods_uk" if first == 0 else "moods_uk_%02d" % (first / MOODS_PER_ROW + 1)
		await _shoot(title, row)
	await _shoot("shapes_uk", _shapes().map(func(shape): return {"shape": shape, "label": shape}))
	await _shoot("shapes_uk_back", _shapes().map(func(shape): return {"shape": shape}), 0.0, true)


func _shoot_flags() -> void:
	var plain := plain_flag()
	var atlas := atlas_flag()
	var plain_shapes := _shapes().map(func(shape): return {"shape": shape, "flag": plain})
	var atlas_shapes := _shapes().map(func(shape): return {"shape": shape, "flag": atlas})
	await _shoot("shapes_plain_flag", plain_shapes)
	await _shoot("shapes_atlas_flag", atlas_shapes)
	await _shoot("plain_flag_sides", [{"flag": plain}, {"flag": atlas}], 0.9)
	await _shoot("plain_flag_back", [{"flag": plain}, {"flag": atlas}], 0.0, true)


func _shoot_items() -> void:
	var four := ["hair_bow", "scarf", "glasses", "medals"]
	_frames = ITEM_FRAMES
	await _shoot("items", [
		{"items": ["gentleman_hat", "gentleman_monocle"], "label": "top hat, monocle"},
		{"items": ["fez", "glasses", "bow_tie"], "label": "fez, glasses, bow tie"},
		{"items": ["ushanka", "scarf"], "label": "ushanka, scarf"},
		{"items": ["beret", "medals"], "label": "beret, medals"},
		{"items": four, "shape": "cube", "label": "four on a cube"},
	])
	_frames = SETTLE_FRAMES


func _shoot_speech() -> void:
	await _shoot("tag_and_bubble", [
		{"label": "Guest2", "say": "Hi there! Welcome."},
		{"label": "LongWinded_Name_20", "say": "[b]not markup[/b] " + "long text ".repeat(40)},
		{"label": "Quiet"},
	])


func _shoot_places() -> void:
	_up = Vector3.UP
	await _shoot("at_north_pole", [{"label": "Pole", "say": "Top of the world"}, {"mood": "happy"}])
	_up = Vector3.DOWN
	await _shoot("at_south_pole", [{"label": "South", "say": "Still upright"}, {"mood": "sad"}])
	_up = Vector3.RIGHT
	await _shoot("at_equator", [{"label": "Equator", "say": "Zero latitude"}, {"mood": "serious"}])


# A row of balls, one for each spec, seen from the south (or from behind them).
func _shoot(title: String, specs: Array, turn := 0.0, from_behind := false) -> void:
	for old in stage.get_children():
		old.queue_free()
	var feet := _up * _radius
	var north := SurfaceFrame.true_north(_up)
	var east := SurfaceFrame.true_east(_up)
	var facing := (north if from_behind else -north).rotated(_up, turn)
	for i in specs.size():
		var ball: Node3D = part("countryball").new()
		stage.add_child(ball)
		var along := (i - (specs.size() - 1) * 0.5) * SPACING
		stand(ball, (feet + east * along).normalized() * _radius, facing)
		_dress(ball, specs[i])
	var back := (specs.size() * SPACING + 0.8) / VIEW_SPREAD
	camera.fov = FOV
	var eye := feet - north * back + _up * EYE_HEIGHT
	camera.look_at_from_position(eye, feet + _up * AIM_HEIGHT, _up)
	light(feet, SUN_FROM)
	await wait(_frames)
	save(shot(), title)


func _dress(ball: Node3D, spec: Dictionary) -> void:
	ball.apply_look({
		"flag": "uk",
		"shape": spec.get("shape", "ball"),
		"mood": spec.get("mood", "neutral"),
		"items": spec.get("items", []),
	})
	if spec.has("flag"):
		ball.set_flag_texture(spec["flag"])
	if spec.has("label"):
		ball.set_label(spec["label"])
	if spec.has("say"):
		ball.say(spec["say"])
