# Flies a free camera round the Earth map with a plain light and stand-in water; needs no server.
extends Node3D

const Frame := preload("res://src/planet/surface_frame.gd")
const StandInWater := preload("res://tests/planet/stand_in_water.gd")
const EARTH := "res://content/earth/earth.tscn"
const EYE_HEIGHT := 1.6
const SLOWEST := 4.0
const TURN_SPEED := 0.004
const HELP := "Right mouse: look   WASD: fly   Q/E: down/up   Shift: faster   G: walk   R: spawn"
const WEATHER_HELP := "Z/X: less/more snow   C/V: drier/wetter   B: rain on/off   1 2 3: quality"
const STATUS := "%s\n%s\nlatitude %.3f  longitude %.3f  %.1f m above the ground  " \
	+ "%d patches  %d fps%s\n%s"
const WEATHER_STEP := 0.1

var _planet: Node3D
var _camera := Camera3D.new()
var _label := Label.new()
var _at := Vector3.ZERO
var _forward := Vector3.ZERO
var _pitch := -0.2
var _is_walking := false
# What the weather module will feed the ground in the game; here the keys do.
var _ground := {"local_rain": 0.0, "ground_wetness": 0.0, "ground_snow": 0.0, "ground_quality": 1}


func _ready() -> void:
	_planet = load(EARTH).instantiate()
	add_child(_planet)
	_planet.water_surface_added.connect(StandInWater.tint)
	add_child(_camera)
	_add_light()
	_label.position = Vector2(12, 8)
	var overlay := CanvasLayer.new()
	overlay.add_child(_label)
	add_child(overlay)
	_go_to_spawn()


func _process(delta: float) -> void:
	_fly(delta)
	var up := _at.normalized()
	if _is_walking:
		_at = up * (maxf(_planet.surface_radius(up), _planet.water_radius(up)) + EYE_HEIGHT)
	_camera.global_transform = Transform3D(Frame.upright(up, Basis.looking_at(_forward,
			up)) * Basis(Vector3.RIGHT, _pitch), _at)
	_camera.near = clampf((_at.length() - _planet.radius) * 0.1, 0.05, 200.0)
	_camera.far = _at.length() + _planet.radius * 2.0
	_planet.set_viewer(_at)
	_label.text = _status()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_forward = _forward.rotated(_at.normalized(), -event.relative.x * TURN_SPEED)
		_pitch = clampf(_pitch - event.relative.y * TURN_SPEED, -1.5, 1.5)
	elif event is InputEventKey and event.pressed:
		_press(event.physical_keycode)


func _press(key: Key) -> void:
	match key:
		KEY_G:
			_is_walking = not _is_walking
		KEY_R:
			_go_to_spawn()
		KEY_Z, KEY_X:
			_nudge("ground_snow", WEATHER_STEP if key == KEY_X else -WEATHER_STEP)
		KEY_C, KEY_V:
			_nudge("ground_wetness", WEATHER_STEP if key == KEY_V else -WEATHER_STEP)
		KEY_B:
			_nudge("local_rain", 1.0 - 2.0 * _ground["local_rain"])
		KEY_1, KEY_2, KEY_3:
			_ground["ground_quality"] = key - KEY_1
			_planet.set_terrain_parameter("ground_quality", _ground["ground_quality"])


func _nudge(parameter: String, by: float) -> void:
	_ground[parameter] = clampf(_ground[parameter] + by, 0.0, 1.0)
	_planet.set_terrain_parameter(parameter, _ground[parameter])


func _fly(delta: float) -> void:
	var up := _at.normalized()
	var right := _forward.cross(up)
	var push := _forward * Input.get_axis(&"ui_down", &"ui_up")
	push += right * Input.get_axis(&"ui_left", &"ui_right")
	push += _forward * _held(KEY_W, KEY_S) + right * _held(KEY_D, KEY_A) + up * _held(KEY_E, KEY_Q)
	var speed := maxf(SLOWEST, _at.length() - _planet.surface_radius(up))
	if Input.is_physical_key_pressed(KEY_SHIFT):
		speed *= 4.0
	var moved := _at + push * speed * delta
	var carried := Frame.transport(_forward, up, moved.normalized())
	_forward = carried.slide(moved.normalized()).normalized()
	_at = moved


# 1 while the first key is down, -1 while the second is, 0 for both or neither.
func _held(forth: Key, back: Key) -> float:
	return float(Input.is_physical_key_pressed(forth)) - float(Input.is_physical_key_pressed(back))


func _go_to_spawn() -> void:
	var spawn: Transform3D = _planet.spawn_transform()
	_at = spawn.origin + spawn.basis.y * 60.0
	_forward = -spawn.basis.z
	_pitch = -0.5


func _status() -> String:
	var place := Frame.coordinates(_at.normalized())
	return STATUS % [
		HELP, WEATHER_HELP, place.x, place.y,
		_at.length() - _planet.surface_radius(_at.normalized()),
		_planet.get_node("Terrain").patch_count(), Engine.get_frames_per_second(),
		"" if _planet.is_surface_ready() else "  (loading)", _ground,
	]


func _add_light() -> void:
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.look_at_from_position(Frame.direction(30.0, 60.0), Vector3.ZERO, Vector3.UP)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color(0.36, 0.52, 0.72)
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color(0.62, 0.7, 0.82)
	sky.environment.ambient_light_energy = 0.6
	add_child(sky)
