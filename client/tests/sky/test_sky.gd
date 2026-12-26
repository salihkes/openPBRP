# Checks the sky's lighting: day and night from the sun vector, bodies, and fog against height.
extends SceneTree

const SkyScript := preload("res://src/sky/sky.gd")
const Checks := preload("res://tests/support/checks.gd")
const RADIUS := 637.494
const EYE_HEIGHT := 1.7
const EXPECTED_CHECKS := 35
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
	await _test_tiers()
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


func _test_tiers() -> void:
	for tier: int in SkyScript.TIERS:
		_sky.forced_quality = tier
		await _settle()
		var plan: Dictionary = SkyScript.TIERS[tier]
		_check.same(_sky.sun.shadow_enabled, plan.shadows, "shadows follow tier %d" % tier)
		_check.same(_sky.world_environment.environment.glow_enabled, plan.shadows,
			"glow goes with shadows in tier %d" % tier)
