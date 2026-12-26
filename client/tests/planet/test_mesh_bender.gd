# Checks the bender on generated meshes: positions against the closed form, normals, collision.
extends "res://tests/planet/planet_test.gd"

const Frame := preload("res://src/planet/surface_frame.gd")
const Maths := preload("res://src/planet/bend_maths.gd")
const Bender := preload("res://src/planet/mesh_bender.gd")
const RADIUS := 637.494
const CENTER := Vector3(0.0, -RADIUS, 0.0)
const MAX_EDGE := 6.0
const SLACK := 0.004
const UNIT_SLACK := 1e-4
const SQUARE_SLACK := 2e-3
const LIFT := Vector3(0, 2.5, 0)
const SAMPLES := 200


func run() -> void:
	at_least = 6000
	_check_closed_form()
	_check_jacobian()
	_check_plane()
	_check_nested_box()
	_check_trimesh_collision()
	_check_other_collision()
	_check_shapes()
	_report_bend_speed()
	_report_bisect_speed()


func _check_closed_form() -> void:
	for flat in [Vector3(0, 0, 0), Vector3(0, 9, 0), Vector3(40, 0, 0), Vector3(-120, 15, 260),
			Vector3(3, -2, -700)]:
		var bent := Maths.bend_point(flat, RADIUS)
		var expected := Frame.point(CENTER, RADIUS, Basis.IDENTITY, flat)
		check.near(bent.distance_to(expected), 0.0, "the bend is the exponential map at %s" % flat,
				SLACK)
		check.near((bent - CENTER).length(), RADIUS + flat.y, "height is kept at %s" % flat, SLACK)


# Bends loose points that each carry a normal and a tangent, and holds what comes out against
# finite differences of the map: a normal stays square to its surface, a tangent stays in it.
func _check_jacobian() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var arrays := _loose_points(random)
	var source := ArrayMesh.new()
	source.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var root := Node3D.new()
	var instance := _instance(root, source, Transform3D.IDENTITY)
	Bender.new(root, RADIUS, {"max_edge": 0.0}).run()
	var bent := instance.mesh.surface_get_arrays(0)
	for i in range(0, SAMPLES * 3, 3):
		_check_carried(arrays[Mesh.ARRAY_VERTEX][i], arrays[Mesh.ARRAY_NORMAL][i],
				_tangent(arrays, i), bent[Mesh.ARRAY_NORMAL][i], _tangent(bent, i))
	root.free()


# Where the bend carries a short step along a direction at a flat point, as a unit vector.
func _pushed(flat: Vector3, along: Vector3) -> Vector3:
	var ahead := Maths.bend_point(flat + along * 0.5, RADIUS)
	return (ahead - Maths.bend_point(flat - along * 0.5, RADIUS)).normalized()


func _tangent(arrays: Array, vertex: int) -> Vector3:
	var floats: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	return Vector3(floats[vertex * 4], floats[vertex * 4 + 1], floats[vertex * 4 + 2])


# Mesh arrays of degenerate triangles: each is one random point with a random normal and tangent.
func _loose_points(random: RandomNumberGenerator) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	for i in SAMPLES:
		var point := Vector3(random.randf_range(-300, 300), random.randf_range(-5, 60),
				random.randf_range(-300, 300))
		var normal := Vector3(random.randf_range(-1, 1), random.randf_range(-1, 1),
				random.randf_range(-1, 1)).normalized()
		var tangent := normal.cross(Vector3(0.3, 0.9, -0.2)).normalized()
		for corner in 3:
			points.append(point)
			normals.append(normal)
			tangents.append_array([tangent.x, tangent.y, tangent.z, 1.0])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	return arrays


