# A turning four-dimensional cube drawn in three: beams along its edges, flag panels on its cells.
extends Node3D

const Shapes := preload("res://src/character/shapes.gd")
const Fitting := preload("res://src/character/fitting.gd")
const Services := preload("res://src/core/services.gd")
const WebFrame := preload("res://src/sky/web_frame.gd")
const WebSurface := preload("res://src/sky/web_surface.gd")
const FACE_SHADER := preload("res://src/character/tesseract_faces.gdshader")
const EYE_SHADER := preload("res://src/character/tesseract_eyes.gdshader")
const EXTENT := 2.0
const INNER_RATIO := 0.46
const PROJECTION_DISTANCE := (1.0 + INNER_RATIO) / (1.0 - INNER_RATIO)
const PROJECTION_SCALE := EXTENT * (PROJECTION_DISTANCE - 1.0)
const TURN_SPEED := TAU / 16.0
const TILT := -0.16
const BEAM_RADIUS := 0.085
const BEAM_SIDES := 12
const INK_GROW := 0.025
const CORNERS := 16
const AXES := 4
const SIDES := 6
const REACH := 3.2
const BOUNDS := AABB(Vector3.ONE * -REACH, Vector3.ONE * REACH * 2.0)
const DEFAULT_ACCENT := Color("8296ab")
const INK := Color("07131f")
const ACCENT_META := "tesseract_accent"
const ACCENT_SAMPLES := 64
const ACCENT_BUCKETS := 12.0
const VIVID := Vector3(0.5, 0.2, 0.15)
const BEAM_LIGHTEN := 0.18
const BEAM_ROUGHNESS := 0.42

static var _pairs: Array[Vector2i] = []
static var _beams: MultiMesh
static var _joints: MultiMesh
static var _stamp := -1
static var _risen := 0.0
static var _advanced := 0.0
static var _panel_meshes := {}

var eye_material := ShaderMaterial.new()
## Worn things placed under these ride the top and the leading face of the turning frame.
var top_mount := Node3D.new()
var face_mount := Node3D.new()

var _rig := Node3D.new()
var _beam_material := StandardMaterial3D.new()
# What the beams are drawn with: the material itself on the web.
var _beam_shown: Material
var _cells: Array[ShaderMaterial] = []


func _init() -> void:
	_share_frame()
	_rig.rotation.x = TILT
	add_child(_rig)
	_rig.add_child(top_mount)
	_rig.add_child(face_mount)
	_beam_material.roughness = BEAM_ROUGHNESS
	_beam_material.next_pass = WebSurface.fresh(_ink_pass())
	_beam_shown = WebSurface.fresh(_beam_material)
	_add_frame(_beams)
	_add_frame(_joints)
	eye_material.shader = EYE_SHADER
	WebFrame.tell(eye_material)
	eye_material.render_priority = 1
	_set_projection(eye_material)


func _process(_delta: float) -> void:
	var clock: float = Services.game().clock()
	var angle := fposmod(clock * TURN_SPEED, TAU)
	if _stamp != Engine.get_process_frames():
		_stamp = Engine.get_process_frames()
		_pose_frame(angle)
	for material in _cells:
		material.set_shader_parameter("angle", angle)
	eye_material.set_shader_parameter("angle", angle)
	top_mount.position.y = _risen + BEAM_RADIUS
	face_mount.position.z = -_advanced


# How the eyes and worn items must be placed to ride with the cube.
func rig_transform() -> Transform3D:
	return _rig.transform


# The moving part of the frame that worn things riding "top" or "face" hang from, or null.
func mount(rides: String) -> Node3D:
	return {Fitting.RIDES_TOP: top_mount, Fitting.RIDES_FACE: face_mount}.get(rides)


