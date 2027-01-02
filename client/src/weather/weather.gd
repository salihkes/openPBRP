# The planet's weather in its own frame: the same for every client from a seed and the clock.
extends Node3D

const Quality := preload("res://src/sky/quality.gd")
const SkyScript := preload("res://src/sky/sky.gd")
const Place := preload("res://src/sky/place.gd")
const WeatherField := preload("res://src/weather/weather_field.gd")
const Precipitation := preload("res://src/weather/precipitation.gd")
const Thunder := preload("res://src/weather/thunder.gd")
const Ambience := preload("res://src/weather/ambience.gd")
const GroundMoisture := preload("res://src/weather/ground_moisture.gd")
const SurfaceOverlay := preload("res://src/weather/surface_overlay.gd")
const Shelter := preload("res://src/weather/shelter.gd")
const WebFrame := preload("res://src/sky/web_frame.gd")
const WebSurface := preload("res://src/sky/web_surface.gd")
const FIELD_SHADER := preload("res://src/weather/weather_field.gdshader")
const FIELD_SIZE := Vector2i(256, 128)
const FIELD_INTERVAL := 2.0
const SUN_ON_DROPS := Vector3(1.3, 1.24, 1.14)
# Steps of the ground's history worked out in one frame while catching up.
const GROUND_STEPS_PER_FRAME := 24
# How fast the ground shown moves to a new place's state, per second.
const GROUND_EASE_RATE := 1.2

var forced_quality := Quality.UNFORCED
# The weather where the viewer stands: sample()'s keys, plus wetness (the water film on the
# ground) and snow_cover (the snow lying), each 0 to 1. Empty until there is a viewer.
var here := {}
# 0 where the viewer stands under open sky to 1 under a roof.
var shelter := 0.0
# Lightning for the cloud shader: xyz in planet radii, w brightness.
var flash := Vector4.ZERO
# Unit vector to the sun in the planet's frame; whoever owns the weather sets it before advance().
var sun_direction := Vector3.UP
# Seconds in which the sun comes round to the same place in the sky. The sun of any other
# moment is the sun now, carried round the polar axis at this rate.
var solar_day_seconds := 86400.0
# The star's colour over the Sun's, for the light on falling drops; a sky given this weather
# keeps it up to date.
var sun_tint := Vector3.ONE
# The physics layers of what keeps the weather off whatever is beneath it.
var world_layers := 1: set = _set_world_layers
# The Environment whose fog lies over the scene, when it is not the one the scene's world has:
# a sky that is hosted gives its own here.
var environment: Environment: set = _set_environment

var _field: WeatherField
var _viewer: Node3D
var _clock := 0.0
var _field_tick := -INF
var _tier := Quality.UNFORCED
var _chart := SubViewport.new()
var _chart_material := ShaderMaterial.new()
var _precipitation := Precipitation.new()
var _thunder := Thunder.new()
var _ambience := Ambience.new()
var _overlay := SurfaceOverlay.new()
var _roof := Shelter.new()
var _ground: GroundMoisture
var _ground_shown := Vector2.ZERO
var _is_ground_known := false
# The planet, until its ground has the row that web_frame.gd publishes.
var _planet: Node3D
var _is_ground_told := true


func _ready() -> void:
	Quality.watch(self, _apply_tier)


func setup(weather_seed: int, planet_radius: float) -> void:
	use_field(WeatherField.new(weather_seed, planet_radius))
	if _chart.get_parent() == null:
		_build_chart()
		_adopt(_precipitation, "Precipitation")
		_adopt(_thunder, "Thunder")
		_adopt(_ambience, "Ambience")
		_adopt(_overlay, "Overlay")
		_adopt(_roof, "Shelter")
		_thunder.setup(planet_radius)
		_ambience.setup()
	_apply_tier()


# Takes the weather from another field, such as a scripted one, in place of the seeded waves.
func use_field(field: WeatherField) -> void:
	_field = field
	_ground = GroundMoisture.new(field)
	settle_ground()


# Shows the ground's true state at once instead of easing to it, as after a jump of the clock.
func settle_ground() -> void:
	_is_ground_known = false


# cover, mass, rain, snow, fog, storm, thunder and blizzard are 0 to 1, temperature in Celsius,
# wind and gust in m/s. The sun is as of the last advance().
func sample(direction: Vector3, clock: float) -> Dictionary:
	return _field.sample(direction, clock)


# The node the weather is felt and seen from, wherever it is in the scene.
func set_viewer(node: Node3D) -> void:
	_viewer = node