func _check_carried(flat: Vector3, normal: Vector3, tangent: Vector3, bent_normal: Vector3,
		bent_tangent: Vector3) -> void:
	check.near(bent_normal.length(), 1.0, "bent normal is unit length", UNIT_SLACK)
	for along: Vector3 in [tangent, normal.cross(tangent)]:
		check.near(bent_normal.dot(_pushed(flat, along)), 0.0,
				"bent normal is square to the bent surface", SQUARE_SLACK)
	check.near(bent_tangent.dot(_pushed(flat, tangent)), 1.0,
			"bent tangent follows the bent surface", SQUARE_SLACK)
	check.ok(bent_normal.dot(Maths.bend_frame(flat, RADIUS) * normal) > 0.9,
			"bent normal keeps its side")


func _check_plane() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(240, 60)
	plane.subdivide_width = 3
	plane.subdivide_depth = 1
	var root := Node3D.new()
	var instance := _instance(root, plane, Transform3D(Basis.IDENTITY, LIFT))
	var job := Bender.new(root, RADIUS, {"max_edge": MAX_EDGE})
	job.run()
	check.ok(instance.mesh != plane and instance.mesh is ArrayMesh, "the bend works on a copy")
	check.ok(job.record[instance] == plane, "the flat mesh is remembered")
	var bent := instance.mesh.surface_get_arrays(0)
	var authored: PackedVector3Array = plane.get_mesh_arrays()[Mesh.ARRAY_VERTEX]
	check.ok(bent[Mesh.ARRAY_VERTEX].size() > authored.size(), "long edges were bisected")
	check.same(bent[Mesh.ARRAY_VERTEX].size(), job.vertex_count, "the job counts its vertices")
	_check_floor(bent, authored)
	_check_triangles(bent, Transform3D(Basis.IDENTITY, LIFT))
	Bender.unbend(job.record)
	check.ok(instance.mesh == plane, "unbend puts the flat mesh back")
	root.free()


