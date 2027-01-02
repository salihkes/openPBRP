# Rain, snow, blowing snow and ground splashes around the viewer, in the planet's frame.
extends Node3D

const Quality := preload("res://src/sky/quality.gd")
const Place := preload("res://src/sky/place.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const RoofMap := preload("res://src/weather/roof_map.gd")
const WebFrame := preload("res://src/sky/web_frame.gd")
const FALLING := preload("res://src/weather/precipitation.gdshader")
const SPLASH := preload("res://src/weather/splash.gdshader")
# Drops, flakes, blown grains and splashes drawn at full intensity for each quality tier.
const COUNTS := {
	Quality.LOW: {"rain": 500, "snow": 350, "drift": 0, "splashes": 0},
	Quality.MEDIUM: {"rain": 1600, "snow": 1000, "drift": 700, "splashes": 60},
	Quality.HIGH: {"rain": 3600, "snow": 2200, "drift": 1600, "splashes": 140},
}
const BOX := Vector3(16.0, 12.0, 16.0)
const BOX_FLOOR := -3.0
# The farthest a drop falls from the viewer along the ground, corner to corner.
const REACH := 12.0
const SPEED_LEVELS := 8.0
const RAIN_FALL := 7.5
const SNOW_FALL := 1.0
const MIN_RATE := 0.025
const SPLASH_REACH := 9.0
const SLOPE_PROBE := 3.0
const GROUND_REFRESH := 0.25
const UNKNOWN_GROUND_DROP := 2.0
const DRAW_ORDER := 12

var _rain: MultiMeshInstance3D
var _snow: MultiMeshInstance3D
var _drift: MultiMeshInstance3D
var _splashes: MultiMeshInstance3D
var _travel := Vector3.ZERO
var _shift := {}
var _last_eye := Vector3.INF
var _placed := Transform3D.IDENTITY
var _roofs: RoofMap
var _ground: Node3D
var _ground_age := INF
var _ground_point := Vector3.ZERO
var _ground_slope := Vector2.ZERO


# The planet node, so drops stop at its ground and splashes lie on it.
func set_ground(planet: Node3D) -> void:
	_ground = planet


# The map of roofs, so nothing falls beneath one.
func set_roofs(roofs: RoofMap) -> void:
	_roofs = roofs


func rebuild(tier: int) -> void:
	for child in get_children():
		child.queue_free()
	_shift.clear()
	var counts: Dictionary = COUNTS[tier]
	_rain = _emitter("Rain", counts.rain, FALLING)
	_snow = _emitter("Snow", counts.snow, FALLING)
	_snow.material_override.set_shader_parameter("flakes", true)
	_drift = _emitter("BlowingSnow", counts.drift, FALLING) if counts.drift > 0 else null
	_splashes = _emitter("Splashes", counts.splashes, SPLASH) if counts.splashes > 0 else null
	for node: MultiMeshInstance3D in [_rain, _snow, _drift]:
		if node == null:
			continue
		node.material_override.set_shader_parameter("box", BOX)
		node.material_override.set_shader_parameter("box_floor", BOX_FLOOR)
		_shift[node] = Vector4.ZERO
	if _drift != null:
		_drift.material_override.set_shader_parameter("flakes", true)
		_drift.material_override.set_shader_parameter("drifting", true)


# wx is the weather where the viewer stands and light what _light_on_drops gives. shelter, from
# 0 to 1, thins what falls only where the map of roofs does not reach.
func update(delta: float, eye: Vector3, wx: Dictionary, light: Dictionary, shelter: float) -> void:
	_follow_place()
	var is_mapped := _roofs != null and _roofs.covers(eye, REACH)
	var exposure := 1.0 if is_mapped else 1.0 - shelter
	var up := eye.normalized()
	var east := Frame.east(up)
	var frame := Basis(east, up, east.cross(up))
	if _last_eye.is_finite():
		_travel = (_travel + (eye - _last_eye) * frame / BOX).posmod(1.0)
	_last_eye = eye
	_survey_ground(delta, eye, frame)
	var wind: Vector3 = wx.wind * frame
	var shared := {
		"frame": frame, "origin": eye, "travel": _travel, "ground": _ground_plane(frame, eye),
		"haze": 0.066 * wx.fog + 0.058 * wx.blizzard, "storm": maxf(wx.storm, wx.blizzard),
		"sky_light": light.sky_light, "sun_light": light.sun_light,
		"sun_direction": light.sun_direction,
	}
	if _roofs != null:
		shared.merge(_roofs.parameters)
	_fall(_rain, wx.rain * exposure, Vector3(wind.x, -RAIN_FALL, wind.z), delta, shared)
	_fall(_snow, wx.snow * exposure, Vector3(wind.x, -SNOW_FALL, wind.z), delta, shared)
	if _drift != null:
		_fall(_drift, wx.blizzard * exposure, Vector3(wind.x, 0.0, wind.z), delta, shared)
	_splash(wx.rain * exposure, frame, light)


# Tells the shaders where the planet now sits in the scene.
func _follow_place() -> void:
	var placed := Place.frame(self)
	if placed == _placed:
		return
	_placed = placed
	for node in get_children():
		if node is MultiMeshInstance3D and not node.is_queued_for_deletion():
			Place.tell(node.material_override, placed)


func _emitter(title: String, count: int, shader: Shader) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = quad
	mesh.instance_count = count
	for i in count:
		mesh.set_instance_transform(i, Transform3D.IDENTITY)
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = mesh
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = DRAW_ORDER
	WebFrame.tell(material)
	if _placed != Transform3D.IDENTITY:
		Place.tell(material, _placed)
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	RenderingServer.instance_set_ignore_culling(node.get_instance(), true)
	return node


# shared holds the shader parameters that rain and snow have in common.
func _fall(node: MultiMeshInstance3D, rate: float, velocity: Vector3, delta: float,
		shared: Dictionary) -> void:
	node.visible = rate >= MIN_RATE
	var shift: Vector4 = _shift[node]
	shift += Vector4(velocity.x / BOX.x, 0.0, velocity.z / BOX.z, -velocity.y / BOX.y) * delta
	_shift[node] = shift.posmod(SPEED_LEVELS)
	if not node.visible:
		return
	var material: ShaderMaterial = node.material_override
	for parameter: String in shared:
		material.set_shader_parameter(parameter, shared[parameter])
	material.set_shader_parameter("wind_shift", Vector3(shift.x, 0.0, shift.z))
	material.set_shader_parameter("fall_shift", shift.w)
	material.set_shader_parameter("velocity", velocity)
	material.set_shader_parameter("amount", sqrt(clampf(rate, 0.0, 1.0)))


func _splash(rate: float, frame: Basis, light: Dictionary) -> void:
	if _splashes == null:
		return
	_splashes.visible = rate >= MIN_RATE and _ground != null
	if not _splashes.visible:
		return
	var material: ShaderMaterial = _splashes.material_override
	material.set_shader_parameter("frame", frame)
	material.set_shader_parameter("ground_point", _ground_point)
	material.set_shader_parameter("ground_slope", _ground_slope)
	material.set_shader_parameter("reach", SPLASH_REACH)
	material.set_shader_parameter("amount", sqrt(clampf(rate, 0.0, 1.0)))
	material.set_shader_parameter("sky_light", light.sky_light)
	if _roofs != null:
		for parameter: String in _roofs.parameters:
			material.set_shader_parameter(parameter, _roofs.parameters[parameter])


# Fits a plane to the ground or water under the viewer, a few times a second.
func _survey_ground(delta: float, eye: Vector3, frame: Basis) -> void:
	_ground_age += delta
	if _ground == null or _ground_age < GROUND_REFRESH:
		return
	_ground_age = 0.0
	var here := _ground_height(eye)
	_ground_point = eye.normalized() * here
	_ground_slope = Vector2(
		(_ground_height(eye + frame.x * SLOPE_PROBE) - here) / SLOPE_PROBE,
		(_ground_height(eye + frame.z * SLOPE_PROBE) - here) / SLOPE_PROBE)


func _ground_height(point: Vector3) -> float:
	var direction := point.normalized()
	return maxf(_ground.surface_radius(direction), _ground.water_radius(direction))


func _ground_plane(frame: Basis, eye: Vector3) -> Vector4:
	if _ground == null:
		return Vector4(frame.y.x, frame.y.y, frame.y.z, eye.length() - UNKNOWN_GROUND_DROP)
	var normal := (frame.y - frame.x * _ground_slope.x - frame.z * _ground_slope.y).normalized()
	return Vector4(normal.x, normal.y, normal.z, normal.dot(_ground_point))
