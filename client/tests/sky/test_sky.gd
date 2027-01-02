# Checks the sky's lighting: day and night from the sun vector, bodies, and fog against height.
extends SceneTree

const SkyScript := preload("res://src/sky/sky.gd")
const Weather := preload("res://src/weather/weather.gd")
const Checks := preload("res://tests/support/checks.gd")
const RADIUS := 637.494
const EYE_HEIGHT := 1.7
const EXPECTED_CHECKS := 61
# A star bluer and wider than the Sun, and a planet too small to be a moon.
const STAR_COLOR := Color(0.96, 0.96, 1.0)
const STAR_RADIUS := 0.005350
const PLANET := {"name": "Planet", "direction": Vector3(0.0, 0.6, 0.8), "angular_radius": 0.00006,
	"color": Color(0.9, 0.8, 0.7), "phase": 1.0, "sun_side": Vector3.ZERO}
const MOON := {"name": "Moon", "direction": Vector3(0.0, 0.6, 0.8), "angular_radius": 0.0045,
	"color": Color(0.8, 0.8, 0.75), "phase": 1.0, "sun_side": Vector3.ZERO}

var _check := Checks.new()
var _sky := SkyScript.new()


func _initialize() -> void:
	root.add_child(_sky)
	_run.call_deferred()


func _run() -> void:
	_sky.forced_quality = 0
	_sky.setup(RADIUS)
	await _test_day_and_night()
	await _test_any_longitude()
	await _test_height()
	await _test_bodies()
	await _test_moon()
	await _test_star()
	await _test_tiers()
	await _test_hosted()
	_check.finish(self, "sky", EXPECTED_CHECKS)


# The sky takes up a change in its own _process, which runs after process_frame is emitted.
func _settle() -> void:
	await process_frame
	await process_frame


func _look(eye: Vector3, sun: Vector3) -> void:
	_sky.set_viewer(eye)
	_sky.sun_direction = sun.normalized()
	await _settle()


func _dome_parameter(parameter: String) -> Variant:
	var dome: MeshInstance3D = _sky.get_node("Dome")
	return (dome.material_override as ShaderMaterial).get_shader_parameter(parameter)


func _test_day_and_night() -> void:
	var eye := Vector3(0.0, 0.0, RADIUS + EYE_HEIGHT)
	var env := _sky.world_environment.environment
	await _look(eye, Vector3(0.0, 0.3, 1.0))
	var noon_energy := _sky.sun.light_energy
	var noon_ambient := env.ambient_light_energy
	_check.ok(_sky.daylight > 0.99, "full daylight under a high sun")
	_check.ok(noon_energy > 1.0 and _sky.sun.visible, "the sun lights the ground at noon")
	await _look(eye, Vector3(0.0, 0.3, -1.0))
	_check.ok(_sky.daylight < 0.01, "no daylight with the sun behind the planet")
	_check.ok(not _sky.sun.visible, "the sun is off at night")
	var fill := _sky.moonlight
	_check.ok(fill.visible and fill.light_energy > 0.05, "night has a fill light")
	_check.ok(env.ambient_light_energy < noon_ambient, "night is dimmer")
	await _look(eye, Vector3(1.0, 0.0, 0.03))
	var shining := -_sky.sun.global_basis.z
	_check.ok(_sky.sun.light_energy < noon_energy * 0.6, "a sun on the horizon is weaker")
	_check.ok(_sky.sun.light_color.b < _sky.sun.light_color.r * 0.6, "a sun on the horizon is red")
	_check.ok(shining.dot(Vector3(-1.0, 0.0, -0.03).normalized()) > 0.999,
		"the sun light shines away from the sun")


func _test_any_longitude() -> void:
	var sun := Vector3(1.0, 0.0, 0.0)
	for longitude in range(0, 360, 30):
		var turn := deg_to_rad(longitude)
		var up := Vector3(sin(turn), 0.0, cos(turn))
		await _look(up * (RADIUS + EYE_HEIGHT), sun)
		var expected := smoothstep(-0.14, 0.22, up.dot(sun))
		_check.near(_sky.daylight, expected, "daylight follows the sun at %d E" % longitude, 0.01)


