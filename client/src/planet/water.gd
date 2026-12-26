# The sea and the lakes as plain meshes for another module to shade, and where each one lies.
@tool
extends Node3D

signal surface_added(surface: MeshInstance3D)
signal built

const Cube := preload("res://src/planet/cube_sphere.gd")
const Budget := preload("res://src/core/frame_budget.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const GROUP := "water_surface"
const PATCH_CELLS := 32
const NO_LAKE := -INF
# A lake run is [row, first column, count, level]; a sloped one adds the levels along both edges.
const FLAT_RUN := 4
const SLOPED_RUN := 6

var radius := 1.0
# Metres of ground per metre of the atlas's heights.
var scale_metres := 1.0

var _sea_cells := 0
var _sea: Array[PackedByteArray] = []
var _lake_cells := 0
var _lake_runs: Array = []
var _lake_levels := {}
var _lattice := PackedVector3Array()
var _full_patch := PackedInt32Array()
var _pending: Array[Callable] = []
var _lake_arrays: Array = []


# Reads the water listing; false if it is missing or malformed.
func open(path: String) -> bool:
	var listing := JsonFile.read(path)
	_sea_cells = int(listing.get("sea_cells", 0))
	_lake_cells = int(listing.get("lake_cells", 0))
	if not _are_sizes_sane() or not _adopt_sea(listing.get("sea")):
		return false
	return _adopt_lakes(listing.get("lakes"))


# Queues every water mesh for building, a little each frame.
func build() -> void:
	for child in get_children(true):
		child.queue_free()
	_pending.clear()
	_lake_arrays = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
	_lattice = _unit_lattice()
	_full_patch = _patch_indices(func(_x: int, _y: int) -> bool: return true)
	var per_side := _sea_cells / PATCH_CELLS
	for face in Cube.FACE_COUNT:
		for at in per_side * per_side:
			_pending.append(_build_sea_patch.bind(face, at % per_side, at / per_side))
		for run: Array in _lake_runs[face]:
			_pending.append(_extend_lakes.bind(face, run))
	_pending.append(_finish_lakes)
	set_process(true)


func is_built() -> bool:
	return _pending.is_empty()


# The water's own datum around a direction in metres: a lake's level, otherwise the sea's zero.
func level(dir: Vector3) -> float:
	var lake := _lake_level(dir)
	return 0.0 if lake == NO_LAKE else lake


# Distance from the centre to the water surface above ground_radius, or 0 where it is dry.
func surface_radius(dir: Vector3, ground_radius: float) -> float:
	var lake := _lake_level(dir)
	if lake != NO_LAKE:
		return radius + lake if radius + lake > ground_radius else 0.0
	return radius if ground_radius < radius and is_sea(dir) else 0.0


func is_sea(dir: Vector3) -> bool:
	var at := Cube.locate(dir)
	var column := mini(int(at.x * _sea_cells), _sea_cells - 1)
	var row := mini(int(at.y * _sea_cells), _sea_cells - 1)
	return _is_wet(int(at.z), column, row)


func _process(_delta: float) -> void:
	while not _pending.is_empty() and Budget.remains():
		_pending.pop_front().call()
	if _pending.is_empty():
		set_process(false)
		built.emit()


func _are_sizes_sane() -> bool:
	return (_sea_cells >= PATCH_CELLS and _sea_cells <= 512 and _sea_cells % PATCH_CELLS == 0
		and _lake_cells >= 1 and _lake_cells <= 1024)


func _adopt_sea(faces: Variant) -> bool:
	if not faces is Array or faces.size() != Cube.FACE_COUNT:
		return false
	_sea.clear()
	for rows: Variant in faces:
		if not rows is Array or rows.size() != _sea_cells or not rows.all(_is_sea_row):
			return false
		var bits := PackedByteArray()
		for row: String in rows:
			bits.append_array(row.hex_decode())
		_sea.append(bits)
	return true


func _is_sea_row(row: Variant) -> bool:
	return row is String and row.length() == _sea_cells / 4 and row.is_valid_hex_number()


func _adopt_lakes(faces: Variant) -> bool:
	if not faces is Array or faces.size() != Cube.FACE_COUNT:
		return false
	_lake_runs = faces
	_lake_levels.clear()
	for face in Cube.FACE_COUNT:
		if not faces[face] is Array or not faces[face].all(_adopt_run.bind(face)):
			return false
	return true


func _adopt_run(run: Variant, face: int) -> bool:
	if not run is Array or run.size() not in [FLAT_RUN, SLOPED_RUN]:
		return false
	var row := int(run[0])
	var first := int(run[1])
	var count := int(run[2])
	if row < 0 or row >= _lake_cells or first < 0 or count < 1 or first + count > _lake_cells:
		return false
	if run.size() == SLOPED_RUN and not _valid_edges(run, count):
		return false
	for column in range(first, first + count):
		var key := _lake_key(face, column, row)
		if run.size() == FLAT_RUN:
			_lake_levels[key] = float(run[3])
		else:
			var i := column - first
			_lake_levels[key] = Vector4(run[4][i], run[4][i + 1], run[5][i], run[5][i + 1])
	return true


func _valid_edges(run: Array, count: int) -> bool:
	for edge in [run[4], run[5]]:
		if not edge is Array or edge.size() != count + 1:
			return false
		if not edge.all(_valid_level):
			return false
	return true


func _valid_level(height: Variant) -> bool:
	return typeof(height) in [TYPE_FLOAT, TYPE_INT] and is_finite(height)


func _lake_key(face: int, column: int, row: int) -> int:
	return face << 24 | row << 12 | column


func _lake_level(dir: Vector3) -> float:
	var at := Cube.locate(dir)
	var column := mini(int(at.x * _lake_cells), _lake_cells - 1)
	var row := mini(int(at.y * _lake_cells), _lake_cells - 1)
	var found: Variant = _lake_levels.get(_lake_key(int(at.z), column, row))
	if found is Vector4:
		# Use the same diagonal as the triangles on the river mesh.
		var x := at.x * _lake_cells - column
		var y := at.y * _lake_cells - row
		var h: Vector4 = found
		if x > y:
			return ((1.0 - x) * h.x + (x - y) * h.y + y * h.w) * scale_metres
		return ((1.0 - y) * h.x + (y - x) * h.z + x * h.w) * scale_metres
	return NO_LAKE if found == null else found * scale_metres


func _is_wet(face: int, column: int, row: int) -> bool:
	var bytes_per_row := _sea_cells / 8
	var byte := _sea[face][row * bytes_per_row + bytes_per_row - 1 - (column >> 3)]
	return byte >> (column & 7) & 1 == 1


# Unit directions of every cell corner of a face, before the face's own turn is applied.
func _unit_lattice() -> PackedVector3Array:
	var slants := PackedFloat32Array()
	for i in _sea_cells + 1:
		slants.append(tan((float(i) / _sea_cells * 2.0 - 1.0) * Cube.QUARTER))
	var lattice := PackedVector3Array()
	for row in _sea_cells + 1:
		for column in _sea_cells + 1:
			lattice.append(Vector3(slants[column], slants[row], 1.0).normalized())
	return lattice


func _build_sea_patch(face: int, patch_x: int, patch_y: int) -> void:
	var first_column := patch_x * PATCH_CELLS
	var first_row := patch_y * PATCH_CELLS
	var wet := func(x: int, y: int) -> bool: return _is_wet(face, first_column + x, first_row + y)
	var indices := _full_patch if _is_patch_full(wet) else _patch_indices(wet)
	if indices.is_empty():
		return
	var normals := PackedVector3Array()
	for row in PATCH_CELLS + 1:
		var start := (first_row + row) * (_sea_cells + 1) + first_column
		normals.append_array(_lattice.slice(start, start + PATCH_CELLS + 1))
	normals = Transform3D(Cube.AXES[face], Vector3.ZERO) * normals
	var vertices := Transform3D(Basis.from_scale(Vector3.ONE * radius), Vector3.ZERO) * normals
	_add_surface("Sea_%d_%d_%d" % [face, patch_x, patch_y], vertices, normals, indices)


func _is_patch_full(wet: Callable) -> bool:
	for at in PATCH_CELLS * PATCH_CELLS:
		if not wet.call(at % PATCH_CELLS, at / PATCH_CELLS):
			return false
	return true


# Two outward-facing triangles for every cell of a patch that the test accepts.
func _patch_indices(wet: Callable) -> PackedInt32Array:
	var indices := PackedInt32Array()
	var stride := PATCH_CELLS + 1
	for at in PATCH_CELLS * PATCH_CELLS:
		var x := at % PATCH_CELLS
		var y := at / PATCH_CELLS
		if wet.call(x, y):
			var corner := y * stride + x
			indices.append_array([corner, corner + 1, corner + stride + 1,
				corner, corner + stride + 1, corner + stride])
	return indices


func _water_vertex(run: Array, column: int, row: int) -> float:
	if run.size() == FLAT_RUN:
		return radius + float(run[3]) * scale_metres
	var edge: Array = run[4 + row - int(run[0])]
	return radius + float(edge[column - int(run[1])]) * scale_metres


func _extend_lakes(face: int, run: Array) -> void:
	var vertices: PackedVector3Array = _lake_arrays[0]
	var normals: PackedVector3Array = _lake_arrays[1]
	var indices: PackedInt32Array = _lake_arrays[2]
	var first := vertices.size()
	var count := int(run[2])
	for row in [int(run[0]), int(run[0]) + 1]:
		for column in range(int(run[1]), int(run[1]) + count + 1):
			var dir := Cube.direction(face, float(column) / _lake_cells, float(row) / _lake_cells)
			normals.append(dir)
			vertices.append(dir * _water_vertex(run, column, row))
	for cell in count:
		var corner := first + cell
		var far := corner + count + 1
		indices.append_array([corner, corner + 1, far + 1, corner, far + 1, far])
	_lake_arrays = [vertices, normals, indices]


func _finish_lakes() -> void:
	if not _lake_arrays[2].is_empty():
		_add_surface("Lakes", _lake_arrays[0], _lake_arrays[1], _lake_arrays[2])
	_lake_arrays = []


func _add_surface(title: String, vertices: PackedVector3Array, normals: PackedVector3Array,
		indices: PackedInt32Array) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var surface := MeshInstance3D.new()
	surface.name = title
	surface.mesh = mesh
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.add_to_group(GROUP)
	add_child(surface, false, Node.INTERNAL_MODE_BACK)
	surface_added.emit(surface)