func build_cells(ball: Mesh, opacity: float) -> void:
	for w: float in [1.0, -1.0]:
		var material := ShaderMaterial.new()
		material.shader = FACE_SHADER
		WebFrame.tell(material)
		material.set_shader_parameter("cell_w", w)
		material.set_shader_parameter("opacity", clampf(opacity, 0.0, 1.0))
		_set_projection(material)
		_cells.append(material)
		var cell := MeshInstance3D.new()
		cell.mesh = _panels_of(ball)
		cell.custom_aabb = BOUNDS
		cell.material_override = material
		cell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rig.add_child(cell)


# flag_setter writes the flag's shader parameters onto a material.
func set_flag(flag: Texture2D, flag_setter: Callable) -> void:
	for material in _cells:
		flag_setter.call(material)
	_beam_material.albedo_color = _accent(flag).lerp(Color.WHITE, BEAM_LIGHTEN)
	WebSurface.update(_beam_material, _beam_shown)


func set_eye_texture(eyes: Texture2D) -> void:
	eye_material.set_shader_parameter("eye_texture", eyes)


static func _share_frame() -> void:
	if _beams != null:
		return
	for i in CORNERS * AXES:
		var a := i / AXES
		var b := a ^ (1 << (i % AXES))
		if b > a:
			_pairs.append(Vector2i(a, b))
	var beam := CylinderMesh.new()
	beam.height = 1.0
	beam.top_radius = BEAM_RADIUS
	beam.bottom_radius = BEAM_RADIUS
	beam.radial_segments = BEAM_SIDES
	beam.rings = 1
	var joint := SphereMesh.new()
	joint.radius = BEAM_RADIUS
	joint.height = BEAM_RADIUS * 2.0
	joint.radial_segments = BEAM_SIDES
	joint.rings = BEAM_SIDES / 2
	_beams = _instances(beam, _pairs.size())
	_joints = _instances(joint, CORNERS)


static func _instances(mesh: Mesh, count: int) -> MultiMesh:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = count
	multi.custom_aabb = BOUNDS
	return multi


static func _ink_pass() -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = INK
	ink.cull_mode = BaseMaterial3D.CULL_FRONT
	ink.grow = true
	ink.grow_amount = INK_GROW
	return ink


static func _set_projection(material: ShaderMaterial) -> void:
	material.set_shader_parameter("projection_distance", PROJECTION_DISTANCE)
	material.set_shader_parameter("projection_scale", PROJECTION_SCALE)


func _add_frame(multi: MultiMesh) -> void:
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = _beam_shown
	_rig.add_child(node)


# The sixteen corners after turning by angle in the Z-W plane, seen from the fourth dimension.
static func corners_at(angle: float) -> PackedVector3Array:
	var corners := PackedVector3Array()
	for i in CORNERS:
		var p := Vector4(
			1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1, -1 if i & 8 else 1
		)
		var z := p.z * cos(angle) - p.w * sin(angle)
		var w := p.z * sin(angle) + p.w * cos(angle)
		corners.append(Vector3(p.x, p.y, z) * PROJECTION_SCALE / (PROJECTION_DISTANCE - w))
	return corners


static func _pose_frame(angle: float) -> void:
	var corners := corners_at(angle)
	_risen = -EXTENT
	_advanced = -EXTENT
	for corner in corners:
		_risen = maxf(_risen, corner.y - EXTENT)
		_advanced = maxf(_advanced, -corner.z - EXTENT)
	for i in _pairs.size():
		_beams.set_instance_transform(i, _beam_between(corners[_pairs[i].x], corners[_pairs[i].y]))
	for i in corners.size():
		_joints.set_instance_transform(i, Transform3D(Basis.IDENTITY, corners[i]))


static func _beam_between(from: Vector3, to: Vector3) -> Transform3D:
	var along := (to - from).normalized()
	var side := along.cross(Vector3.FORWARD).normalized()
	if side.is_zero_approx():
		side = along.cross(Vector3.RIGHT).normalized()
	return Transform3D(Basis(side, to - from, side.cross(along)), (from + to) * 0.5)


# The flag's most common vivid colour tints the beams.
static func _accent(flag: Texture2D) -> Color:
	if flag == null:
		return DEFAULT_ACCENT
	if not flag.has_meta(ACCENT_META):
		flag.set_meta(ACCENT_META, _commonest_vivid(flag.get_image()))
	return flag.get_meta(ACCENT_META)


