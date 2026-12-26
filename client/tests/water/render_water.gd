# Renders a shoreline from walking height and the view from under water for each quality tier.
extends SceneTree

const Rig := preload("res://tests/sky/rig.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const PLACE := Vector2(38.0, 27.0)
const SEARCH_REACH := 45.0
const SEARCH_STEP := 3.0
const LOOK_AHEAD := 9.0
const SETTLE_FRAMES := 24
const BEACH_RISE := Vector2(0.25, 0.9)
const DEEP_ENOUGH := 1.0
const NO_HEADING := -1.0

var _rig := Rig.new()


# Run with a window (not --headless) and --rendering-method gl_compatibility.
func _initialize() -> void:
	_rig.planet.focus = Frame.direction(PLACE.x, PLACE.y)
	root.add_child(_rig)
	_run.call_deferred()


func _run() -> void:
	var shore := _find_shore()
	var beach: Vector3 = shore.beach
	var heading: float = shore.heading
	_rig.stand(beach, Rig.EYE_HEIGHT, heading, -9.0)
	var calm := _rig.find_clock(func(wx: Dictionary) -> bool:
		return wx.cover < 0.45 and wx.rain < 0.01 and wx.fog < 0.05)
	var rainy := _rig.find_clock(func(wx: Dictionary) -> bool: return wx.rain > 0.5)
	for tier: int in Rig.TIER_NAMES:
		_rig.set_quality(tier)
		_rig.clock = calm
		_rig.stand(beach, Rig.EYE_HEIGHT, heading, -9.0)
		_rig.place_sun(32.0, heading + 25.0)
		await _rig.settle(4)
		_rig.water.add_wake(shore.water, 1.0)
		await _shoot("shore_%s.png" % Rig.TIER_NAMES[tier])
		_rig.place_sun(3.0, heading - 10.0)
		await _shoot("shore_sunset_%s.png" % Rig.TIER_NAMES[tier])
		_rig.place_sun(32.0, heading + 25.0)
		_rig.clock = rainy
		await _shoot("shore_rain_%s.png" % Rig.TIER_NAMES[tier])
		_rig.clock = calm
		_dive(shore.deep, heading)
		await _shoot("underwater_%s.png" % Rig.TIER_NAMES[tier])
	quit(0)


# The first spot of low land with water a few metres ahead (beach, heading, water), and the
# deepest water nearby (deep).
func _find_shore() -> Dictionary:
	var planet := _rig.planet
	var shore := {"deep": planet.focus}
	for here: Vector3 in _rig.nearby(SEARCH_REACH, SEARCH_STEP):
		if planet.surface_radius(here) < planet.surface_radius(shore.deep):
			shore.deep = here
		var heading := NO_HEADING if shore.has("beach") else _heading_to_water(here)
		if heading != NO_HEADING:
			shore.merge({"beach": here, "heading": heading, "water": _step(here, heading)})
	return shore


# The heading from a beach toward water deep enough to show, or NO_HEADING.
func _heading_to_water(here: Vector3) -> float:
	var planet := _rig.planet
	var rise: float = planet.surface_radius(here) - planet.sea_radius
	if rise < BEACH_RISE.x or rise > BEACH_RISE.y:
		return NO_HEADING
	for heading in range(0, 360, 30):
		if planet.sea_radius - planet.surface_radius(_step(here, heading)) > DEEP_ENOUGH:
			return float(heading)
	return NO_HEADING


func _step(from: Vector3, heading: float) -> Vector3:
	var turn := deg_to_rad(heading)
	var metres := Vector2(sin(turn), cos(turn)) * LOOK_AHEAD
	return Rig.offset(from, _rig.planet.radius, metres)


func _dive(place: Vector3, heading: float) -> void:
	_rig.stand(place, 0.0, heading, 14.0)
	var bed: float = _rig.planet.surface_radius(place)
	_rig.camera.global_position = place * maxf(bed + 0.8, _rig.planet.sea_radius - 1.6)
	_rig.sky.set_viewer(_rig.camera.global_position)


func _shoot(file: String) -> void:
	await _rig.settle(SETTLE_FRAMES)
	_rig.snapshot(file)
