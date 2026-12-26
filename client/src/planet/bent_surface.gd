# One mesh surface on its way round the planet: long edges bisected, then every vertex bent.
extends RefCounted

enum { SPLITTING, BENDING, FACING, DONE }

const Maths := preload("res://src/planet/bend_maths.gd")
const SLICE := 400
const TANGENT_FLOATS := 4

var _arrays: Array
var _to_seat: Transform3D
var _radius: float
var _longest_squared: float
var _wants_faces: bool
var _phase := BENDING
var _cursor := 0
var _points: PackedVector3Array
var _normals := PackedVector3Array()
var _tangents := PackedFloat32Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _stack := PackedInt32Array()
var _midpoints := {}
var _faces := PackedVector3Array()
var _normal_in: Basis
var _normal_out: Basis
var _tangent_out: Basis


# arrays are a surface's mesh arrays; to_seat carries its vertices into the seated scene's frame.
# A radius of 0 leaves the surface flat. Ask for faces when the result feeds a collision shape.
func _init(arrays: Array, primitive: int, to_seat: Transform3D, radius: float, max_edge: float,
		wants_faces := false) -> void:
	_arrays = arrays
	_wants_faces = wants_faces
	_to_seat = to_seat
	_radius = radius
	_longest_squared = max_edge * max_edge
	_normal_in = to_seat.basis.inverse().transposed()
	_normal_out = to_seat.basis.transposed()
	_tangent_out = to_seat.basis.inverse()
	_points = to_seat * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	_adopt_attributes()
	var listed: Variant = arrays[Mesh.ARRAY_INDEX]
	if radius <= 0.0:
		_indices = listed if listed != null else PackedInt32Array()
		_phase = FACING if wants_faces else DONE
		return
	if not _can_split(primitive, max_edge):
		_indices = listed if listed != null else PackedInt32Array()
		return
	_stack = listed.duplicate() if listed != null else PackedInt32Array(range(_points.size()))
	_phase = SPLITTING


# Does one slice of the work; true once the surface is fully bent.
func advance() -> bool:
	match _phase:
		SPLITTING:
			_split_slice()
		BENDING:
			_bend_slice()
		FACING:
			_face_slice()
	return _phase == DONE


func vertex_count() -> int:
	return _points.size()


# The bent surface as mesh arrays, in the mesh's own frame again.
func arrays() -> Array:
	var out := _arrays.duplicate()
	out[Mesh.ARRAY_VERTEX] = _to_seat.affine_inverse() * _points
	if not _indices.is_empty():
		out[Mesh.ARRAY_INDEX] = _indices
	_put(out, Mesh.ARRAY_NORMAL, _normals)
	_put(out, Mesh.ARRAY_TANGENT, _tangents)
	_put(out, Mesh.ARRAY_TEX_UV, _uv)
	_put(out, Mesh.ARRAY_TEX_UV2, _uv2)
	_put(out, Mesh.ARRAY_COLOR, _colors)
	return out


# The bent triangles as three corners each, for a collision shape.
func faces() -> PackedVector3Array:
	return _faces


func _adopt_attributes() -> void:
	if _arrays[Mesh.ARRAY_NORMAL] != null:
		_normals = _arrays[Mesh.ARRAY_NORMAL]
	if _arrays[Mesh.ARRAY_TANGENT] != null:
		_tangents = _arrays[Mesh.ARRAY_TANGENT]
	if _arrays[Mesh.ARRAY_TEX_UV] != null:
		_uv = _arrays[Mesh.ARRAY_TEX_UV]
	if _arrays[Mesh.ARRAY_TEX_UV2] != null:
		_uv2 = _arrays[Mesh.ARRAY_TEX_UV2]
	if _arrays[Mesh.ARRAY_COLOR] != null:
		_colors = _arrays[Mesh.ARRAY_COLOR]


# Only plain triangles are bisected: skin weights and custom channels cannot be averaged here.
func _can_split(primitive: int, max_edge: float) -> bool:
	if primitive != Mesh.PRIMITIVE_TRIANGLES or max_edge <= 0.0:
		return false
	for channel in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1,
			Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
		if _arrays[channel] != null:
			return false
	return true


func _put(out: Array, channel: int, values: Variant) -> void:
	if not values.is_empty():
		out[channel] = values


