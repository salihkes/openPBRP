# The map's 3D picture, laid out around the view centre and scaled so the camera stays put.
extends Node3D

const SpaceMath := preload("res://src/galaxy/space_math.gd")
const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const Model := preload("res://src/galaxy/map_model.gd")
const SceneAxes := preload("res://src/galaxy/scene_axes.gd")
const BodyShader := preload("res://src/galaxy/map_body.gdshader")
const GlobeShader := preload("res://src/galaxy/map_globe.gdshader")
const SunShader := preload("res://src/galaxy/map_sun.gdshader")
const CoronaShader := preload("res://src/galaxy/map_corona.gdshader")
const RingShader := preload("res://src/galaxy/map_ring.gdshader")
const StarsShader := preload("res://src/galaxy/map_stars.gdshader")
const SkyShader := preload("res://src/galaxy/map_sky.gdshader")

const FOV_DEG := 40.0
const CAMERA_DISTANCE := 10.0
const NEAR := 0.05
const FAR := 6000.0
# Anything farther than this is drawn on the sky at its true angular size.
const SKY_RADIUS := 3000.0
# The backdrop sphere sits inside the far plane and beyond everything drawn on the sky.
const BACKDROP_RADIUS := 0.8 * FAR
const SMALLEST_BALL := 0.0004
const CORONA_QUAD := 12.0
const BALL_SEGMENTS := 48
const GLOBE_SEGMENTS := 96
const RING_SEGMENTS := 128
const BACKDROP := Color(0.008, 0.012, 0.024)
const BRIGHTEST_MAGNITUDE := -1.5
const FAINTEST_MAGNITUDE := 6.5
const FAINT_POINT := 0.12
const SKY_PRIORITY := -20
const STAR_PRIORITY := -10
const CORONA_PRIORITY := -5
const RING_PRIORITY := 5
# How many different marking patterns the bodies are spread over.
const PATTERNS := 97

var _camera := Camera3D.new()
var _model: Model
var _ball := _sphere(BALL_SEGMENTS)
var _balls := {}
var _coronas := {}
var _rings := {}
var _stars: MultiMeshInstance3D
var _sky: MeshInstance3D


# Half the height of the view at the view centre, in map units.
static func view_half() -> float:
	return CAMERA_DISTANCE * tan(deg_to_rad(FOV_DEG * 0.5))


func setup(model: Model, globe_chart: Texture2D) -> void:
	_model = model
	_build_camera()
	_build_sky()
	_build_stars()
	for key: String in model.order:
		var kind: String = model.things[key]["kind"]
		if kind == Model.KIND_SUN or kind == Model.KIND_SYSTEM:
			_build_star_ball(key)
		elif kind != Model.KIND_STAR:
			_build_ball(key, globe_chart if key == Ephemeris.EARTH else null)


# Places everything for a view centre (heliocentric metres, ecliptic frame), a scale
# and a camera pose. anchor is the star the view centre belongs to.
func render(focus: PackedFloat64Array, anchor: PackedFloat64Array, units_per_metre: float,
		pose: Transform3D) -> void:
	_camera.transform = pose
	_sky.position = pose.origin
	var per_light_year := SpaceMath.LIGHT_YEAR_M
	var material: ShaderMaterial = _stars.material_override
	material.set_shader_parameter("focus_star", SceneAxes.point(anchor, 1.0 / per_light_year))
	material.set_shader_parameter("focus_offset",
			SceneAxes.point(SpaceMath.sub(focus, anchor), 1.0 / per_light_year))
	material.set_shader_parameter("units_per_light_year", units_per_metre * per_light_year)
	for key: String in _balls:
		_place_ball(key, focus, units_per_metre)


func _place_ball(key: String, focus: PackedFloat64Array, units_per_metre: float) -> void:
	var thing: Dictionary = _model.things[key]
	var ball: MeshInstance3D = _balls[key]
	var at := SceneAxes.point(_model.relative(key, focus), units_per_metre)
	var radius := float(thing["radius_m"]) * units_per_metre
	var reach := at.length()
	if reach > SKY_RADIUS:
		at *= SKY_RADIUS / reach
		radius *= SKY_RADIUS / reach
	ball.visible = _model.is_live(key) and radius > SMALLEST_BALL
	if not ball.visible:
		_hide_extras(key)
		return
	var turn: Basis = thing["turn"]
	ball.transform = Transform3D(turn.scaled(Vector3.ONE * radius), at)
	if _coronas.has(key):
		_coronas[key].transform = ball.transform
		_coronas[key].visible = true
		return
	_light_ball(key, ball, turn)


# Tells a body's shaders, and its rings', where its star is.
func _light_ball(key: String, ball: MeshInstance3D, turn: Basis) -> void:
	var to_star := _to_star(key)
	(ball.material_override as ShaderMaterial).set_shader_parameter("sun", to_star)
	if not _rings.has(key):
		return
	var ring: MeshInstance3D = _rings[key]
	ring.transform = ball.transform
	ring.visible = true
	var in_ring_axes := turn.transposed() * to_star
	(ring.material_override as ShaderMaterial).set_shader_parameter("sun", in_ring_axes)


func _hide_extras(key: String) -> void:
	if _coronas.has(key):
		_coronas[key].visible = false
	if _rings.has(key):
		_rings[key].visible = false


