# The handles on the selection: arrows to move it, knobs to resize it, rings to rotate it.
extends Node3D

const Moves := preload("res://plugins/build/moves.gd")
const ARROWS := "arrows"
const KNOBS := "knobs"
const RINGS := "rings"
const NONE := -1
const RING_COUNT := 3
# A handle's size as a share of its distance from the eye.
const SIZE := 0.04
const GAP := 1.4
const GRAB_PIXELS := 18.0
const RING_SAMPLES := 48
const RING_THICKNESS := 0.12
const RING_MARGIN := 1.15
const RING_REDRAW := 0.04
const LIGHTEN := 0.55
const PRIORITY := 20

var kind := ""
var hovered := NONE: set = set_hovered

var _centre := Vector3.ZERO
var _basis := Basis.IDENTITY
var _half := Vector3.ZERO
var _grips: Array[MeshInstance3D] = []
var _rings: Array[MeshInstance3D] = []
var _plain := _material()
var _bright := _material()
var _meshes := {}
# The radius and thickness the rings were last built with.
var _ring_drawn := Vector2.ZERO


func _init() -> void:
	_meshes[ARROWS] = CylinderMesh.new()
	_meshes[ARROWS].top_radius = 0.0
	_meshes[ARROWS].bottom_radius = 0.4
	_meshes[ARROWS].height = 1.5
	_meshes[KNOBS] = SphereMesh.new()
	for i in Moves.HANDLES:
		_grips.append(_add(null))
	for i in RING_COUNT:
		_rings.append(_add(TorusMesh.new()))
	hide_handles()


# Shows one kind of handle on a box: its centre, its axes and its half extents along them.
func show_handles(wanted: String, centre: Vector3, basis: Basis, half: Vector3,
		color: Color) -> void:
	kind = wanted
	_centre = centre
	_basis = basis
	_half = half
	_plain.albedo_color = color
	_bright.albedo_color = color.lerp(Color.WHITE, LIGHTEN)
	for grip in _grips:
		grip.visible = kind != RINGS
		grip.mesh = _meshes.get(kind)
	for ring in _rings:
		ring.visible = kind == RINGS
	_arrange()


func hide_handles() -> void:
	kind = ""
	hovered = NONE
	for node in _grips + _rings:
		node.visible = false


func set_hovered(handle: int) -> void:
	hovered = handle
	var nodes := _rings if kind == RINGS else _grips
	for i in nodes.size():
		nodes[i].material_override = _bright if i == handle else _plain


# The handle nearest a point of the screen and within grabbing distance of it, or NONE.
# Rings are numbered by their axis.
func handle_at(pointer: Vector2, camera: Camera3D) -> int:
	var found := NONE
	var nearest := GRAB_PIXELS
	var count := RING_COUNT if kind == RINGS else (Moves.HANDLES if kind != "" else 0)
	for handle in count:
		var apart := _pixels_from(handle, pointer, camera)
		if apart < nearest:
			nearest = apart
			found = handle
	return found


# How far on screen a handle is from a point; INF when all of it is behind the camera.
func _pixels_from(handle: int, pointer: Vector2, camera: Camera3D) -> float:
	var nearest := INF
	for point: Vector3 in _grab_points(handle, camera):
		if not camera.is_position_behind(point):
			nearest = minf(nearest, camera.unproject_position(point).distance_to(pointer))
	return nearest


# Where a move or resize handle sits in the world.
func grip_position(handle: int, camera: Camera3D) -> Vector3:
	var out := Moves.direction(_basis, handle)
	var face := _centre + out * _half[Moves.axis(handle)]
	return face + out * _scale_at(face, camera) * GAP


func ring_radius() -> float:
	return maxf(_half.length(), 0.05) * RING_MARGIN


func _process(_delta: float) -> void:
	if kind != "":
		_arrange()


func _arrange() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return
	if kind == RINGS:
		_arrange_rings(camera)
		return
	for handle in Moves.HANDLES:
		var at := grip_position(handle, camera)
		var out := Moves.direction(_basis, handle)
		var across := Moves.square_to(out)
		var facing := Basis(across, out, across.cross(out))
		_grips[handle].global_transform = Transform3D(
			facing.scaled(Vector3.ONE * _scale_at(at, camera)), at
		)


func _arrange_rings(camera: Camera3D) -> void:
	var wanted := Vector2(ring_radius(), _scale_at(_centre, camera) * RING_THICKNESS)
	var is_stale := absf(wanted.x - _ring_drawn.x) > wanted.x * RING_REDRAW \
			or absf(wanted.y - _ring_drawn.y) > wanted.y * RING_REDRAW
	if is_stale:
		_ring_drawn = wanted
	for i in RING_COUNT:
		var around: Vector3 = _basis[i]
		var across := Moves.square_to(around)
		var facing := Basis(across, around, across.cross(around))
		_rings[i].global_transform = Transform3D(facing, _centre)
		if is_stale:
			_rings[i].mesh.inner_radius = wanted.x - wanted.y
			_rings[i].mesh.outer_radius = wanted.x + wanted.y


func _grab_points(handle: int, camera: Camera3D) -> Array:
	if kind != RINGS:
		return [grip_position(handle, camera)]
	var around: Vector3 = _basis[handle]
	var arm := Moves.square_to(around) * ring_radius()
	var points := []
	for i in RING_SAMPLES:
		points.append(_centre + arm.rotated(around, TAU * i / RING_SAMPLES))
	return points


static func _scale_at(at: Vector3, camera: Camera3D) -> float:
	return maxf(camera.global_position.distance_to(at), 0.2) * SIZE


func _add(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _plain
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


# Handles are drawn over everything, as they must stay within reach behind walls.
static func _material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	material.render_priority = PRIORITY
	return material