func _test_height() -> void:
	var sun := Vector3(0.0, 0.3, 1.0)
	var env := _sky.world_environment.environment
	var aerial: Node3D = _sky.get_node("Aerial")
	await _look(Vector3(0.0, 0.0, RADIUS + EYE_HEIGHT), sun)
	_check.ok(env.fog_density > 0.0, "fog is the air near the ground")
	_check.ok(not aerial.visible, "no aerial pass near the ground")
	await _look(Vector3(0.0, 0.0, RADIUS * 3.0), sun)
	_check.ok(env.fog_density == 0.0, "no ground fog from orbit")
	_check.ok(aerial.visible, "the aerial pass covers the planet from orbit")
	await _look(Vector3(0.0, 0.0, -RADIUS * 3.0), sun)
	_check.ok(_sky.sun.visible and _sky.daylight > 0.99, "the sun stays on over the night side")


func _test_bodies() -> void:
	await _look(Vector3(0.0, 0.0, RADIUS + EYE_HEIGHT), Vector3(0.0, 0.3, -1.0))
	var toward: Vector3 = MOON.direction
	_sky.set_bodies([MOON])
	var sides: PackedVector3Array = _dome_parameter("body_sun_sides")
	_check.ok(sides[0].dot(-toward) > 0.999, "a full body is lit from the viewer's side")
	var new_moon := MOON.duplicate()
	new_moon.phase = 0.0
	_sky.set_bodies([new_moon])
	sides = _dome_parameter("body_sun_sides")
	_check.ok(sides[0].dot(toward) > 0.999, "a new body is lit from behind")
	var many := []
	for i in 12:
		many.append({"name": "p%d" % i, "direction": Vector3.UP, "angular_radius": 0.0001,
			"color": Color.WHITE, "phase": 0.5, "sun_side": Vector3.RIGHT})
	_sky.set_bodies(many)
	_check.same(_dome_parameter("body_count"), SkyScript.MAX_BODIES,
		"no more bodies than the shader holds")


# Only a body wide enough to be a moon lights the night; a planet is a point and adds nothing.
func _test_moon() -> void:
	var eye := Vector3(0.0, 0.0, RADIUS + EYE_HEIGHT)
	var night := Vector3(0.0, 0.3, -1.0)
	_sky.set_bodies([])
	await _look(eye, night)
	var bare_energy := _sky.moonlight.light_energy
	var bare_side := _sky.moonlight.global_basis.z
	_check.near(bare_energy, SkyScript.NIGHT_FILL * 0.55,
		"a night without a moon has the skylight alone")
	_sky.set_bodies([PLANET])
	await _settle()
	_check.same(_sky.moonlight.light_energy, bare_energy, "a planet adds no light to the night")
	_check.same(_sky.moonlight.global_basis.z, bare_side, "nor turns the skylight toward itself")
	_check.same(_dome_parameter("body_count"), 1, "though it is drawn in the sky")
	_sky.set_bodies([PLANET, MOON])
	await _settle()
	_check.ok(_sky.moonlight.light_energy > bare_energy * 1.5, "a full moon lights the night")
	_check.ok(_sky.moonlight.global_basis.z.dot(MOON.direction.normalized())
		> bare_side.dot(MOON.direction.normalized()), "from the side it stands on")
	_check.ok(SkyScript.MOON_FLOOR > 0.00015 and SkyScript.MOON_FLOOR < 0.0042,
		"the floor lies between the widest planet and the narrowest Moon")
	_sky.set_bodies([])


