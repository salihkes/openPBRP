# Seas and lakes: their material, the waterline, wakes and the view from under water.
extends Node3D

# The node sits in the planet's frame (see place.gd); positions given to it are in the scene's.

const Quality := preload("res://src/sky/quality.gd")
const Place := preload("res://src/sky/place.gd")
const WebFrame := preload("res://src/sky/web_frame.gd")
const WebSurface := preload("res://src/sky/web_surface.gd")
const SeaPatch := preload("res://src/water/sea_patch.gd")
const Lamps := preload("res://src/planet/lamps.gd")
const SURFACE := preload("res://src/water/water.gdshader")
const SURFACE_LITE := preload("res://src/water/water_lite.gdshader")
const VEIL := preload("res://src/water/underwater.gdshader")
const VEIL_LITE := preload("res://src/water/underwater_lite.gdshader")
const GROUP := "water_surface"
# What each quality tier draws. Low reads no screen or depth texture.
const TIERS := {
	Quality.LOW: {"lite": true, "trace_shore": false, "wakes": 8},
	Quality.MEDIUM: {"lite": false, "trace_shore": false, "wakes": 24},
	Quality.HIGH: {"lite": false, "trace_shore": true, "wakes": 24},
}
const MAX_WAKES := 24
const WAKE_LIFE := 2.7
const WAVE_TIME_WRAP := 4096.0
const NO_WATER := -1.0e6
const GROUP_SCAN_INTERVAL := 0.5
const VEIL_DRAW_ORDER := 120

var forced_quality := Quality.UNFORCED
# The Environment whose exposure the frame carries, when it is not the one the scene's world
# has. Left null, a hosted sky's is found through the weather.
var environment: Environment

var _planet: Node3D
var _placed := Transform3D.IDENTITY
var _camera: Camera3D
var _weather: Node
var _tier := Quality.UNFORCED
var _material := ShaderMaterial.new()
var _veil_material := ShaderMaterial.new()
var _veil: MeshInstance3D
var _sea: MeshInstance3D
var _wakes := PackedVector4Array()
var _wake_strengths := PackedFloat32Array()
var _since_scan := INF


func _ready() -> void:
	Quality.watch(self, _apply_tier)
	get_tree().node_added.connect(_dress)


func setup(planet: Node3D) -> void:
	_planet = planet
	WebFrame.tell(_material)
	WebFrame.tell(_veil_material)
	WebFrame.tell_ground(planet)
	WebSurface.dress(planet)
	if _veil == null:
		_build_veil()
	_apply_tier()
	_scan_group()


func set_viewer(camera: Camera3D) -> void:
	_camera = camera


# The weather node, for rain rings and wind on the water. Without it the water stays calm.
func set_weather(weather: Node) -> void:
	_weather = weather


func advance(clock: float, sun_direction: Vector3) -> void:
	if _planet == null:
		return
	if Quality.tier(self, forced_quality) != _tier:
		_apply_tier()
	var delta := get_process_delta_time()
	_since_scan += delta
	if _since_scan >= GROUP_SCAN_INTERVAL:
		_scan_group()
	_age_wakes(delta)
	_follow_place()
	_material.set_shader_parameter("wave_time", fposmod(clock, WAVE_TIME_WRAP))
	if _weather != null and not _weather.here.is_empty():
		_material.set_shader_parameter("rain", _weather.here.rain)
		_material.set_shader_parameter("surface_wind", _weather.here.wind)
	if not is_instance_valid(_camera):
		return
	_follow_exposure()
	_follow_camera(sun_direction)


# position is where in the scene the water was disturbed. strength runs from 0 to about 1: a
# paddling swimmer is 0.3, a dive is 1.
func add_wake(position: Vector3, strength: float) -> void:
	var direction := _to_planet(position).normalized()
	var level := _planet.water_radius(direction) as float
	if level <= 0.0 or strength <= 0.0:
		return
	if _wakes.size() >= TIERS[_tier].wakes:
		_wakes.remove_at(0)
		_wake_strengths.remove_at(0)
	var at := direction * level
	_wakes.append(Vector4(at.x, at.y, at.z, 0.0))
	_wake_strengths.append(clampf(strength, 0.0, 1.15))


# Where each living wake began (xyz, on the surface, in the planet's frame) and its age in
# seconds (w).
func wakes() -> PackedVector4Array:
	return _wakes.duplicate()


# Metres of water above a point of the scene: positive under water, negative above it, and
# NO_WATER where there is no water at all.
func submersion(position: Vector3) -> float:
	return _depth_at(_to_planet(position))