static func _commonest_vivid(image: Image) -> Color:
	if image == null or image.is_empty():
		return DEFAULT_ACCENT
	if image.is_compressed():
		image.decompress()
	var counts := {}
	var best := 0
	var accent := DEFAULT_ACCENT
	for colour: Color in _vivid_samples(image):
		var bucket := (Vector3(colour.r, colour.g, colour.b) * ACCENT_BUCKETS).round()
		counts[bucket] = counts.get(bucket, 0) + 1
		if counts[bucket] > best:
			best = counts[bucket]
			accent = Color(colour.r, colour.g, colour.b)
	return accent


# A grid of the image's pixels, row by row, keeping those that are solid and strongly coloured.
static func _vivid_samples(image: Image) -> Array:
	var step := Vector2i(image.get_size() / ACCENT_SAMPLES).max(Vector2i.ONE)
	var columns := ceili(float(image.get_width()) / step.x)
	var rows := ceili(float(image.get_height()) / step.y)
	var kept := []
	for i in columns * rows:
		var colour := image.get_pixel(i % columns * step.x, i / columns * step.y)
		if colour.a >= VIVID.x and colour.s >= VIVID.y and colour.v >= VIVID.z:
			kept.append(colour)
	return kept


# The ball's skin cut into the six flat faces of a cube, as one mesh.
static func _panels_of(ball: Mesh) -> ArrayMesh:
	var key := ball.get_instance_id()
	if _panel_meshes.has(key):
		return _panel_meshes[key]
	var layout := Shapes.panels(ball)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for triangle in _triangles(ball):
		for side in SIDES:
			_add_clipped(surface, triangle, side, layout)
	_panel_meshes[key] = surface.commit()
	return _panel_meshes[key]


# Each triangle as three [point, uv] corners, points scaled so the ball fills -1 to 1.
static func _triangles(ball: Mesh) -> Array:
	var arrays := ball.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bounds := ball.get_aabb()
	var found := []
	for start in range(0, indices.size(), 3):
		var triangle := []
		for i in indices.slice(start, start + 3):
			triangle.append([(vertices[i] - bounds.get_center()) / (bounds.size * 0.5), uvs[i]])
		found.append(triangle)
	return found


# Keeps the part of a triangle under one cube face and flattens it onto that face.
static func _add_clipped(
	surface: SurfaceTool, triangle: Array, side: int, layout: Dictionary
) -> void:
	var axis := side / 2
	var normal := Vector3.ZERO
	normal[axis] = -1.0 if side % 2 == 0 else 1.0
	var polygon := triangle
	for other in 3:
		if other == axis:
			continue
		for facing: float in [-1.0, 1.0]:
			var plane := normal
			plane[other] = facing
			polygon = _clip(polygon, plane)
	for fan in range(1, polygon.size() - 1):
		for corner: Array in [polygon[0], polygon[fan], polygon[fan + 1]]:
			var point: Vector3 = corner[0]
			point /= maxf(absf(point.x), maxf(absf(point.y), absf(point.z)))
			surface.set_normal(normal)
			surface.set_uv(Shapes.panel_uv(point, corner[1], layout))
			surface.add_vertex(point * EXTENT)


static func _clip(polygon: Array, plane: Vector3) -> Array:
	var kept := []
	if polygon.is_empty():
		return kept
	var previous: Array = polygon[-1]
	var previous_side := plane.dot(previous[0])
	for current: Array in polygon:
		var side := plane.dot(current[0])
		if (side >= 0.0) != (previous_side >= 0.0):
			var weight := previous_side / (previous_side - side)
			kept.append([
				(previous[0] as Vector3).lerp(current[0], weight),
				(previous[1] as Vector2).lerp(current[1], weight),
			])
		if side >= 0.0:
			kept.append(current)
		previous = current
		previous_side = side
	return kept
