# Renders fixed views of sky, weather, water and ground, to compare two builds or renderers.
extends SceneTree

const Rig := preload("res://tests/sky/rig.gd")
const Town := preload("res://tests/weather/stand_in_town.gd")
const Scripted := preload("res://tests/weather/scripted_weather.gd")
const EarthWeather := preload("res://tests/weather/earth_weather.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const Awake := preload("res://tests/support/window.gd")
const SIZE := Vector2i(960, 600)
const PLACE := Vector2(38.0, 27.0)
const COLD_PLACE := Vector2(78.0, 100.0)
const WARM_PLACE := Vector2(4.0, 27.0)
const ORBIT_RADII := 3.4
const PEAKS_RADII := 1.2
const SHOT_FRAMES := 30
const WARM_UP_FRAMES := 8
const GROUND_FRAMES := 100
const STRIKE_WAIT_FRAMES := 6000
const STRIKE_CLOCK_STEP := 0.05
const START := 1798286400.0
const MINUTE := 60.0
const SEARCH_REACH := 45.0
const SEARCH_STEP := 3.0
const LOOK_AHEAD := 9.0
const BEACH_RISE := Vector2(0.25, 0.9)
const DEEP_ENOUGH := 1.0
const NO_HEADING := -1.0
# Where a host scene puts the planet: turned, moved and 0.564711 units to the metre.
const HOST_TURN := Vector3(0.3, 1.0, 0.2)
const HOST_ANGLE := 1.1
const HOST_UNIT := 0.564711
const HOST_CENTRE := Vector3(0.0, -722.8, 0.0)

var _rig := Rig.new()
var _town := Town.new()
var _site := Vector3.BACK
var _out := ""
var _only := ""
var _place := Transform3D.IDENTITY


# Run with a window and --fixed-fps 60. After "--": out=<folder> for the pictures,
# place=host to stand the planet where a host scene would, only=<start of a shot's name>.
func _initialize() -> void:
	for word: String in OS.get_cmdline_user_args():
		if word.begins_with("out="):
			_out = word.trim_prefix("out=")
		elif word.begins_with("only="):
			_only = word.trim_prefix("only=")
		elif word == "place=host":
			_place = Transform3D(
				Basis(HOST_TURN.normalized(), HOST_ANGLE).scaled(Vector3.ONE * HOST_UNIT),
				HOST_CENTRE)
	if _out == "":
		push_error("name a folder: -- out=<folder>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	Awake.stay_awake(self)
	root.size = SIZE
	_rig.transform = _place
	_rig.planet.focus = Frame.direction(PLACE.x, PLACE.y)
	_site = _dry_site()
	_town.build(_rig.planet, _site)
	root.add_child(_rig)
	_run.call_deferred()


func _run() -> void:
	Engine.time_scale = 0.0
	for i in WARM_UP_FRAMES:
		await process_frame
	# The weather of each moment is found and drawn under Earth's own sun of that moment.
	_rig.weather.use_field(EarthWeather.new(Rig.SEED, _rig.planet.radius))
	var here := Frame.direction(PLACE.x, PLACE.y)
	_stand(here, Rig.EYE_HEIGHT, 200.0, 18.0)
	var fair := _rig.find_clock(func(wx: Dictionary) -> bool:
		return wx.cover > 0.3 and wx.cover < 0.45 and wx.fog < 0.05)
	var rainy := _rig.find_clock(func(wx: Dictionary) -> bool: return wx.rain > 0.6)
	_stand(Frame.direction(COLD_PLACE.x, COLD_PLACE.y), Rig.EYE_HEIGHT, 200.0, 8.0)
	var snowy := _rig.find_clock(func(wx: Dictionary) -> bool:
		return wx.snow > 0.45 and wx.blizzard > 0.2)
	_stand(Frame.direction(WARM_PLACE.x, WARM_PLACE.y), Rig.EYE_HEIGHT, 200.0, 8.0)
	var stormy := _rig.find_clock(func(wx: Dictionary) -> bool: return wx.thunder > 0.5)
	var shore := _find_shore()
	for tier: int in Rig.TIER_NAMES:
		var tag: String = Rig.TIER_NAMES[tier]
		_rig.set_quality(tier)
		await _sky_shots(here, fair, tag)
		await _weather_shots(rainy, snowy, stormy, tag)
		await _water_shots(shore, fair, rainy, tag)
		await _ground_shots(tag)
	quit(0)


func _sky_shots(here: Vector3, fair: float, tag: String) -> void:
	_rig.clock = fair
	_stand(here, Rig.EYE_HEIGHT, 200.0, 18.0)
	_rig.place_sun(55.0, 170.0)
	_rig.sky.set_bodies([])
	await _shoot("sky_noon_" + tag)
	_stand(here, Rig.EYE_HEIGHT, 265.0, 12.0)
	_rig.place_sun(1.5, 270.0)
	await _shoot("sky_sunset_" + tag)
	_stand(here, Rig.EYE_HEIGHT, 150.0, 28.0)
	_rig.place_sun(-32.0, 320.0)
	_rig.sky.set_bodies(_night_bodies())
	await _shoot("sky_night_" + tag)
	_rig.place_sun(48.0, 150.0)
	_orbit(here, ORBIT_RADII)
	await _shoot("sky_orbit_" + tag)
	# A map with mountains ends each column of air at the slope it meets.
	_rig.sky.setup(_rig.planet.radius, true)
	_orbit(here, PEAKS_RADII)
	await _shoot("sky_peaks_" + tag)
	_rig.sky.setup(_rig.planet.radius, false)


func _weather_shots(rainy: float, snowy: float, stormy: float, tag: String) -> void:
	_stand(Frame.direction(PLACE.x, PLACE.y), Rig.EYE_HEIGHT, 200.0, 8.0)
	_rig.place_sun(40.0, 150.0)
	_rig.clock = rainy
	await _shoot("weather_rain_" + tag)
	_stand(Frame.direction(WARM_PLACE.x, WARM_PLACE.y), Rig.EYE_HEIGHT, 200.0, 8.0)
	_rig.place_sun(-20.0, 150.0)
	await _strike(stormy, "weather_thunder_" + tag)
	_stand(Frame.direction(COLD_PLACE.x, COLD_PLACE.y), Rig.EYE_HEIGHT, 200.0, 8.0)
	_rig.place_sun(12.0, 150.0)
	_rig.clock = snowy
	await _shoot("weather_snow_" + tag)


func _water_shots(shore: Dictionary, fair: float, rainy: float, tag: String) -> void:
	var beach: Vector3 = shore.beach
	var heading: float = shore.heading
	_rig.clock = fair
	_stand(beach, Rig.EYE_HEIGHT, heading, -9.0)
	_rig.place_sun(32.0, heading + 25.0)
	await _frames(4)
	_rig.water.add_wake(_rig.to_global(shore.water * _rig.planet.sea_radius), 1.0)
	await _shoot("water_shore_" + tag)
	_rig.place_sun(3.0, heading - 10.0)
	await _shoot("water_sunset_" + tag)
	_rig.place_sun(32.0, heading + 25.0)
	_rig.clock = rainy
	await _shoot("water_rain_" + tag)
	_rig.clock = fair
	var deep: Vector3 = shore.deep
	var bed: float = _rig.planet.surface_radius(deep)
	_stand(deep, 0.0, heading, 14.0)
	_look_from(deep * maxf(bed + 0.8, _rig.planet.sea_radius - 1.6), _rig.camera.basis)
	await _shoot("water_under_" + tag)


# Snow building up, thawing to wet ground, rain, and the view from under a roof, in a town.
func _ground_shots(tag: String) -> void:
	var scripted := Scripted.new()
	scripted.add(START, Vector4(0.0, 0.0, -5.0, 0.5))
	scripted.add(START + 8.0 * MINUTE, Vector4(0.0, 0.8, -5.0, 0.9),
			{"blizzard": 0.6, "wind": 10.0})
	scripted.add(START + 20.0 * MINUTE, Vector4(0.0, 0.0, 9.0, 0.05))
	scripted.add(START + 26.0 * MINUTE, Vector4(0.8, 0.0, 10.0, 0.9))
	_rig.weather.use_field(scripted)
	_look(Vector2(15.0, -8.0), 7.0, 318.0, -17.0)
	_rig.place_sun(34.0, 200.0)
	for moment: Array in [[8.0, "ground_snow_"], [14.5, "ground_thaw_"], [23.0, "ground_rain_"]]:
		_rig.clock = START + moment[0] * MINUTE
		_rig.weather.settle_ground()
		await _frames(GROUND_FRAMES)
		_dress_ground()
		await _shoot(moment[1] + tag)
	_look(Vector2(0.0, 1.5), 1.7, 355.0, 2.0)
	await _frames(GROUND_FRAMES)
	await _shoot("ground_roof_" + tag)
	print("under the roof: shelter %.3f" % _rig.weather.shelter)
	_rig.weather.use_field(EarthWeather.new(Rig.SEED, _rig.planet.radius))


# The ground shader belongs to the planet module; here the overlay the town wears stands in.
func _dress_ground() -> void:
	for mesh: Node in _rig.planet.get_children():
		if mesh is MeshInstance3D:
			mesh.material_overlay = _town.overlay()


# Runs the clock on from a stormy moment until lightning strikes, then turns to face it.
func _strike(from: float, title: String) -> void:
	_rig.clock = from
	var here := _rig.up
	Engine.time_scale = 1.0
	for i in STRIKE_WAIT_FRAMES:
		_rig.clock += STRIKE_CLOCK_STEP
		await process_frame
		if _rig.weather.flash.w <= 0.0:
			continue
		var bolt: Node3D = _rig.weather.find_child("Bolt", true, false)
		var away := _rig.to_local(bolt.global_position) - here * _rig.planet.radius
		_stand(here, Rig.EYE_HEIGHT, rad_to_deg(Frame.heading(here, away)), 16.0)
		await _shoot(title, 2)
		return
	Engine.time_scale = 0.0
	push_error("no lightning struck in the time allowed")


func _night_bodies() -> Array:
	return [
		{"name": "Moon", "direction": _rig.local_direction(34.0, 160.0),
			"angular_radius": deg_to_rad(0.26) * 4.0, "color": Color(0.82, 0.80, 0.74),
			"phase": 0.7, "sun_side": Vector3.ZERO},
		{"name": "Venus", "direction": _rig.local_direction(22.0, 128.0),
			"angular_radius": 0.00005, "color": Color(1.0, 0.96, 0.84), "phase": 0.6,
			"sun_side": Vector3.ZERO},
	]


# Stands the camera at a place of the planet, looking along a heading and pitch in degrees.
func _stand(place: Vector3, height: float, heading: float, pitch: float) -> void:
	_rig.up = place.normalized()
	var at := _rig.up * (_rig.planet.surface_radius(_rig.up) + height)
	_look_from(at, Basis.looking_at(_rig.local_direction(pitch, heading), _rig.up))


func _orbit(place: Vector3, radii: float) -> void:
	_look_from(place.normalized() * _rig.planet.radius * radii,
		Basis.looking_at(-place, Vector3.UP))


func _look(at: Vector2, height: float, heading: float, pitch: float) -> void:
	_stand(Rig.offset(_site, _rig.planet.radius, at), height, heading, pitch)


# Puts the camera at a position and facing given in the planet's own frame.
func _look_from(at: Vector3, facing: Basis) -> void:
	_rig.camera.transform = Transform3D(facing, at)
	_rig.camera.global_basis = _rig.camera.global_basis.orthonormalized()
	_rig.sky.set_viewer(_rig.camera.global_position)


# Lets the scene run for a fixed number of frames; the shader clock moves only meanwhile.
func _frames(count: int) -> void:
	Engine.time_scale = 1.0
	for i in count:
		await process_frame
	Engine.time_scale = 0.0


func _shoot(title: String, frames := SHOT_FRAMES) -> void:
	if not title.begins_with(_only):
		return
	var drawn := Engine.get_frames_drawn()
	await _frames(frames)
	if Engine.get_frames_drawn() - drawn < frames:
		print("%s: only %d of %d frames were drawn" % [
				title, Engine.get_frames_drawn() - drawn, frames])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(title + ".png"))
	print("saved ", title)


# The highest ground near the focus, so the town stands clear of the sea.
func _dry_site() -> Vector3:
	var planet := _rig.planet
	var best := planet.focus
	for here: Vector3 in _rig.nearby(40.0, 4.0):
		if planet.surface_radius(here) > planet.surface_radius(best):
			best = here
	return best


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
	return Rig.offset(from, _rig.planet.radius, Vector2(sin(turn), cos(turn)) * LOOK_AHEAD)