# The planet node, so rain stops at its ground, splashes lie on it, and snow and water lie on
# what is placed on it.
func set_ground(planet: Node3D) -> void:
	_planet = planet
	_is_ground_told = WebFrame.tell_ground(planet)
	# What stands on the planet from the start; what is placed later is dressed as it arrives.
	WebSurface.dress(planet)
	_precipitation.set_ground(planet)
	_overlay.set_ground(planet)
	_precipitation.set_roofs(_overlay.roofs)


func advance(clock: float) -> void:
	_clock = clock
	if not _is_ground_told and is_instance_valid(_planet):
		_is_ground_told = WebFrame.tell_ground(_planet)
	_field.set_sun(sun_direction, clock, solar_day_seconds)
	_ground.solar_day_seconds = solar_day_seconds
	if Quality.tier(self, forced_quality) != _tier:
		_apply_tier()
	_refresh_chart(clock)
	if not is_instance_valid(_viewer):
		return
	# Everything from here on is worked out in the planet's frame.
	var eye := Place.frame(self).affine_inverse() * _viewer.global_position
	var delta := get_process_delta_time()
	here = _field.sample(eye, clock)
	_follow_ground(eye, clock, delta)
	_roof.update(delta, eye)
	shelter = _roof.cover
	var light := _light_on_drops(eye.normalized())
	_precipitation.update(delta, eye, here, light, shelter)
	_thunder.update(delta, clock, eye, here, light.daylight)
	_ambience.update(delta, here, shelter)
	_overlay.update(eye, clock, here, _tier)
	flash = _thunder.flash


# True once wetness and snow_cover hold the ground's real state for where the viewer stands.
func is_ground_known() -> bool:
	return _is_ground_known


# Adds wetness and snow_cover to here. Their history is caught up over a few frames after
# arriving somewhere; until then they hold what was last shown.
func _follow_ground(eye: Vector3, clock: float, delta: float) -> void:
	if _ground.follow(eye, clock, sun_direction, GROUND_STEPS_PER_FRAME):
		var ease := 1.0 - exp(-delta * GROUND_EASE_RATE) if _is_ground_known else 1.0
		_ground_shown = _ground_shown.lerp(_ground.state, ease)
		_is_ground_known = true
	here["wetness"] = _ground_shown.x
	here["snow_cover"] = _ground_shown.y


# Longitude-latitude chart for the cloud shader: red cover, green condensed water, blue
# precipitation, alpha storm strength. Longitude 0 is at the centre, north at the top.
func field_texture() -> Texture2D:
	return _chart.get_texture()


# How far the cloud banks have turned about the polar axis, in radians.
func cloud_phase() -> float:
	return _field.cloud_phase(_clock)


func _adopt(child: Node, title: String) -> void:
	child.name = title
	add_child(child)


func _build_chart() -> void:
	_chart.name = "Chart"
	_chart.size = FIELD_SIZE
	_chart.disable_3d = true
	_chart.transparent_bg = true
	_chart.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var rect := ColorRect.new()
	rect.size = FIELD_SIZE
	_chart_material.shader = FIELD_SHADER
	_chart_material.set_shader_parameter("climate", WeatherField.CLIMATE)
	rect.material = _chart_material
	_chart.add_child(rect)
	add_child(_chart)


func _apply_tier() -> void:
	if _field == null:
		return
	_tier = Quality.tier(self, forced_quality)
	_precipitation.rebuild(_tier)


# Redraws the chart once per interval of the shared clock, so every client draws the same one.
func _refresh_chart(clock: float) -> void:
	var tick := floorf(clock / FIELD_INTERVAL) * FIELD_INTERVAL
	if tick == _field_tick:
		return
	_field_tick = tick
	_chart_material.set_shader_parameter("modes", _field.modes(tick))
	_chart.render_target_update_mode = SubViewport.UPDATE_ONCE


func _set_world_layers(layers: int) -> void:
	world_layers = layers
	_roof.world_layers = layers
	_overlay.world_layers = layers


func _set_environment(air: Environment) -> void:
	environment = air
	_overlay.environment = air


func _light_on_drops(up: Vector3) -> Dictionary:
	var sun := sun_direction
	var elevation := up.dot(sun)
	var daylight := smoothstep(-0.10, 0.25, elevation)
	var cover: float = here.cover
	var risen := smoothstep(SkyScript.SUNRISE_SINE, 0.036, elevation) * (1.0 - 0.8 * cover)
	return {"daylight": daylight, "sky_light": lerpf(0.022, 0.37, daylight),
		"sun_light": SUN_ON_DROPS * risen * sun_tint, "sun_direction": sun}