# The sun's disc and light take the star's own colour and size; left alone they are the Sun's.
func _test_star() -> void:
	var noon := Vector3(0.0, 0.3, 1.0)
	var ground := Vector3(0.0, 0.0, RADIUS + EYE_HEIGHT)
	var orbit := Vector3(0.0, 0.0, RADIUS * 3.0)
	_check.same(_sky.sun_color, Color(1.0, 0.96, 0.90), "the sun's colour starts as the Sun's")
	_check.same(_sky.sun_angular_radius, 0.00465, "and so does its size")
	await _look(ground, noon)
	var sun_on_ground := _sky.sun.light_color
	_check.same(_dome_parameter("sun_size"), 1.0, "the Sun's disc is drawn at its own size")
	_check.same(_dome_parameter("sun_tint"), Vector3.ONE, "and untinted")
	_check.same(_aerial_parameter("sun_tint"), Vector3.ONE, "as is its light in the air")
	_check.ok(sun_on_ground.is_equal_approx(SkyScript.SUN_STOPS[0][1]),
		"a high Sun lights the ground in its top colour")
	await _look(orbit, noon)
	_check.ok(_sky.sun.light_color.is_equal_approx(SkyScript.SUN_IN_SPACE),
		"and in space in its own")
	_sky.sun_color = STAR_COLOR
	_sky.sun_angular_radius = STAR_RADIUS
	await _settle()
	var tint := Vector3(0.96 / 1.0, 0.96 / 0.96, 1.0 / 0.90)
	_check.near(_dome_parameter("sun_size"), STAR_RADIUS / 0.00465,
		"another star's disc is drawn at its size", 1e-6)
	_check.ok((_dome_parameter("sun_tint") as Vector3).distance_to(tint) < 1e-6,
		"and tinted by its colour")
	_check.ok((_aerial_parameter("sun_tint") as Vector3).distance_to(tint) < 1e-6,
		"as is its light in the air")
	_check.ok(_sky.sun.light_color.is_equal_approx(STAR_COLOR), "in space it shines in its colour")
	await _look(ground, noon)
	var star_on_ground := _sky.sun.light_color
	_check.ok(star_on_ground.b > sun_on_ground.b * 1.1 and star_on_ground.r < sun_on_ground.r,
		"and on the ground it is bluer than the Sun")
	_sky.sun_color = SkyScript.SUN_IN_SPACE
	_sky.sun_angular_radius = SkyScript.SUN_ANGULAR_RADIUS
	await _settle()
	_check.same(_sky.sun.light_color, sun_on_ground,
		"given the Sun's again, the light is as before")


func _aerial_parameter(parameter: String) -> Variant:
	var aerial: MeshInstance3D = _sky.get_node("Aerial")
	return (aerial.material_override as ShaderMaterial).get_shader_parameter(parameter)


# A scene with its own WorldEnvironment is handed the sky's Environment instead of a second node.
func _test_hosted() -> void:
	var hosted := SkyScript.new()
	hosted.is_hosted = true
	hosted.forced_quality = 0
	root.add_child(hosted)
	hosted.setup(RADIUS)
	_check.ok(hosted.world_environment == null
		and hosted.find_children("*", "WorldEnvironment", true, false).is_empty(),
		"a hosted sky adds no WorldEnvironment")
	_check.ok(hosted.environment != null and hosted.environment.fog_enabled,
		"and offers its Environment")
	_check.ok(hosted.sun != null and hosted.moonlight != null, "with its two lights")
	_check.same(_sky.environment, _sky.world_environment.environment,
		"a sky of its own scene shows the same Environment itself")
	var weather := Weather.new()
	root.add_child(weather)
	weather.forced_quality = 0
	weather.setup(1, RADIUS)
	hosted.set_weather(weather)
	_check.same(weather.environment, hosted.environment, "the weather is told whose fog to match")
	hosted.sun_direction = Vector3(0.0, 0.3, 1.0)
	hosted.set_viewer(Vector3(0.0, 0.0, RADIUS + EYE_HEIGHT))
	await _settle()
	var shown: Environment = hosted.environment
	_check.ok(shown.fog_density > 0.0 and shown.ambient_light_energy > 0.5,
		"and the Environment is kept up to date")
	hosted.queue_free()
	weather.queue_free()


func _test_tiers() -> void:
	for tier: int in SkyScript.TIERS:
		_sky.forced_quality = tier
		await _settle()
		var plan: Dictionary = SkyScript.TIERS[tier]
		_check.same(_sky.sun.shadow_enabled, plan.shadows, "shadows follow tier %d" % tier)
		_check.same(_sky.world_environment.environment.glow_enabled, plan.shadows,
			"glow goes with shadows in tier %d" % tier)
