# Measures what the ground costs to draw at walking height, per detail setting and quality tier.
extends "res://tests/planet/render_views.gd"

const DETAILS := [0.5, 0.75, 1.0]
# Walking-height views: [name, latitude, longitude, heading in degrees].
const VIEWS := [["meadow", 48.6, 11.0, 200.0], ["spawn shore", 41.07, 29.23, 60.0]]
const SIZE := Vector2i(7680, 4320)
# The figures are given for a 1920 by 1080 frame, a sixteenth of what is drawn here.
const SHARE := 1.0 / 16.0
const EYE_HEIGHT := 1.6
const WARM_FRAMES := 30
const TIMED_FRAMES := 80
const RUNS := 3
const BODY := "res://src/planet/terrain.gdshaderinc"
const FRAGMENT := "void fragment() {"
const REPORT := "cost: %s, detail %.2f (%d patches), quality %d: ground shading %.3f ms dry, " \
	+ "%.3f ms in rain on snow"

var _target: SubViewport
var _probe: SubViewport
var _shader: Shader


# A shader file named after "--" is measured in place of the current ground shader.
func _run() -> void:
	_shader = load("res://src/planet/terrain.gdshader")
	var replaced := OS.get_cmdline_user_args()
	if not replaced.is_empty():
		_shader.code = FileAccess.get_file_as_string(replaced[0])
	_planet = load(EARTH).instantiate()
	root.add_child(_planet)
	_add_light()
	_camera = Camera3D.new()
	_target = SubViewport.new()
	_target.size = SIZE
	_target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_target.add_child(_camera)
	root.add_child(_target)
	root.disable_3d = true
	_probe = SubViewport.new()
	_probe.size = Vector2i(8, 8)
	_probe.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_probe)
	for view: Array in VIEWS:
		await _ground_shot("measure_view", view[1], view[2], view[3], EYE_HEIGHT, 7.0)
		for detail: float in DETAILS:
			await _measure_detail(view[0], detail)
	quit(0)


func _measure_detail(view: String, detail: float) -> void:
	_planet.detail = detail
	var include := "#include \"%s\"" % BODY
	var full := _shader.code.replace(include, FileAccess.get_file_as_string(BODY))
	_shader.code = full.left(full.find(FRAGMENT)) + FRAGMENT + " ALBEDO = vec3(0.5); }"
	var plain := await _timed(0, 0.0, 0.0, 0.0)
	_shader.code = full
	var patches: int = _planet.get_node("Terrain").patch_count()
	for quality in 3:
		var dry := await _timed(quality, 0.0, 0.0, 0.0)
		var stormy := await _timed(quality, 1.0, 1.0, 0.5)
		print(REPORT % [view, detail, patches, quality, (dry - plain) * SHARE,
				(stormy - plain) * SHARE])


# Milliseconds to draw one frame: the best average of a few runs. Reading a tiny image back
# makes the GPU finish first.
func _timed(quality: int, rain: float, wetness: float, snow: float) -> float:
	_planet.set_terrain_parameter("ground_quality", quality)
	_planet.set_terrain_parameter("local_rain", rain)
	_planet.set_terrain_parameter("ground_wetness", wetness)
	_planet.set_terrain_parameter("ground_snow", snow)
	for i in WARM_FRAMES:
		await process_frame
	var best := INF
	for run in RUNS:
		var started := Time.get_ticks_usec()
		for i in TIMED_FRAMES:
			RenderingServer.force_draw(false)
			_probe.get_texture().get_image()
		best = minf(best, (Time.get_ticks_usec() - started) / 1000.0 / TIMED_FRAMES)
	return best
