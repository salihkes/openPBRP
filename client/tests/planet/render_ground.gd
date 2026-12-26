# Renders the ground up close: its textures, snow building up, wet ground and each quality tier.
extends "res://tests/planet/render_views.gd"

const SNOW_STEPS := [0.0, 0.3, 0.7, 1.0]
const SLOPE_SNOW_STEPS := [0.0, 0.5, 0.8, 1.0]
const EYE_HEIGHT := 1.6
const SHORE_HEADINGS := 24
# How far up the beach from the water the shore shots stand, in metres.
const UP_THE_BEACH := 3.0
# The turn, in radians, from facing the sea to looking along the shore.
const ALONG_THE_SHORE := 1.2
# Walking-height views: [name, latitude, longitude, heading in degrees, eye height, look ahead].
const SITES := [
	["coast", 40.99, 28.9, 60.0, 1.6, 6.0],
	["meadow", 48.6, 11.0, 200.0, 1.6, 7.0],
	["alps", 46.3, 9.0, 150.0, 2.0, 30.0],
	["desert", 23.0, 10.0, 90.0, 1.6, 7.0],
]

var prefix := "ground"


func _run() -> void:
	_set_stage()
	_add_sky()
	for site: Array in SITES:
		await _ground_shot("%s_%s" % [prefix, site[0]], site[1], site[2], site[3], site[4], site[5])
	await _shore_shots()
	await _snow_shots()
	await _slope_shots()
	await _wet_shots()
	await _quality_shots()
	await _far_shots()
	quit(0)


# A plain engine sky, so that wet ground and puddles have something to reflect.
func _add_sky() -> void:
	var environment := _environment()
	environment.sky = Sky.new()
	environment.sky.sky_material = ProceduralSkyMaterial.new()
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY


# Turns the sky so that its zenith stands over the camera before taking the shot.
func _shoot(title: String, eye: Vector3, target: Vector3, up: Vector3) -> void:
	var environment := _environment()
	environment.sky_rotation = Basis(Quaternion(Vector3.UP, eye.normalized())).get_euler()
	await super(title, eye, target, up)


func _environment() -> Environment:
	var holder: WorldEnvironment = root.find_children("*", "WorldEnvironment", true, false)[0]
	return holder.environment


func _weather(rain: float, wetness: float, snow: float) -> void:
	_planet.set_terrain_parameter("local_rain", rain)
	_planet.set_terrain_parameter("ground_wetness", wetness)
	_planet.set_terrain_parameter("ground_snow", snow)


# The shore nearest the spawn point, where every player arrives: along the beach and out to
# sea, dry and wet, in each quality tier, and under snow.
func _shore_shots() -> void:
	var shore := _nearest_shore(_planet.spawn_transform().origin.normalized())
	var beach: Vector3 = shore[0]
	var heading: float = shore[1]
	_planet.set_viewer(beach * _planet.radius)
	await _settle()
	var feet: float = _planet.surface_radius(beach)
	var eye := beach * (feet + EYE_HEIGHT)
	var along := _ahead(beach, heading + ALONG_THE_SHORE, 9.0) * feet
	await _shoot(prefix + "_shore_to_sea", eye, _ahead(beach, heading, 9.0) * feet, beach)
	await _shoot(prefix + "_shore_along", eye, along, beach)
	var near_feet := _ahead(beach, heading + ALONG_THE_SHORE, 2.5) * feet
	await _shoot(prefix + "_shore_feet", eye, near_feet, beach)
	await _shore_weather_shots(eye, along, beach)


func _shore_weather_shots(eye: Vector3, along: Vector3, beach: Vector3) -> void:
	_weather(0.6, 1.0, 0.0)
	await _shoot(prefix + "_shore_wet", eye, along, beach)
	_weather(0.0, 0.0, 0.45)
	await _shoot(prefix + "_shore_snow", eye, along, beach)
	_weather(0.0, 0.0, 0.0)
	for quality in [0, 2]:
		_planet.set_terrain_parameter("ground_quality", quality)
		await _shoot("%s_shore_quality_%d" % [prefix, quality], eye, along, beach)
	_planet.set_terrain_parameter("ground_quality", 1)


# The direction a walk of some metres on a heading leads to.
func _ahead(from: Vector3, heading: float, metres: float) -> Vector3:
	return Frame.walk(from, Frame.basis(from, heading) * Vector3.FORWARD, metres, _planet.radius)


