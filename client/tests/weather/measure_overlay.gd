# Measures what the snow and rain overlay costs on a few hundred placed meshes, per quality tier.
extends SceneTree

const Rig := preload("res://tests/sky/rig.gd")
const Town := preload("res://tests/weather/stand_in_town.gd")
const Scripted := preload("res://tests/weather/scripted_weather.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const PLACE := Vector2(12.0, 80.0)
const START := 1798286400.0
const MINUTE := 60.0
const BLOCKS := 300
const BLOCK_SPACING := 7.0
const WARM_UP_FRAMES := 60
const MEASURED_FRAMES := 240
# Minutes after the start, and what the weather is doing then.
const STATES := [
	[-1.0, "dry, no overlay"], [7.0, "snow lying and falling"], [23.0, "raining on wet ground"],
]

var _rig := Rig.new()
var _town := Town.new()


# Run with a window (not --headless) and --rendering-method gl_compatibility.
func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_rig.planet.focus = Frame.direction(PLACE.x, PLACE.y)
	_town.build(_rig.planet, _rig.planet.focus)
	_town.add_block_field(BLOCKS, BLOCK_SPACING)
	root.add_child(_rig)
	_run.call_deferred()


func _run() -> void:
	_rig.weather.use_field(_snow_then_thaw_then_rain())
	_rig.stand(_rig.planet.focus, 9.0, 0.0, -12.0)
	_rig.place_sun(40.0, 200.0)
	print("window %s, %d placed meshes" % [root.size, _town.meshes().size()])
	for tier: int in Rig.TIER_NAMES:
		_rig.set_quality(tier)
		for state: Array in STATES:
			await _report(Rig.TIER_NAMES[tier], START + state[0] * MINUTE, state[1])
	quit(0)


func _snow_then_thaw_then_rain() -> Scripted:
	var scripted := Scripted.new()
	scripted.add(START, Vector4(0.0, 0.0, 12.0, 0.1))
	scripted.add(START + 8.0 * MINUTE, Vector4(0.0, 0.8, -5.0, 0.9))
	scripted.add(START + 20.0 * MINUTE, Vector4(0.0, 0.0, 9.0, 0.05))
	scripted.add(START + 26.0 * MINUTE, Vector4(0.8, 0.0, 10.0, 0.9))
	return scripted


func _report(tier_name: String, clock: float, title: String) -> void:
	_rig.clock = clock
	_rig.weather.settle_ground()
	await _rig.settle(WARM_UP_FRAMES)
	var start := Time.get_ticks_usec()
	await _rig.settle(MEASURED_FRAMES)
	var each := (Time.get_ticks_usec() - start) / 1000.0 / MEASURED_FRAMES
	var row := [tier_name, title, each, _town.dressed_count()]
	print("%-6s  %-24s  %6.2f ms  %3d meshes wear the overlay" % row)
