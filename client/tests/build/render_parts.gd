# Draws parts without a server: every finish, lights in the dark, and what a frame of many costs.
extends SceneTree

const Wire := preload("res://tests/build/wire.gd")
const Parts := preload("res://plugins/build/parts.gd")
const Store := preload("res://plugins/build/store.gd")
const Harness := preload("res://tests/build/harness.gd")
const PART_VIEW := "res://plugins/build/part_view.gd"
const LAMPS := "res://plugins/build/lamps.gd"
const OUT := "res://../output/build/"
const R := Wire.RADIUS
const MEASURED_FRAMES := 240

var store := Store.new()
var view: Node3D
var lamps: Node3D
var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var world := WorldEnvironment.new()


# Run windowed; with -- --count=N it measures N parts instead of drawing the picture sets.
func _initialize() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	await process_frame
	_build_stage()
	var count := int(Harness.argument("count", "0"))
	if count > 0:
		await _measure(count)
	else:
		await _show_finishes()
		await _show_lights()
	quit(0)


# A flat stretch of ground at the north pole, a sun and a plain sky.
func _build_stage() -> void:
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(400, 400)
	ground.position = Vector3(0, R, 0)
	ground.material_override = StandardMaterial3D.new()
	ground.material_override.albedo_color = Color(0.36, 0.45, 0.3)
	root.add_child(ground)
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	root.add_child(world)
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	root.add_child(camera)
	camera.make_current()
	view = load(PART_VIEW).new()
	root.add_child(view)
	view.setup(store)
	lamps = load(LAMPS).new()
	root.add_child(lamps)
	lamps.setup(store)


func _fill(parts: Array) -> void:
	store.begin_reading()
	store.add_page(0, parts)
	store.finish_reading()
	while view.pending() > 0:
		await process_frame


func _look(from: Vector3, at: Vector3) -> void:
	camera.look_at_from_position(Vector3(0, R, 0) + from, Vector3(0, R, 0) + at)


func _capture(label: String) -> void:
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(OUT + label + ".png")
	print("RENDER captured ", label)


# A row per finish, a column per shape; the last column is half clear, the row behind is
# fully reflective.
func _show_finishes() -> void:
	var parts := []
	var colors := [[196, 40, 28], [13, 105, 172], [245, 205, 48], [75, 151, 75], [163, 162, 165],
			[255, 102, 204], [248, 248, 248]]
	for row in Parts.MATERIALS.size():
		for column in Parts.SHAPES.size() + 2:
			var shape: String = Parts.SHAPES[column % Parts.SHAPES.size()]
			var changes := {
				"shape": shape, "material": Parts.MATERIALS[row], "color": colors[row],
				"p": [column * 1.5 - 4.5, R + 0.5, row * 1.6 - 5.0], "size": [1.0, 1.0, 1.0],
				"transparency": 0.5 if column == Parts.SHAPES.size() else 0.0,
				"reflectance": 1.0 if column == Parts.SHAPES.size() + 1 else 0.0,
			}
			parts.append(Wire.part(parts.size() + 1, changes))
	await _fill(parts)
	_look(Vector3(0, 7.5, 9.5), Vector3(0, 0, -0.5))
	await _capture("render_finishes")
	_look(Vector3(-7, 2.0, 7.5), Vector3(0, 0.3, 0))
	await _capture("render_finishes_low")


func _show_lights() -> void:
	sun.light_energy = 0.02
	world.environment.ambient_light_energy = 0.05
	world.environment.background_energy_multiplier = 0.05
	var parts := []
	for i in 12:
		var kind := "spot" if i % 2 == 0 else "point"
		var light := {"kind": kind, "range": 5.0, "brightness": 2.0, "angle": 70.0, "face": 5,
				"color": [[255, 220, 160], [120, 200, 255], [255, 120, 160]][i % 3]}
		parts.append(Wire.part(i + 1, {
			"shape": "sphere", "material": "neon", "color": light["color"], "light": light,
			"p": [(i % 6) * 5.0 - 12.5, R + 2.5, -(i / 6) * 9.0 - 2.0], "size": [0.6, 0.6, 0.6],
		}))
		parts.append(Wire.part(100 + i, {
			"p": [(i % 6) * 5.0 - 12.5, R + 0.5, -(i / 6) * 9.0 - 3.5], "size": [1.0, 1.0, 1.0],
		}))
	await _fill(parts)
	_look(Vector3(0, 8, 12), Vector3(0, 0, -4))
	for i in 40:
		await process_frame
	print("RENDER lights shining=", lamps.shining(), " of 12, most=", lamps.most())
	await _capture("render_lights_at_night")


# Parts scattered over a field in a few finishes; prints what drawing a frame costs with and
# without them.
func _measure(count: int) -> void:
	var parts := []
	var side := ceili(sqrt(count))
	for i in count:
		var changes := {
			"shape": Parts.SHAPES[i % Parts.SHAPES.size()],
			"material": Parts.MATERIALS[(i / 7) % Parts.MATERIALS.size()],
			"color": [(i * 37) % 256, (i * 91) % 256, (i * 53) % 256],
			"p": [(i % side) * 1.4 - side * 0.7, R + 0.4 + (i % 5) * 0.3, -(i / side) * 1.4],
			"transparency": 0.4 if i % 11 == 0 else 0.0,
		}
		parts.append(Wire.part(i + 1, changes))
	_look(Vector3(0, side * 0.5, side * 0.9), Vector3(0, 0, -side * 0.6))
	var before := await _frame_times()
	var began := Time.get_ticks_msec()
	await _fill(parts)
	var filled := Time.get_ticks_msec() - began
	var with_parts := await _frame_times()
	var draws := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	print("RENDER %d parts: %.2f ms a frame, worst %.2f (empty stage: %.2f, worst %.2f); "
			% [count, with_parts[0], with_parts[1], before[0], before[1]],
			"shown in %d ms, %d draw calls, %d batches" % [filled, draws, view.get_child_count()])
	await _capture("render_%d_parts" % count)


# Milliseconds to draw one frame: [mean, worst]. Frames are drawn by hand, back to back with
# vertical sync off, so the graphics card's share shows and a covered window is still measured.
func _frame_times() -> Array:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for i in 30:
		await process_frame
	var worst := 0.0
	var began := Time.get_ticks_usec()
	var last := began
	for i in MEASURED_FRAMES:
		RenderingServer.force_draw()
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
	root.get_texture().get_image()
	return [(Time.get_ticks_usec() - began) / 1000.0 / MEASURED_FRAMES, worst]