# A bent floor: authored vertices land on the closed form, every vertex keeps its height.
func _check_floor(bent: Array, authored: PackedVector3Array) -> void:
	var points: PackedVector3Array = bent[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = bent[Mesh.ARRAY_NORMAL]
	for i in authored.size():
		var expected := Frame.point(CENTER, RADIUS, Basis.IDENTITY, authored[i] + LIFT) - LIFT
		check.near(points[i].distance_to(expected), 0.0,
				"authored vertex %d lands on the closed form" % i, SLACK)
	for i in points.size():
		var seated := points[i] + LIFT
		var height := (seated - CENTER).length() - RADIUS
		check.near(height, LIFT.y, "every vertex keeps its height", SLACK)
		check.near(normals[i].length(), 1.0, "normal is unit length", UNIT_SLACK)
		check.ok(normals[i].dot((seated - CENTER).normalized()) > 0.9999,
				"a floor's normal points away from the centre")


# Every triangle is short enough to follow the curve and still faces the way its normals say.
func _check_triangles(arrays: Array, to_seat: Transform3D) -> void:
	var points: PackedVector3Array = to_seat * arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var longest := 0.0
	var flipped := 0
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var b := points[indices[i + 1]]
		var c := points[indices[i + 2]]
		longest = maxf(longest, maxf(_level_span(a, b), maxf(_level_span(b, c), _level_span(c, a))))
		# Godot's front faces wind clockwise, so the geometric normal is (c - a) x (b - a).
		if (c - a).cross(b - a).dot(to_seat.basis * normals[indices[i]]) <= 0.0:
			flipped += 1
	check.ok(longest <= MAX_EDGE + 0.01, "no level edge is longer than the limit (%.3f)" % longest)
	check.same(flipped, 0, "triangles facing against their normals")


# How far apart two bent points were on the flat, leaving height out.
func _level_span(a: Vector3, b: Vector3) -> float:
	var first := Frame.unproject(CENTER, RADIUS, Basis.IDENTITY, a)
	var second := Frame.unproject(CENTER, RADIUS, Basis.IDENTITY, b)
	return Vector2(first.x - second.x, first.z - second.z).length()


# A box inside a turned, moved and unevenly scaled parent: walls stay plumb, the top stays level.
func _check_nested_box() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(30, 8, 12)
	var root := Node3D.new()
	var wing := Node3D.new()
	wing.transform = Transform3D(Basis(Vector3.UP, 0.6).scaled(Vector3(1.5, 1.0, 0.8)),
			Vector3(90, 0, -40))
	root.add_child(wing)
	var to_seat := wing.transform * Transform3D(Basis.IDENTITY, Vector3(0, 4, 0))
	var instance := _instance(wing, box, Transform3D(Basis.IDENTITY, Vector3(0, 4, 0)))
	Bender.new(root, RADIUS, {"max_edge": MAX_EDGE}).run()
	var bent := instance.mesh.surface_get_arrays(0)
	_check_box_vertices(bent, to_seat, box.size.y)
	_check_triangles(bent, to_seat)
	root.free()


func _check_box_vertices(bent: Array, to_seat: Transform3D, tall: float) -> void:
	var points: PackedVector3Array = to_seat * bent[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = bent[Mesh.ARRAY_NORMAL]
	var normal_out := to_seat.basis.inverse().transposed()
	for i in points.size():
		var up := (points[i] - CENTER).normalized()
		var height := (points[i] - CENTER).length() - RADIUS
		check.ok(height > -SLACK and height < tall + SLACK, "box vertex stays within its height")
		check.near(normals[i].length(), 1.0, "box normal is unit length", UNIT_SLACK)
		var lean := absf((normal_out * normals[i]).normalized().dot(up))
		check.ok(lean < 0.002 or lean > 0.998,
				"a wall's normal stays level and a roof's stays plumb (%.4f)" % lean)


func _check_trimesh_collision() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	var root := Node3D.new()
	var instance := _instance(root, plane, Transform3D.IDENTITY)
	Bender.new(root, RADIUS, {"max_edge": MAX_EDGE, "collision": Bender.COLLISION_TRIMESH}).run()
	var body := instance.get_node_or_null(Bender.BODY_NAME) as StaticBody3D
	check.ok(body != null, "a bent mesh without collision gets a body")
	if body != null:
		check.ok(body.collision_layer == 1 and body.collision_mask == 0,
				"the body is on the world layer only")
		var faces := collision_faces(body)
		check.ok(faces == mesh_faces(instance.mesh),
				"collision triangles are the bent mesh's triangles")
		check.ok(faces.size() > plane.get_faces().size(), "collision was built after bisecting")
	root.free()


func _check_other_collision() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	var flat_root := Node3D.new()
	var flat_instance := _instance(flat_root, plane, Transform3D.IDENTITY)
	Bender.new(flat_root, 0.0, {"collision": Bender.COLLISION_TRIMESH}).run()
	check.ok(flat_instance.mesh == plane, "a radius of 0 leaves the mesh flat")
	check.ok(collision_faces(flat_instance.get_node(Bender.BODY_NAME)) == mesh_faces(plane),
			"a flat scene is made solid from its own triangles")
	flat_root.free()
	var hull_root := Node3D.new()
	var hull_instance := _instance(hull_root, plane, Transform3D.IDENTITY)
	Bender.new(hull_root, RADIUS, {"collision": Bender.COLLISION_CONVEX}).run()
	var hull := hull_instance.get_node(Bender.BODY_NAME).get_child(0) as CollisionShape3D
	check.ok(hull.shape is ConvexPolygonShape3D, "convex collision on request")
	hull_root.free()


# Rigid shapes are moved whole while small, rebuilt as bent trimeshes when large, and reported.
func _check_shapes() -> void:
	var root := Node3D.new()
	var body := StaticBody3D.new()
	root.add_child(body)
	var small := _shape(body, BoxShape3D.new(), Vector3(150, 1, 0))
	(small.shape as BoxShape3D).size = Vector3(2, 2, 2)
	var large := _shape(body, BoxShape3D.new(), Vector3(0, 1, 0))
	(large.shape as BoxShape3D).size = Vector3(160, 2, 20)
	var ball := _shape(body, SphereShape3D.new(), Vector3(-200, 3, 90))
	var mesh_shape := _shape(body, PlaneMesh.new().create_trimesh_shape(), Vector3(60, 0, 60))
	var marker := Marker3D.new()
	marker.position = Vector3(250, 0, 0)
	root.add_child(marker)
	var job := Bender.new(root, RADIUS,
			{"max_edge": MAX_EDGE, "reseat": true, "collision": Bender.COLLISION_TRIMESH})
	job.run()
	_check_small_box(small)
	check.ok(large.shape is ConcavePolygonShape3D, "a large box is rebuilt as a bent trimesh")
	check.ok("\n".join(job.report).contains("BoxShape3D rebuilt"), "the rebuilt box is reported")
	check.ok(ball.shape is SphereShape3D, "a ball stays a ball")
	check.ok(not ball.position.is_equal_approx(Vector3(-200, 3, 90)), "a ball is moved, not left")
	check.ok(mesh_shape.shape is ConcavePolygonShape3D
			and mesh_shape.shape.get_faces() != PlaneMesh.new().get_faces(),
			"an authored trimesh is bent")
	check.near((marker.position - CENTER).length(), RADIUS, "a marker is carried onto the curve",
			SLACK)
	check.ok(not body.has_node(Bender.BODY_NAME), "a scene with its own collision gets no body")
	Bender.unbend(job.record)
	check.ok(small.position.is_equal_approx(Vector3(150, 1, 0)) and large.shape is BoxShape3D,
			"unbend restores shapes and places")
	check.ok(marker.position.is_equal_approx(Vector3(250, 0, 0)), "unbend restores the marker")
	root.free()


func _check_small_box(small: CollisionShape3D) -> void:
	var landed := Maths.bend_point(Vector3(150, 1, 0), RADIUS)
	check.ok(small.shape is BoxShape3D, "a small box stays a box")
	check.near(small.position.distance_to(landed), 0.0, "a small box is moved onto the curve",
			SLACK)
	check.near(small.basis.y.dot((small.position - CENTER).normalized()), 1.0,
			"a small box stands plumb where it lands", UNIT_SLACK)


func _report_bend_speed() -> void:
	var grid := PlaneMesh.new()
	grid.size = Vector2(200, 200)
	grid.subdivide_width = 199
	grid.subdivide_depth = 199
	var source := ArrayMesh.new()
	source.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, grid.get_mesh_arrays())
	var root := Node3D.new()
	_instance(root, source, Transform3D.IDENTITY)
	var started := Time.get_ticks_usec()
	var job := Bender.new(root, RADIUS, {"max_edge": MAX_EDGE})
	job.run()
	var msec := (Time.get_ticks_usec() - started) / 1000.0
	print("bend speed: %d vertices with normals and tangents in %.1f ms = %.2f ms per 10,000"
			% [job.vertex_count, msec, msec / job.vertex_count * 10000.0])
	root.free()


func _report_bisect_speed() -> void:
	var coarse := PlaneMesh.new()
	coarse.size = Vector2(400, 400)
	var root := Node3D.new()
	_instance(root, coarse, Transform3D.IDENTITY)
	var started := Time.get_ticks_usec()
	var job := Bender.new(root, RADIUS, {"max_edge": 4.0})
	job.run()
	var msec := (Time.get_ticks_usec() - started) / 1000.0
	print("bisect and bend: 4 vertices grew to %d in %.1f ms = %.2f ms per 10,000 made"
			% [job.vertex_count, msec, msec / job.vertex_count * 10000.0])
	root.free()


func _instance(parent: Node3D, mesh: Mesh, at: Transform3D) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.transform = at
	parent.add_child(instance)
	return instance


func _shape(body: Node3D, shape: Shape3D, at: Vector3) -> CollisionShape3D:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	body.add_child(node)
	return node
