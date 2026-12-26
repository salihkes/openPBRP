# Shared plumbing of the planet tests: runs the body, then reports through the common counter.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")

var check := Checks.new()
# The fewest checks a full run makes; a test sets it so that stopping early cannot pass.
var at_least := 1


func _initialize() -> void:
	_begin.call_deferred()


# The test itself; override it.
func run() -> void:
	pass


# A mesh's triangles corner by corner, exactly as its vertex buffers hold them.
func mesh_faces(mesh: Mesh) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if arrays[Mesh.ARRAY_INDEX] == null:
			faces.append_array(points)
			continue
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			faces.append(points[index])
	return faces


# Every triangle of the collision shapes generated under a mesh instance.
func collision_faces(body: Node) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for shape: CollisionShape3D in body.get_children():
		faces.append_array(shape.shape.get_faces())
	return faces


func _begin() -> void:
	await run()
	check.finish(self, get_script().resource_path.get_file(), at_least)
