# Test rig: a planet with sky, weather, water and a camera, set in the scene by its transform.
extends Node3D

const Planet := preload("res://tests/water/stand_in_planet.gd")
const SkyScript := preload("res://src/sky/sky.gd")
const Weather := preload("res://src/weather/weather.gd")
const Water := preload("res://src/water/water.gd")
const Quality := preload("res://src/sky/quality.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const Place := preload("res://src/sky/place.gd")
const NEAR := 0.05
const FAR := 20000.0
const TIER_NAMES := {Quality.LOW: "low", Quality.MEDIUM: "medium", Quality.HIGH: "high"}
const SEED := 20261226
const SEARCH_START := 1798243200.0
const SEARCH_STEP := 240.0
const SEARCH_LIMIT := 4000
const OUTPUT := "res://../output/sky/"
const EYE_HEIGHT := 1.7

var planet := Planet.new()
var sky := SkyScript.new()
var weather := Weather.new()
var water := Water.new()
var camera := Camera3D.new()
var up := Vector3.BACK
var clock := SEARCH_START


func _ready() -> void:
	add_child(planet)
	add_child(sky)
	add_child(weather)
	add_child(water)
	add_child(camera)
	var unit := Place.unit(Place.frame(self))
	camera.near = NEAR * unit
	camera.far = FAR * unit
	camera.fov = 70.0
	camera.make_current()
	sky.setup(planet.radius)
	weather.setup(SEED, planet.radius)
	weather.set_viewer(camera)
	weather.set_ground(planet)
	sky.set_weather(weather)
	water.setup(planet)
	water.set_viewer(camera)
	water.set_weather(weather)


func _process(_delta: float) -> void:
	weather.sun_direction = sky.sun_direction
	weather.advance(clock)
	water.advance(clock, sky.sun_direction)


func set_quality(tier: int) -> void:
	sky.forced_quality = tier
	weather.forced_quality = tier
	water.forced_quality = tier


# The first moment after the search start when the weather where the camera stands suits.
func find_clock(suits: Callable) -> float:
	for i in SEARCH_LIMIT:
		var moment := SEARCH_START + i * SEARCH_STEP
		if suits.call(weather.sample(up, moment)):
			return moment
	push_error("no such weather in the searched span")
	return SEARCH_START


# The direction of the spot some metres east (x) and north (y) of another, along the ground.
static func offset(from: Vector3, radius: float, metres: Vector2) -> Vector3:
	return (from * radius + Frame.east(from) * metres.x + Frame.north(from) * metres.y).normalized()


# Every spot of a square grid around the planet's focus, reach metres each way.
func nearby(reach: float, spacing: float) -> Array[Vector3]:
	var places: Array[Vector3] = []
	var steps := int(reach / spacing)
	for x in range(-steps, steps + 1):
		for z in range(-steps, steps + 1):
			places.append(offset(planet.focus, planet.radius, Vector2(x, z) * spacing))
	return places


# Stands the camera at a place, looking along a heading (clockwise from north) and pitch.
func stand(place: Vector3, height: float, heading: float, pitch: float) -> void:
	up = place.normalized()
	look_from(up * (planet.surface_radius(up) + height),
		Basis.looking_at(local_direction(pitch, heading), up))


# Hangs the camera over a place at some planet radii from the centre, looking straight down.
func orbit(place: Vector3, radii: float) -> void:
	look_from(place.normalized() * planet.radius * radii, Basis.looking_at(-place, Vector3.UP))


# Puts the camera at a position and facing given in the planet's frame.
func look_from(at: Vector3, facing: Basis) -> void:
	camera.transform = Transform3D(facing, at)
	# A camera has no size of its own, whatever the scene's units are.
	camera.global_basis = camera.global_basis.orthonormalized()
	sky.set_viewer(camera.global_position)


# Puts the sun at an elevation and azimuth as seen from where the camera stands.
func place_sun(elevation: float, azimuth: float) -> void:
	sky.sun_direction = local_direction(elevation, azimuth)


# The direction, in the planet's frame, at an elevation and azimuth (clockwise from north), in
# degrees.
func local_direction(elevation: float, azimuth: float) -> Vector3:
	var turn := deg_to_rad(azimuth)
	var level := Frame.north(up) * cos(turn) + Frame.east(up) * sin(turn)
	return (level * cos(deg_to_rad(elevation)) + up * sin(deg_to_rad(elevation))).normalized()


# Waits until the window has really drawn this many frames; a hidden window draws none.
func settle(frames: int) -> void:
	if _is_headless():
		for i in frames:
			await get_tree().process_frame
		return
	var target := Engine.get_frames_drawn() + frames
	while Engine.get_frames_drawn() < target:
		await get_tree().process_frame


func snapshot(file: String) -> void:
	if _is_headless():
		print("no picture for ", file)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var image := get_viewport().get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path(OUTPUT + file))
	print("saved ", file)


# A headless run draws nothing: it can walk a render script but not take its pictures.
static func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"