# Map-axes unit vector from a body to the star it goes around.
func _to_star(key: String) -> Vector3:
	var thing: Dictionary = _model.things[key]
	var star: Dictionary = _model.things[thing["system"]]
	var away := SpaceMath.sub(star["offset"], thing["offset"])
	return SceneAxes.point(SpaceMath.normalized(away), 1.0)


func _build_camera() -> void:
	_camera.fov = FOV_DEG
	_camera.near = NEAR
	_camera.far = FAR
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = BACKDROP
	_camera.environment = environment
	add_child(_camera)


func _mount(node: GeometryInstance3D, shader: Shader, priority: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = priority
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	return material


func _mesh(shape: Mesh, shader: Shader, priority: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	_mount(node, shader, priority)
	return node


static func _sphere(segments: int) -> SphereMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = segments
	@warning_ignore("integer_division")
	sphere.rings = segments / 2
	return sphere


func _build_sky() -> void:
	_sky = _mesh(_sphere(BALL_SEGMENTS), SkyShader, SKY_PRIORITY)
	_sky.scale = Vector3.ONE * BACKDROP_RADIUS
	(_sky.material_override as ShaderMaterial).set_shader_parameter(
			"galactic", SceneAxes.to_galactic())


# One instance per star, at its place in light-years, built once.
func _build_stars() -> void:
	var keys := _model.order.filter(_model.is_star)
	var points := MultiMesh.new()
	points.transform_format = MultiMesh.TRANSFORM_3D
	points.use_colors = true
	points.mesh = QuadMesh.new()
	points.instance_count = keys.size()
	for i in keys.size():
		var thing: Dictionary = _model.things[keys[i]]
		var at := SceneAxes.point(thing["anchor"], 1.0 / SpaceMath.LIGHT_YEAR_M)
		points.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		points.set_instance_color(i, Color(thing["color"], _point_brightness(thing["magnitude"])))
	_stars = MultiMeshInstance3D.new()
	_stars.multimesh = points
	_stars.custom_aabb = AABB(Vector3.ONE * -FAR, Vector3.ONE * 2.0 * FAR)
	_mount(_stars, StarsShader, STAR_PRIORITY).set_shader_parameter("sky_radius", SKY_RADIUS)


static func _point_brightness(magnitude: float) -> float:
	var span := FAINTEST_MAGNITUDE - BRIGHTEST_MAGNITUDE
	return clampf((FAINTEST_MAGNITUDE - magnitude) / span, FAINT_POINT, 1.0)


func _build_star_ball(key: String) -> void:
	var thing: Dictionary = _model.things[key]
	_balls[key] = _mesh(_ball, SunShader, 0)
	(_balls[key].material_override as ShaderMaterial).set_shader_parameter("tint", thing["color"])
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * CORONA_QUAD
	_coronas[key] = _mesh(quad, CoronaShader, CORONA_PRIORITY)
	(_coronas[key].material_override as ShaderMaterial).set_shader_parameter("tint", thing["color"])


func _build_ball(key: String, chart: Texture2D) -> void:
	var thing: Dictionary = _model.things[key]
	var data: Dictionary = thing["data"]
	var is_globe := key == Ephemeris.EARTH
	var shape := _sphere(GLOBE_SEGMENTS) if is_globe else _ball
	_balls[key] = _mesh(shape, GlobeShader if is_globe else BodyShader, 0)
	var material: ShaderMaterial = _balls[key].material_override
	material.set_shader_parameter("tint", thing["color"])
	material.set_shader_parameter("haze", data.get("haze_color", Color.BLACK))
	material.set_shader_parameter("banded", data.get("banded", false))
	material.set_shader_parameter("seed", float(key.hash() % PATTERNS))
	if chart != null:
		material.set_shader_parameter("chart", chart)
		material.set_shader_parameter("has_chart", true)
	var rings: Dictionary = data.get("rings", {})
	if not rings.is_empty():
		_build_ring(key, rings, float(thing["radius_m"]) / SpaceMath.KILOMETRE)


# Rings in the planet's equator plane, with radii in planet radii.
func _build_ring(key: String, rings: Dictionary, planet_radius_km: float) -> void:
	var inner := float(rings.get("inner_km", 0.0)) / planet_radius_km
	var outer := float(rings.get("outer_km", 0.0)) / planet_radius_km
	_rings[key] = _mesh(_annulus(inner, outer), RingShader, RING_PRIORITY)
	var material: ShaderMaterial = _rings[key].material_override
	material.set_shader_parameter("tint", _model.things[key]["color"])
	material.set_shader_parameter("inner", inner)
	material.set_shader_parameter("outer", outer)
	material.set_shader_parameter("gap", Vector2(float(rings.get("gap_inner_km", 0.0)),
			float(rings.get("gap_outer_km", 0.0))) / planet_radius_km)


static func _annulus(inner: float, outer: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	for i in RING_SEGMENTS + 1:
		var ray := Vector3(cos(TAU * i / RING_SEGMENTS), 0.0, sin(TAU * i / RING_SEGMENTS))
		vertices.append(ray * inner)
		vertices.append(ray * outer)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var annulus := ArrayMesh.new()
	annulus.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return annulus