# A dry spot a little up the beach from the nearest water, and the heading to that water.
func _nearest_shore(from: Vector3) -> Array:
	for step in range(SHORE_HEADINGS, 200 * SHORE_HEADINGS):
		var heading := step % SHORE_HEADINGS * TAU / SHORE_HEADINGS
		var reach := step / SHORE_HEADINGS * 0.5
		var water := _ahead(from, heading, reach)
		_planet.load_detail_at(water)
		if _planet.water_radius(water) > 0.0:
			var beach := _ahead(from, heading, reach - UP_THE_BEACH)
			var forward := Frame.basis(from, heading) * Vector3.FORWARD
			return [beach, Frame.heading(beach, Frame.transport(forward, from, beach))]
	return [from, 0.0]


# One meadow, looked at from a given eye height toward a spot some metres ahead.
func _meadow_shot(title: String, eye_height: float, look_ahead: float) -> void:
	await _ground_shot("%s_%s" % [prefix, title], 48.6, 11.0, 200.0, eye_height, look_ahead)


# The same meadow as snow builds from none to a full cover.
func _snow_shots() -> void:
	for snow: float in SNOW_STEPS:
		_weather(0.0, 0.0, snow)
		await _meadow_shot("snow_%03d" % roundi(snow * 100.0), EYE_HEIGHT, 7.0)
	_weather(0.0, 0.0, 0.0)


# A steep Alpine slope from across its valley: rock is the last to whiten.
func _slope_shots() -> void:
	var slope := _steepest(Frame.direction(46.3, 9.0))
	var back := Frame.walk(slope, Frame.east(slope), 28.0, _planet.radius)
	_planet.set_viewer(back * _planet.radius)
	await _settle()
	var eye: Vector3 = back * (_planet.surface_radius(back) + 6.0)
	for snow: float in SLOPE_SNOW_STEPS:
		_weather(0.0, 0.0, snow)
		var title := "%s_slope_snow_%03d" % [prefix, roundi(snow * 100.0)]
		await _shoot(title, eye, _planet.surface_point(slope), back)
	_weather(0.0, 0.0, 0.0)


func _wet_shots() -> void:
	_weather(0.0, 0.0, 0.0)
	await _meadow_shot("dry_close", EYE_HEIGHT, 3.0)
	_weather(0.0, 0.5, 0.0)
	await _meadow_shot("damp_close", EYE_HEIGHT, 3.0)
	_weather(0.0, 1.0, 0.0)
	await _meadow_shot("wet_after_rain", EYE_HEIGHT, 7.0)
	await _meadow_shot("wet_close", EYE_HEIGHT, 3.0)
	_weather(1.0, 1.0, 0.0)
	await _meadow_shot("raining_close", EYE_HEIGHT, 3.0)
	_weather(0.0, 0.0, 0.0)


func _quality_shots() -> void:
	for quality in 3:
		_planet.set_terrain_parameter("ground_quality", quality)
		await _meadow_shot("quality_%d" % quality, EYE_HEIGHT, 4.0)
		_weather(1.0, 1.0, 0.6)
		await _meadow_shot("quality_%d_weather" % quality, EYE_HEIGHT, 4.0)
		_weather(0.0, 0.0, 0.0)
	_planet.set_terrain_parameter("ground_quality", 1)


# From orbit and from the air, with and without weather: weather reaches only round the viewer.
# The first orbit shot only settles the tiles, so that the pair after it can be compared.
func _far_shots() -> void:
	var orbit := Frame.direction(30.0, 20.0) * ORBIT
	await _shoot(prefix + "_clear_orbit", orbit, Vector3.ZERO, Vector3.UP)
	for snow: float in [0.0, 1.0]:
		_weather(snow, snow, snow)
		var tag := "%s_%s" % [prefix, "snowed" if snow > 0.0 else "clear"]
		await _shoot(tag + "_orbit", orbit, Vector3.ZERO, Vector3.UP)
	for snow: float in [0.0, 1.0]:
		_weather(0.0, snow, snow)
		await _meadow_shot("snowed_air" if snow > 0.0 else "clear_air", 60.0, 200.0)
	_weather(0.0, 0.0, 0.0)


# The steepest dry ground on a line walked north through a place.
func _steepest(near_dir: Vector3) -> Vector3:
	var best := near_dir
	var steepest := 0.0
	for i in range(-60, 61):
		var dir := Frame.walk(near_dir, Frame.north(near_dir), i * 1.0, _planet.radius)
		_planet.load_detail_at(dir)
		var lean: float = 1.0 - _planet.surface_normal(dir).dot(dir)
		if lean > steepest and _planet.water_radius(dir) == 0.0:
			steepest = lean
			best = dir
	return best
