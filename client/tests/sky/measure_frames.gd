# Measures the frame time of sky, weather and water for each quality tier in three views.
extends SceneTree

const Rig := preload("res://tests/sky/rig.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const PLACE := Vector2(38.0, 27.0)
const WARM_UP_FRAMES := 40
const MEASURED_FRAMES := 240
const ORBIT_RADII := 3.0

var _rig := Rig.new()


# Run with a window (not --headless) and --rendering-method gl_compatibility.
func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_rig.planet.focus = Frame.direction(PLACE.x, PLACE.y)
	root.add_child(_rig)
	_run.call_deferred()


func _run() -> void:
	var here := Frame.direction(PLACE.x, PLACE.y)
	_rig.stand(here, Rig.EYE_HEIGHT, 200.0, 10.0)
	var fair := _rig.find_clock(_is_fair)
	var rainy := _rig.find_clock(func(wx: Dictionary) -> bool: return wx.rain > 0.6)
	print("window %s" % [root.size])
	for tier: int in Rig.TIER_NAMES:
		_rig.set_quality(tier)
		_rig.clock = fair
		_rig.stand(here, Rig.EYE_HEIGHT, 200.0, 10.0)
		_rig.place_sun(45.0, 170.0)
		await _report(tier, "fair sky from the ground")
		_rig.clock = rainy
		await _report(tier, "overcast with rain")
		_rig.clock = fair
		_rig.orbit(here, ORBIT_RADII)
		await _report(tier, "planet from orbit")
	quit(0)


func _is_fair(wx: Dictionary) -> bool:
	return wx.cover > 0.3 and wx.cover < 0.45


func _report(tier: int, view: String) -> void:
	await _rig.settle(WARM_UP_FRAMES)
	var start := Time.get_ticks_usec()
	await _rig.settle(MEASURED_FRAMES)
	var each := (Time.get_ticks_usec() - start) / 1000.0 / MEASURED_FRAMES
	var row := [Rig.TIER_NAMES[tier], view, each, 1000.0 / each]
	print("%-6s  %-26s  %6.2f ms  (%4.0f frames a second)" % row)