# The same for a place in the planet's frame.
func _depth_at(place: Vector3) -> float:
	var direction := place.normalized()
	var level := _planet.water_radius(direction) as float
	if level <= 0.0 or _planet.surface_radius(direction) >= level:
		return NO_WATER
	return level - place.length()


func _to_planet(position: Vector3) -> Vector3:
	return Place.frame(self).affine_inverse() * position


# Tells the shaders where the planet now sits in the scene.
func _follow_place() -> void:
	var placed := Place.frame(self)
	if placed == _placed:
		return
	_placed = placed
	Place.tell(_material, placed)
	Place.tell(_veil_material, placed)


func _build_veil() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_veil = MeshInstance3D.new()
	_veil.name = "Veil"
	_veil.mesh = quad
	_veil_material.render_priority = VEIL_DRAW_ORDER
	_veil.material_override = _veil_material
	_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_veil.visible = false
	add_child(_veil)
	RenderingServer.instance_set_ignore_culling(_veil.get_instance(), true)


func _apply_tier() -> void:
	if _planet == null:
		return
	_tier = Quality.tier(self, forced_quality)
	var plan: Dictionary = TIERS[_tier]
	_material.shader = Lamps.lit(SURFACE_LITE if plan.lite else SURFACE)
	Lamps.tell(_material)
	_material.set_shader_parameter("trace_shore", plan.trace_shore)
	if _planet.get("regional_seas") == true:
		_material.set_shader_parameter("regional_seas", true)
		_material.set_shader_parameter("sea_radius", _planet.sea_radius)
	_veil_material.shader = VEIL_LITE if plan.lite else VEIL


# Dresses every water surface the planet has made; while it has made none, lays a sea of our own.
func _scan_group() -> void:
	_since_scan = 0.0
	var made_by_planet := 0
	for node in get_tree().get_nodes_in_group(GROUP):
		if _dress(node):
			made_by_planet += 1
	if made_by_planet > 0 and _sea != null:
		_sea.queue_free()
		_sea = null
	if made_by_planet == 0 and _sea == null and _planet.sea_radius > 0.0:
		_sea = MeshInstance3D.new()
		_sea.name = "Sea"
		_sea.mesh = SeaPatch.build(_planet.sea_radius)
		_sea.material_override = _material
		_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_sea)


# Gives a water surface of our own planet the water's material; false for any other node. A
# scene may hold other planets, and their water is not ours to dress.
func _dress(node: Node) -> bool:
	if not node is GeometryInstance3D or not node.is_in_group(GROUP):
		return false
	if _planet == null or not _planet.is_ancestor_of(node):
		return false
	if node.material_override != _material:
		node.material_override = _material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return true


func _age_wakes(delta: float) -> void:
	for i in range(_wakes.size() - 1, -1, -1):
		_wakes[i].w += delta
		if _wakes[i].w >= WAKE_LIFE:
			_wakes.remove_at(i)
			_wake_strengths.remove_at(i)
	_material.set_shader_parameter("wake_count", _wakes.size())
	if _wakes.is_empty():
		return
	var events := _wakes.duplicate()
	var strengths := _wake_strengths.duplicate()
	events.resize(MAX_WAKES)
	strengths.resize(MAX_WAKES)
	_material.set_shader_parameter("wake_events", events)
	_material.set_shader_parameter("wake_strengths", strengths)


# The refracting shader undoes the exposure already applied to the frame it reads.
func _follow_exposure() -> void:
	var env := environment
	if env == null and _weather != null:
		env = _weather.get(&"environment")
	if env == null:
		env = get_viewport().find_world_3d().environment
	_material.set_shader_parameter("frame_exposure", env.tonemap_exposure if env != null else 1.0)


# sun_direction, like everything worked out here, is in the planet's frame.
func _follow_camera(sun_direction: Vector3) -> void:
	var eye := _to_planet(_camera.global_position)
	var up := eye.normalized()
	if _sea != null:
		# Turn the cap the short way so its rings stay under the camera without spinning.
		_sea.basis = Basis(Quaternion(_sea.basis.y, up)) * _sea.basis
	var depth := _depth_at(eye)
	_veil.visible = depth > 0.0
	if not _veil.visible:
		return
	var daylight := smoothstep(-0.10, 0.25, up.dot(sun_direction))
	_veil_material.set_shader_parameter("up", up)
	_veil_material.set_shader_parameter("water_depth", depth)
	_veil_material.set_shader_parameter("daylight", daylight)
