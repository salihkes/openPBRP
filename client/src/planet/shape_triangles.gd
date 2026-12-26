# The triangles that stand in for a collision shape when it has to be bent.
extends RefCounted


# Mesh arrays of a shape's surface, or nothing for shapes that have none.
static func of(shape: Shape3D) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	if shape is ConcavePolygonShape3D:
		arrays[Mesh.ARRAY_VERTEX] = shape.get_faces()
		return arrays
	var stand_in := _stand_in(shape)
	return stand_in.get_mesh_arrays() if stand_in != null else []


# How far ground of this radius falls away under the widest span of these vertices.
static func sag(arrays: Array, to_seat: Transform3D, radius: float) -> float:
	var points: PackedVector3Array = to_seat * arrays[Mesh.ARRAY_VERTEX]
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for point in points:
		low = low.min(Vector2(point.x, point.z))
		high = high.max(Vector2(point.x, point.z))
	return (high - low).length_squared() / (8.0 * radius)


static func _stand_in(shape: Shape3D) -> PrimitiveMesh:
	var mesh: PrimitiveMesh = null
	if shape is BoxShape3D:
		mesh = BoxMesh.new()
		mesh.size = shape.size
	elif shape is SphereShape3D:
		mesh = SphereMesh.new()
		mesh.radius = shape.radius
		mesh.height = shape.radius * 2.0
	elif shape is CapsuleShape3D:
		mesh = CapsuleMesh.new()
		mesh.radius = shape.radius
		mesh.height = shape.height
	elif shape is CylinderShape3D:
		mesh = CylinderMesh.new()
		mesh.top_radius = shape.radius
		mesh.bottom_radius = shape.radius
		mesh.height = shape.height
	return mesh
