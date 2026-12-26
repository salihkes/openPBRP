# Walls from the open edge of a platform down into the ground, so a plaza never hangs over a slope.
extends RefCounted

const WORLD_LAYER := 1
const SINK := 0.3
const SHALLOWEST := 0.01
const WELD := 1000.0
const NODE_NAME := "Foundation"


# Builds the walls under a platform's mesh as its child, or returns null when nothing overhangs.
static func build(platform: MeshInstance3D, planet: Node3D) -> MeshInstance3D:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var walls := 0
	for surface in platform.mesh.get_surface_count():
		for edge: PackedVector3Array in _open_edges(platform.mesh.surface_get_arrays(surface)):
			walls += _add_wall(builder, edge, platform, planet)
	if walls == 0:
		return null
	builder.generate_normals()
	var support := MeshInstance3D.new()
	support.name = NODE_NAME
	support.mesh = builder.commit()
	support.material_override = platform.get_active_material(0)
	support.add_child(_body(support.mesh))
	platform.add_child(support)
	return support


# The edges that belong to one triangle only, each as its two end points.
static func _open_edges(arrays: Array) -> Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null \
		else PackedInt32Array(range(points.size()))
	var uses := {}
	var ends := {}
	for i in range(0, indices.size() - 2, 3):
		for side in 3:
			var a := points[indices[i + side]]
			var b := points[indices[i + (side + 1) % 3]]
			var edge := _edge_key(a, b)
			uses[edge] = uses.get(edge, 0) + 1
			ends[edge] = PackedVector3Array([a, b])
	var open := []
	for edge: Variant in uses:
		if uses[edge] == 1:
			open.append(ends[edge])
	return open


static func _edge_key(a: Vector3, b: Vector3) -> Array:
	var first := Vector3i((a * WELD).round())
	var second := Vector3i((b * WELD).round())
	return [first, second] if first < second else [second, first]


# Adds one wall, seen from both sides; returns how many it added.
static func _add_wall(builder: SurfaceTool, edge: PackedVector3Array, platform: MeshInstance3D,
		planet: Node3D) -> int:
	var low_a := _footing(edge[0], platform, planet)
	var low_b := _footing(edge[1], platform, planet)
	if maxf(edge[0].distance_to(low_a), edge[1].distance_to(low_b)) < SHALLOWEST:
		return 0
	for point: Vector3 in [edge[0], edge[1], low_b, edge[0], low_b, low_a,
			edge[1], edge[0], low_b, low_b, edge[0], low_a]:
		builder.add_vertex(point)
	return 1


# The point under a platform vertex just below the ground, in the platform's own frame.
static func _footing(point: Vector3, platform: MeshInstance3D, planet: Node3D) -> Vector3:
	var from_centre := planet.to_local(platform.to_global(point))
	var direction := from_centre.normalized()
	var depth := minf(from_centre.length(), planet.surface_radius(direction) - SINK)
	return platform.to_local(planet.to_global(direction * depth))


static func _body(mesh: Mesh) -> StaticBody3D:
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	var body := StaticBody3D.new()
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	body.add_child(shape)
	return body
