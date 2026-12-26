# Bends a dense generated hall, a little each frame as the game does, and checks every vertex.
extends "res://tests/planet/planet_test.gd"

const Bender := preload("res://src/planet/mesh_bender.gd")
const RADIUS := 637.494
const CENTER := Vector3(0.0, -RADIUS, 0.0)
const MAX_EDGE := 6.0
const HEIGHT_SLACK := 0.004
const UNIT_SLACK := 1e-3
# The hall reaches 90 m from its middle, where the ground has turned 0.14 radians.
const MOST_TURN := 0.25
const WALL_THICKNESS := 0.4

var _worst_height := 0.0
var _worst_length := 0.0
var _worst_turn := 0.0


func run() -> void:
	at_least = 40
	var hall := _hall()
	root.add_child(hall)
	var instance: MeshInstance3D = hall.get_child(0)
	var authored := instance.mesh
	var settings := {"max_edge": MAX_EDGE, "collision": Bender.COLLISION_TRIMESH}
	var job := Bender.new(hall, RADIUS, settings)
	await _step_to_the_end(job, authored)
	_check_bend(instance, authored, job)
	Bender.unbend(job.record)
	check.ok(instance.mesh == authored, "unbend returns the very same flat mesh")
	hall.queue_free()


func _step_to_the_end(job: Bender, authored: Mesh) -> void:
	var started := Time.get_ticks_usec()
	var frames := 0
	var longest := 0
	while not job.is_done():
		var frame_started := Time.get_ticks_usec()
		job.step()
		longest = maxi(longest, Time.get_ticks_usec() - frame_started)
		frames += 1
		await process_frame
	print("dense bend: %d flat vertices became %d over %d frames in %.2f s; longest slice %.1f ms"
			% [_vertex_count(authored), job.vertex_count, frames,
			(Time.get_ticks_usec() - started) / 1e6, longest / 1000.0])


func _check_bend(instance: MeshInstance3D, authored: Mesh, job: Bender) -> void:
	check.ok(instance.mesh != authored, "the hall is bent on a copy")
	check.same(instance.mesh.get_surface_count(), authored.get_surface_count(),
			"every material region survives")
	for surface in authored.get_surface_count():
		var material := authored.surface_get_material(surface)
		check.ok(instance.mesh.surface_get_material(surface) == material, "materials stay attached")
		_measure_surface(authored.surface_get_arrays(surface),
				instance.mesh.surface_get_arrays(surface))
	var faces := collision_faces(instance.get_node(Bender.BODY_NAME))
	check.ok(faces == mesh_faces(instance.mesh), "collision is the bent mesh's own triangles")
	check.ok(_worst_height < HEIGHT_SLACK,
			"every authored vertex keeps its height above the ground (worst %.5f)" % _worst_height)
	check.ok(_worst_length < UNIT_SLACK, "every normal is unit length (worst %.5f)" % _worst_length)
	check.ok(_worst_turn < MOST_TURN,
			"no normal turns further than the ground does under the hall (%.3f rad)" % _worst_turn)
	check.ok(job.vertex_count > _vertex_count(authored), "long walls were bisected")
	print("dense bend: %d surfaces, worst height error %.5f m" % [authored.get_surface_count(),
			_worst_height])


# Holds one surface before and after against each other and keeps the worst of each error.
func _measure_surface(before: Array, after: Array) -> void:
	var old_points: PackedVector3Array = before[Mesh.ARRAY_VERTEX]
	var new_points: PackedVector3Array = after[Mesh.ARRAY_VERTEX]
	var old_normals: PackedVector3Array = before[Mesh.ARRAY_NORMAL]
	var new_normals: PackedVector3Array = after[Mesh.ARRAY_NORMAL]
	check.ok(after[Mesh.ARRAY_TEX_UV].slice(0, old_points.size()) == before[Mesh.ARRAY_TEX_UV],
			"texture coordinates stay attached")
	for i in old_points.size():
		var height := (new_points[i] - CENTER).length() - RADIUS
		_worst_height = maxf(_worst_height, absf(height - old_points[i].y))
		_worst_turn = maxf(_worst_turn, old_normals[i].angle_to(new_normals[i]))
	for normal in new_normals:
		_worst_length = maxf(_worst_length, absf(normal.length() - 1.0))


func _vertex_count(mesh: Mesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		count += mesh.surface_get_array_len(surface)
	return count


# A flat-authored hall in one mesh of many surfaces: fine floors and a dome with many vertices,
# long thin walls with few, and rows of columns and towers.
func _hall() -> Node3D:
	var mesh := ArrayMesh.new()
	_add(mesh, _plane(Vector2(180, 160), Vector2i(300, 280)), Vector3(0, 0.15, 0))
	_add(mesh, _plane(Vector2(150, 120), Vector2i(220, 180)), Vector3(0, 18, 0))
	for side in [-1.0, 1.0]:
		_add(mesh, _box(Vector3(180, 18, WALL_THICKNESS)), Vector3(0, 9, side * 80.0))
		_add(mesh, _box(Vector3(WALL_THICKNESS, 18, 160)), Vector3(side * 90.0, 9, 0))
		_add(mesh, _round(1.5, 60.0, 48, 24), Vector3(side * 88.0, 30, side * 78.0))
		_add(mesh, _round(1.5, 60.0, 48, 24), Vector3(side * 88.0, 30, side * -78.0))
	for column in 8:
		_add(mesh, _round(1.2, 18.0, 64, 32), Vector3(column * 20.0 - 70.0, 9, 40))
	var dome := SphereMesh.new()
	dome.radius = 30.0
	dome.height = 60.0
	dome.radial_segments = 256
	dome.rings = 128
	_add(mesh, dome.get_mesh_arrays(), Vector3(0, 18, 0))
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var hall := Node3D.new()
	hall.add_child(instance)
	return hall


func _add(mesh: ArrayMesh, arrays: Array, at: Vector3) -> void:
	arrays[Mesh.ARRAY_VERTEX] = Transform3D(Basis.IDENTITY, at) * arrays[Mesh.ARRAY_VERTEX]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, StandardMaterial3D.new())


func _plane(size: Vector2, cells: Vector2i) -> Array:
	var plane := PlaneMesh.new()
	plane.size = size
	plane.subdivide_width = cells.x
	plane.subdivide_depth = cells.y
	return plane.get_mesh_arrays()


func _box(size: Vector3) -> Array:
	var box := BoxMesh.new()
	box.size = size
	return box.get_mesh_arrays()


func _round(radius: float, height: float, around: int, rings: int) -> Array:
	var column := CylinderMesh.new()
	column.top_radius = radius
	column.bottom_radius = radius
	column.height = height
	column.radial_segments = around
	column.rings = rings
	return column.get_mesh_arrays()