func _split_slice() -> void:
	for _i in SLICE:
		var size := _stack.size()
		if size < 3:
			_phase = BENDING
			return
		var a := _stack[size - 3]
		var b := _stack[size - 2]
		var c := _stack[size - 1]
		_stack.resize(size - 3)
		_split(a, b, c)


# Keeps a triangle whose level spans are all short enough, otherwise halves its longest edge.
func _split(a: int, b: int, c: int) -> void:
	var ab := _span(a, b)
	var bc := _span(b, c)
	var ca := _span(c, a)
	if maxf(ab, maxf(bc, ca)) <= _longest_squared:
		_indices.append(a)
		_indices.append(b)
		_indices.append(c)
	elif ab >= bc and ab >= ca:
		var middle := _midpoint(a, b)
		_stack.append_array([a, middle, c, middle, b, c])
	elif bc >= ca:
		var middle := _midpoint(b, c)
		_stack.append_array([a, b, middle, a, middle, c])
	else:
		var middle := _midpoint(c, a)
		_stack.append_array([a, b, middle, middle, b, c])


# Squared level distance: a vertical edge stays straight on a sphere, so height does not count.
func _span(a: int, b: int) -> float:
	var between := _points[b] - _points[a]
	return between.x * between.x + between.z * between.z


func _midpoint(a: int, b: int) -> int:
	var edge := mini(a, b) << 32 | maxi(a, b)
	var found: Variant = _midpoints.get(edge)
	if found != null:
		return found
	_points.append((_points[a] + _points[b]) * 0.5)
	if not _normals.is_empty():
		_normals.append((_normals[a] + _normals[b]).normalized())
	if not _uv.is_empty():
		_uv.append((_uv[a] + _uv[b]) * 0.5)
	if not _uv2.is_empty():
		_uv2.append((_uv2[a] + _uv2[b]) * 0.5)
	if not _colors.is_empty():
		_colors.append(_colors[a].lerp(_colors[b], 0.5))
	if not _tangents.is_empty():
		_append_tangent(a, b)
	_midpoints[edge] = _points.size() - 1
	return _points.size() - 1


func _append_tangent(a: int, b: int) -> void:
	var first := _tangent(a)
	var middle := (first + _tangent(b)).normalized()
	if middle == Vector3.ZERO:
		middle = first
	_tangents.append_array([middle.x, middle.y, middle.z, _tangents[a * TANGENT_FLOATS + 3]])


func _tangent(i: int) -> Vector3:
	var at := i * TANGENT_FLOATS
	return Vector3(_tangents[at], _tangents[at + 1], _tangents[at + 2])


func _bend_slice() -> void:
	var last := mini(_cursor + SLICE, _points.size())
	var has_normals := not _normals.is_empty()
	var has_tangents := not _tangents.is_empty()
	var sunk := Vector3(0.0, _radius, 0.0)
	for i in range(_cursor, last):
		var flat := _points[i]
		var axes := Maths.polar_axes(flat)
		var turned := Maths.bend_frame(flat, _radius) * axes
		_points[i] = turned * Vector3(0.0, _radius + flat.y, 0.0) - sunk
		if not has_normals:
			continue
		var stretch := Maths.bend_stretch(flat, _radius)
		var level := (_normal_in * _normals[i]) * axes / stretch
		_normals[i] = (_normal_out * (turned * level)).normalized()
		if has_tangents:
			_bend_tangent(i, turned, axes, stretch)
	_cursor = last
	if last == _points.size():
		_cursor = 0
		_phase = FACING if _wants_faces else DONE


func _bend_tangent(i: int, turned: Basis, axes: Basis, stretch: Vector3) -> void:
	var level := (_to_seat.basis * _tangent(i)) * axes * stretch
	var bent := (_tangent_out * (turned * level)).normalized()
	var at := i * TANGENT_FLOATS
	_tangents[at] = bent.x
	_tangents[at + 1] = bent.y
	_tangents[at + 2] = bent.z


# Lists the bent triangles corner by corner, in the surface's own frame.
func _face_slice() -> void:
	if _cursor == 0:
		_points = _to_seat.affine_inverse() * _points
		_to_seat = Transform3D.IDENTITY
	var count := _indices.size() if not _indices.is_empty() else _points.size()
	var last := mini(_cursor + SLICE * 3, count)
	for i in range(_cursor, last):
		_faces.append(_points[_indices[i]] if not _indices.is_empty() else _points[i])
	_cursor = last
	if last == count:
		_phase = DONE
