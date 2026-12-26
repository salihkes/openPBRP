# Renders the sky at noon, sunset, night and from orbit for each quality tier, to be looked at.
extends SceneTree

const Rig := preload("res://tests/sky/rig.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const SETTLE_FRAMES := 6
const PLACE := Vector2(38.0, 27.0)
const ORBIT_RADII := 3.4

var _rig := Rig.new()


# Run with a window (not --headless) and --rendering-method gl_compatibility.
func _initialize() -> void:
	_rig.planet.focus = Frame.direction(PLACE.x, PLACE.y)
	root.add_child(_rig)
	_run.call_deferred()


func _run() -> void:
	var here := Frame.direction(PLACE.x, PLACE.y)
	_rig.stand(here, Rig.EYE_HEIGHT, 200.0, 18.0)
	_rig.clock = _rig.find_clock(func(wx: Dictionary) -> bool:
		return wx.cover > 0.3 and wx.cover < 0.45 and wx.fog < 0.05)
	for tier: int in Rig.TIER_NAMES:
		_rig.set_quality(tier)
		_rig.stand(here, Rig.EYE_HEIGHT, 200.0, 18.0)
		_rig.place_sun(55.0, 170.0)
		_rig.sky.set_bodies([])
		await _shoot("noon_%s.png" % Rig.TIER_NAMES[tier])
		_rig.stand(here, Rig.EYE_HEIGHT, 265.0, 12.0)
		_rig.place_sun(1.5, 270.0)
		await _shoot("sunset_%s.png" % Rig.TIER_NAMES[tier])
		_rig.stand(here, Rig.EYE_HEIGHT, 150.0, 28.0)
		_rig.place_sun(-32.0, 320.0)
		_rig.sky.set_bodies(_night_bodies())
		await _shoot("night_%s.png" % Rig.TIER_NAMES[tier])
		_rig.place_sun(48.0, 150.0)
		_rig.orbit(here, ORBIT_RADII)
		await _shoot("orbit_%s.png" % Rig.TIER_NAMES[tier])
	quit(0)


func _night_bodies() -> Array:
	var moon := _rig.local_direction(34.0, 160.0)
	return [
		{"name": "Moon", "direction": moon, "angular_radius": deg_to_rad(0.26) * 4.0,
			"color": Color(0.82, 0.80, 0.74), "phase": 0.7, "sun_side": Vector3.ZERO},
		{"name": "Venus", "direction": _rig.local_direction(22.0, 128.0),
			"angular_radius": 0.00005, "color": Color(1.0, 0.96, 0.84), "phase": 0.6,
			"sun_side": Vector3.ZERO},
	]


func _shoot(file: String) -> void:
	await _rig.settle(SETTLE_FRAMES)
	_rig.snapshot(file)
