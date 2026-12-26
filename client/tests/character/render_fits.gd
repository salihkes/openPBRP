# Renders every wearable, or those named after --, on every shape from the front and three quarters.
extends "res://tests/character/render_stage.gd"

const SPACING := 1.9
const BAND := Rect2i(0, 72, 1800, 576)
const TURNS := [0.0, 0.75]
const INK_FRAMES := 40
const SUN_FROM := Vector3(3.0, 5.0, -4.0)
const EYE := Vector2(12.2, 1.5)
const AIM_HEIGHT := 1.05
const VIEW_HEIGHT := 5.8
const OUTFIT := ["fez", "scarf", "glasses", "medals"]
const OUTFIT_TURN := 0.4

var _radius := 0.0


func run() -> void:
	var planet := add_planet()
	_radius = planet.radius
	build_stage(_radius)
	var catalog: Dictionary = root.get_node("Packs").catalog()
	var shapes: Array = catalog["shapes"].keys()
	shapes.erase("auto")
	var wanted := OS.get_cmdline_user_args()
	for item: String in catalog["items"]:
		if wanted.is_empty() or item in wanted or catalog["items"][item]["pack"] in wanted:
			await _shoot_sheet(shapes, item)
	if not wanted.is_empty():
		return
	var all := await _shoot(shapes, OUTFIT, OUTFIT_TURN)
	save(all.get_region(BAND), "fit_four_items")


# One picture of an item: the shapes from the front above, from three quarters below.
func _shoot_sheet(shapes: Array, item: String) -> void:
	var size := Vector2i(BAND.size.x, BAND.size.y * TURNS.size())
	var sheet := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for row in TURNS.size():
		var view := await _shoot(shapes, [item], TURNS[row])
		if view.get_format() != sheet.get_format():
			view.convert(sheet.get_format())
		sheet.blit_rect(view, BAND, Vector2i(0, BAND.size.y * row))
	save(sheet, "fit_" + item)


func _shoot(shapes: Array, items: Array, turn: float) -> Image:
	for old in stage.get_children():
		old.free()
	var up := Vector3.BACK
	var feet := up * _radius
	var north := SurfaceFrame.true_north(up)
	var east := SurfaceFrame.true_east(up)
	for i in shapes.size():
		var ball: Node3D = part("countryball").new()
		stage.add_child(ball)
		var along := (i - (shapes.size() - 1) * 0.5) * SPACING
		stand(ball, (feet + east * along).normalized() * _radius, (-north).rotated(up, turn))
		ball.apply_look({"flag": "uk", "shape": shapes[i], "items": items})
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = VIEW_HEIGHT
	camera.look_at_from_position(feet - north * EYE.x + up * EYE.y, feet + up * AIM_HEIGHT, up)
	light(feet, SUN_FROM)
	for ball: Node3D in stage.get_children():
		await fitted(ball)
	await wait(INK_FRAMES)
	return shot()
