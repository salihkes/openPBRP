# Renders fixed views of a real map with the shader clock held still, to compare two builds.
extends SceneTree

const SkyScript := preload("res://src/sky/sky.gd")
const Weather := preload("res://src/weather/weather.gd")
const Water := preload("res://src/water/water.gd")
const Scripted := preload("res://tests/weather/scripted_weather.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const Awake := preload("res://tests/support/window.gd")
const MAP := "res://content/alps/alps.tscn"
const SIZE := Vector2i(960, 600)
const SEED := 20261226
const START := 1798286400.0
const MINUTE := 60.0
const CALM_FRAMES := 12
const WAIT_LIMIT := 6000
const SHOT_FRAMES := 30
const WEATHER_FRAMES := 120
const DRESSING_FRAMES := 1500
const TIER_NAMES := ["low", "medium", "high"]
const DETAIL_BY_QUALITY := [0.5, 1.0, 1.15]
const SHORE_HEADINGS := 24
const UP_THE_BEACH := 3.0
# Where a host scene puts the planet: turned, moved and 0.564711 units to the metre.
const HOST_TURN := Vector3(0.3, 1.0, 0.2)
const HOST_ANGLE := 1.1
const HOST_UNIT := 0.564711
const HOST_CENTRE := Vector3(0.0, -722.8, 0.0)

var _stage := Node3D.new()
var _planet: Node3D
var _sky := SkyScript.new()
var _weather := Weather.new()
var _water := Water.new()
var _camera := Camera3D.new()
var _sun := Vector3.UP
var _clock := START
var _unit := 1.0
var _out := ""
var _only := ""


# Run with a window and --fixed-fps 60. After "--": out=<folder> for the pictures,
# place=host to stand the planet where a host scene would, only=<start of a shot's name>.
func _initialize() -> void:
	for word: String in OS.get_cmdline_user_args():
		if word.begins_with("out="):
			_out = word.trim_prefix("out=")
		elif word.begins_with("only="):
			_only = word.trim_prefix("only=")
		elif word == "place=host":
			_unit = HOST_UNIT
			_stage.transform = Transform3D(
				Basis(HOST_TURN.normalized(), HOST_ANGLE).scaled(Vector3.ONE * HOST_UNIT),
				HOST_CENTRE)
	if _out == "":
		push_error("name a folder: -- out=<folder>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	Awake.stay_awake(self)
	root.size = SIZE
	root.add_child(_stage)
	_planet = (load(MAP) as PackedScene).instantiate()
	_stage.add_child(_planet)
	_run.call_deferred()


func _run() -> void:
	Engine.time_scale = 0.0
	_look_from(_planet.spawn_transform().origin + _planet.spawn_transform().basis.y * 1.6,
		_planet.spawn_transform().basis)
	_planet.set_viewer(_camera.position)
	while not _planet.is_surface_ready():
		await process_frame
	for module: Node in [_weather, _sky, _water, _camera]:
		_stage.add_child(module)
	_camera.fov = 70.0
	_camera.make_current()
	_weather.setup(SEED, _planet.radius)
	_weather.set_ground(_planet)
	_weather.set_viewer(_camera)
	_sky.setup(_planet.radius, _planet.tall_peaks)
	_sky.set_weather(_weather)
	_water.setup(_planet)
	_water.set_weather(_weather)
	_water.set_viewer(_camera)
	process_frame.connect(_advance)
	var spawn: Transform3D = _planet.spawn_transform()
	var here := spawn.origin.normalized()
	_sun = _direction(here, 38.0, 160.0)
	_fair_weather()
	for tier in TIER_NAMES.size():
		_set_quality(tier)
		_stand(here, 1.6, rad_to_deg(Frame.heading(here, -spawn.basis.z)), -4.0)
		await _shoot("ground_spawn_" + TIER_NAMES[tier])
	_set_quality(1)
	_stand(_ahead(here, 40.0, 320.0), 1.6, 200.0, -6.0)
	await _shoot("ground_walk")
	# Open country away from the town: the ground and what grows on it from walking height.
	_stand(_ahead(here, 500.0, 75.0), 1.6, 75.0, -7.0)
	await _shoot("ground_field")
	_stand(_ahead(here, 900.0, 310.0), 1.6, 130.0, -5.0)
	await _shoot("ground_slope")
	_stand(here, 120.0, 75.0, -28.0)
	await _shoot("ground_above")
	_stand(here, 0.16 * _planet.radius, 310.0, -24.0)
	await _shoot("ground_high")
	await _shore_shots(here)
	await _weather_shots(here, spawn)
	quit(0)


# What the world does each frame for the planet and the modules around it.
func _advance() -> void:
	_planet.set_viewer(_camera.position)
	_sky.sun_direction = _sun
	_sky.set_viewer(_camera.global_position)
	_weather.sun_direction = _sun
	_weather.advance(_clock)
	_water.advance(_clock, _sun)
	var here: Dictionary = _weather.here
	if here.has("wetness"):
		_planet.set_terrain_parameter(&"local_rain", here["rain"])
		_planet.set_terrain_parameter(&"ground_wetness", here["wetness"])
		_planet.set_terrain_parameter(&"ground_snow", here["snow_cover"])


func _set_quality(tier: int) -> void:
	_sky.forced_quality = tier
	_weather.forced_quality = tier
	_water.forced_quality = tier
	_planet.detail = DETAIL_BY_QUALITY[tier]
	_planet.set_terrain_parameter(&"ground_quality", tier)


func _fair_weather() -> void:
	var fair := Scripted.new()
	fair.add(INF, Vector4(0.0, 0.0, 14.0, 0.1))
	_weather.use_field(fair)


# The nearest water to a place, from the beach and from a little way under its surface.
func _shore_shots(from: Vector3) -> void:
	for step in range(SHORE_HEADINGS, 400 * SHORE_HEADINGS):
		var heading := step % SHORE_HEADINGS * 360.0 / SHORE_HEADINGS
		var reach := step / SHORE_HEADINGS * 2.0
		var water := _ahead(from, reach, heading)
		_planet.load_detail_at(water)
		if _planet.water_radius(water) <= 0.0:
			continue
		var beach := _ahead(from, reach - UP_THE_BEACH, heading)
		_stand(beach, 1.6, heading, -8.0)
		await _shoot("water_shore")
		var deep := _ahead(from, reach + 12.0, heading)
		_planet.load_detail_at(deep)
		if _planet.water_radius(deep) > 0.0:
			_stand(deep, 0.0, heading, 10.0)
			var level: float = _planet.water_radius(deep)
			var bed: float = _planet.surface_radius(deep)
			_look_from(deep * maxf(bed + 0.5, level - 1.2), _camera.basis)
			await _shoot("water_under")
		return
	push_error("no water found near the spawn point")


# Rain on the ground and on what stands on it, then snow lying.
func _weather_shots(here: Vector3, spawn: Transform3D) -> void:
	var spells := Scripted.new()
	spells.add(START + 6.0 * MINUTE, Vector4(0.8, 0.0, 10.0, 0.9))
	spells.add(START + 20.0 * MINUTE, Vector4(0.0, 0.8, -5.0, 0.9), {"blizzard": 0.5, "wind": 9.0})
	_weather.use_field(spells)
	for moment: Array in [[5.0, "weather_rain"], [18.0, "weather_snow"]]:
		_clock = START + moment[0] * MINUTE
		_stand(here, 1.6, rad_to_deg(Frame.heading(here, -spawn.basis.z)), -10.0)
		_weather.settle_ground()
		await _frames(WEATHER_FRAMES)
		# The town's buildings take the overlay one a frame.
		for i in DRESSING_FRAMES:
			await process_frame
		await _shoot(moment[1] + "_town")
		_stand(_ahead(here, 500.0, 75.0), 1.6, 75.0, -12.0)
		_weather.settle_ground()
		await _frames(WEATHER_FRAMES)
		await _shoot(moment[1] + "_field")


func _stand(place: Vector3, height: float, heading: float, pitch: float) -> void:
	var up := place.normalized()
	_planet.load_detail_at(up)
	var feet: float = maxf(_planet.surface_radius(up), _planet.water_radius(up))
	_look_from(up * (feet + height), Basis.looking_at(_direction(up, pitch, heading), up))


# Puts the camera at a position and facing given in the planet's own frame.
func _look_from(at: Vector3, facing: Basis) -> void:
	var altitude: float = at.length() - _planet.radius
	_camera.near = clampf(altitude * 0.02, 0.05, 40.0) * _unit
	_camera.far = 20000.0 * _unit
	_camera.transform = Transform3D(facing, at)
	if _camera.is_inside_tree():
		_camera.global_basis = _camera.global_basis.orthonormalized()


# The direction at an elevation and azimuth (clockwise from north), in degrees, over a place.
func _direction(up: Vector3, elevation: float, azimuth: float) -> Vector3:
	var turn := deg_to_rad(azimuth)
	var level := Frame.north(up) * cos(turn) + Frame.east(up) * sin(turn)
	return (level * cos(deg_to_rad(elevation)) + up * sin(deg_to_rad(elevation))).normalized()


# The direction a walk of some metres on a heading in degrees leads to.
func _ahead(from: Vector3, metres: float, heading: float) -> Vector3:
	return Frame.walk(from, _direction(from, 0.0, heading), metres, _planet.radius)


func _is_calm() -> bool:
	if not _planet.is_surface_ready() or not _planet.get_node("Tiles").is_idle():
		return false
	for part: String in ["Nature", "Districts", "Placements"]:
		var node := _planet.get_node_or_null(part)
		if node != null and node.has_method("is_settled") and not node.is_settled():
			return false
	return true


# Waits with the shader clock stopped until nothing more is streaming in.
func _settle() -> void:
	var calm := 0
	for i in WAIT_LIMIT:
		await process_frame
		calm = calm + 1 if _is_calm() else 0
		if calm >= CALM_FRAMES:
			return
	print("still streaming after %d frames" % WAIT_LIMIT)


# Lets the scene run for a fixed number of frames; the shader clock moves only meanwhile.
func _frames(count: int) -> void:
	Engine.time_scale = 1.0
	for i in count:
		await process_frame
	Engine.time_scale = 0.0


func _shoot(title: String) -> void:
	if not title.begins_with(_only):
		return
	await _settle()
	await _frames(SHOT_FRAMES)
	await _settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(title + ".png"))
	print("saved ", title, " patches=", _planet.get_node("Terrain").patch_count())
