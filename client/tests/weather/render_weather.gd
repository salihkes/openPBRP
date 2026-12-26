# Renders rain under an overcast sky, a thunderstorm and snowfall for each quality tier.
extends SceneTree

const Rig := preload("res://tests/sky/rig.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const SETTLE_FRAMES := 20
const PLACE := Vector2(38.0, 27.0)
const COLD_PLACE := Vector2(78.0, 100.0)
const WARM_PLACE := Vector2(4.0, 27.0)
const STRIKE_WAIT_FRAMES := 3000
const STRIKE_CLOCK_STEP := 0.05

var _rig := Rig.new()


# Run with a window (not --headless) and --rendering-method gl_compatibility.
func _initialize() -> void:
	_rig.planet.focus = Frame.direction(PLACE.x, PLACE.y)
	root.add_child(_rig)
	_run.call_deferred()


func _run() -> void:
	_rig.place_sun(40.0, 150.0)
	_stand(PLACE)
	var rainy := _rig.find_clock(func(wx: Dictionary) -> bool: return wx.rain > 0.6)
	_stand(COLD_PLACE)
	var snowy := _rig.find_clock(func(wx: Dictionary) -> bool: return wx.snow > 0.45)
	_stand(WARM_PLACE)
	var stormy := _rig.find_clock(func(wx: Dictionary) -> bool: return wx.thunder > 0.5)
	for tier: int in Rig.TIER_NAMES:
		_rig.set_quality(tier)
		_stand(PLACE)
		_rig.place_sun(40.0, 150.0)
		_rig.clock = rainy
		await _shoot("rain_%s.png" % Rig.TIER_NAMES[tier])
		_stand(WARM_PLACE)
		_rig.place_sun(-20.0, 150.0)
		await _strike(stormy, "thunder_%s.png" % Rig.TIER_NAMES[tier])
		_stand(COLD_PLACE)
		_rig.place_sun(12.0, 150.0)
		_rig.clock = snowy
		await _shoot("snow_%s.png" % Rig.TIER_NAMES[tier])
	quit(0)


func _stand(place: Vector2) -> void:
	_rig.stand(Frame.direction(place.x, place.y), Rig.EYE_HEIGHT, 200.0, 8.0)


# Runs the clock on from a stormy moment until lightning strikes, then turns to face it.
func _strike(from: float, file: String) -> void:
	_rig.clock = from
	var here := _rig.up
	for i in STRIKE_WAIT_FRAMES:
		_rig.clock += STRIKE_CLOCK_STEP
		await process_frame
		if _rig.weather.flash.w <= 0.0:
			continue
		var bolt: Node3D = _rig.weather.find_child("Bolt", true, false)
		var away := bolt.global_position - here * _rig.planet.radius
		_rig.stand(here, Rig.EYE_HEIGHT, rad_to_deg(Frame.heading(here, away)), 16.0)
		await _rig.settle(2)
		_rig.snapshot(file)
		return
	push_error("no lightning struck in the time allowed")


func _shoot(file: String) -> void:
	await _rig.settle(SETTLE_FRAMES)
	_rig.snapshot(file)
