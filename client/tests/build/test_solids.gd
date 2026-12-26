# Tests the part shapes: where rays meet them, their colliders' corners and their meshes.
extends SceneTree

const Check := preload("res://tests/support/checks.gd")
const Close := preload("res://tests/build/close.gd")
const Solids := preload("res://plugins/build/solids.gd")
const Pointer := preload("res://plugins/build/pointer.gd")
const Parts := preload("res://plugins/build/parts.gd")
const H := 0.5

var check := Check.new()


func _initialize() -> void:
	_test_block()
	_test_sphere()
	_test_cylinder()
	_test_wedge()
	_test_corner()
	_test_hulls_and_meshes()
	_test_meeting_a_placed_part()
	check.finish(self, "test_solids", 262)


func _hit(shape: String, from: Vector3, toward: Vector3, distance: float, normal: Vector3) -> void:
	var hit := Solids.ray(shape, from, toward.normalized())
	var label := "%s from %s toward %s" % [shape, from, toward]
	check.ok(not hit.is_empty(), label + " hits")
	if not hit.is_empty():
		_near(hit[0], distance, label + " distance")
		_near(hit[1], normal.normalized(), label + " normal")


func _miss(shape: String, from: Vector3, toward: Vector3) -> void:
	check.ok(Solids.ray(shape, from, toward.normalized()).is_empty(),
			"%s from %s toward %s misses" % [shape, from, toward])


func _test_block() -> void:
	_hit("block", Vector3(0, 3, 0), Vector3.DOWN, 2.5, Vector3.UP)
	_hit("block", Vector3(-4, 0.2, 0.1), Vector3.RIGHT, 3.5, Vector3.LEFT)
	_hit("block", Vector3(0.2, -0.3, 2), Vector3.FORWARD, 1.5, Vector3.BACK)
	_miss("block", Vector3(0.6, 3, 0), Vector3.DOWN)
	_miss("block", Vector3(0, 3, 0), Vector3.UP)
	_miss("block", Vector3(0, 0, 0), Vector3.UP)
	_miss("block", Vector3(2, 0.6, 0), Vector3.LEFT)


func _test_sphere() -> void:
	_hit("sphere", Vector3(0, 3, 0), Vector3.DOWN, 2.5, Vector3.UP)
	_hit("sphere", Vector3(3, 0, 0), Vector3.LEFT, 2.5, Vector3.RIGHT)
	_hit("sphere", Vector3(0.3, 3, 0), Vector3.DOWN, 3.0 - 0.4, Vector3(0.3, 0.4, 0))
	_miss("sphere", Vector3(0.45, 3, 0.45), Vector3.DOWN)
	_miss("sphere", Vector3(0, 0.1, 0), Vector3.DOWN)


func _test_cylinder() -> void:
	_hit("cylinder", Vector3(0, 3, 0), Vector3.DOWN, 2.5, Vector3.UP)
	_hit("cylinder", Vector3(0.4, 0, 3), Vector3.FORWARD, 2.5, Vector3.BACK)
	_hit("cylinder", Vector3(3, 0.2, 0.1), Vector3.LEFT, 2.5, Vector3.RIGHT)
	_hit("cylinder", Vector3(-3, 0, 0.3), Vector3.RIGHT, 2.5, Vector3.LEFT)
	_miss("cylinder", Vector3(0, 3, 0.45), Vector3(0, -1, 0.3))
	_miss("cylinder", Vector3(3, 0.4, 0.4), Vector3.LEFT)
	_miss("cylinder", Vector3(0.6, 3, 0), Vector3.DOWN)


# The wedge is tall at +z and slopes down to nothing at -z.
func _test_wedge() -> void:
	_hit("wedge", Vector3(0, 3, 0.25), Vector3.DOWN, 3.0 - 0.25, Vector3(0, 1, -1))
	_hit("wedge", Vector3(0, 3, -0.25), Vector3.DOWN, 3.0 + 0.25, Vector3(0, 1, -1))
	_hit("wedge", Vector3(0.1, 0.2, 3), Vector3.FORWARD, 2.5, Vector3.BACK)
	_hit("wedge", Vector3(0, -3, 0), Vector3.UP, 2.5, Vector3.DOWN)
	_hit("wedge", Vector3(3, -0.2, 0.3), Vector3.LEFT, 2.5, Vector3.RIGHT)
	_miss("wedge", Vector3(3, 0.2, -0.3), Vector3.LEFT)
	_miss("wedge", Vector3(0, 0.4, -3), Vector3.BACK * 0.1 + Vector3.UP)


# The corner wedge stands tallest over its +x, -z corner.
func _test_corner() -> void:
	_hit("corner", Vector3(0.4, 3, -0.4), Vector3.DOWN, 3.0 - 0.4, Vector3(0, 1, 1))
	_hit("corner", Vector3(3, 0.0, -0.3), Vector3.LEFT, 2.5, Vector3.RIGHT)
	_hit("corner", Vector3(0.3, 0.0, -3), Vector3.BACK, 2.5, Vector3.FORWARD)
	_hit("corner", Vector3(0, -3, 0), Vector3.UP, 2.5, Vector3.DOWN)
	_hit("corner", Vector3(-0.2, 3, 0.4), Vector3.DOWN, 3.4, Vector3(0, 1, 1))
	_hit("corner", Vector3(-0.4, 3, 0.2), Vector3.DOWN, 3.4, Vector3(-1, 1, 0))
	_miss("corner", Vector3(-0.4, 0.2, 3), Vector3.FORWARD)
	_miss("corner", Vector3(-3, 0.3, 0.3), Vector3.RIGHT)


func _test_hulls_and_meshes() -> void:
	for shape: String in Parts.SHAPES:
		var size := Vector3(2, 4, 6)
		var hull := Solids.hull(shape, size)
		check.ok(hull.size() >= 5, "%s hull has corners" % shape)
		for point: Vector3 in hull:
			var reach := (point / size).abs()
			check.ok(maxf(reach.x, maxf(reach.y, reach.z)) <= H + 1e-5,
					"%s hull corner %s inside the part's box" % [shape, point])
		var box: AABB = Solids.mesh(shape).get_aabb()
		_near(box.position, Vector3.ONE * -H,
				"%s mesh starts at the unit cube's corner" % shape, 0.02)
		_near(box.size, Vector3.ONE, "%s mesh fills the unit cube" % shape, 0.03)
		check.ok(is_same(Solids.mesh(shape), Solids.mesh(shape)), "%s mesh is shared" % shape)
	_check_normals_point_out("block")
	_check_normals_point_out("wedge")
	_check_normals_point_out("corner")


# A ray fired back along each face's normal from outside must hit that face first.
func _check_normals_point_out(shape: String) -> void:
	var arrays := Solids.mesh(shape).surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in range(0, points.size(), 3):
		var middle := (points[i] + points[i + 1] + points[i + 2]) / 3.0
		var wound := (points[i + 2] - points[i]).cross(points[i + 1] - points[i]).normalized()
		_near(wound, normals[i], "%s triangle %d is wound to face its normal" % [shape, i / 3])
		var hit := Solids.ray(shape, middle + normals[i] * 2.0, -normals[i])
		check.ok(not hit.is_empty() and absf(hit[0] - 2.0) < 1e-4,
				"%s triangle %d lies on the shape's surface" % [shape, i / 3])


func _test_meeting_a_placed_part() -> void:
	var part := Parts.fresh("wedge", Vector3(10, 20, 30), Quaternion(Vector3.UP, PI * 0.5))
	part["size"] = Vector3(2, 1, 4)
	var hit := Pointer.meet(part, Vector3(10, 25, 30), Vector3.DOWN)
	check.ok(not hit.is_empty(), "a ray down onto a turned wedge hits")
	_near(hit[0], 5.0, "half way along the slope is at the wedge's middle height")
	_near(hit[1], Vector3(-1, 4, 0).normalized(), "the slope's normal follows turn and size")
	hit = Pointer.meet(part, Vector3(15, 20.2, 30), Vector3.LEFT)
	_near(hit[0], 3.0, "the tall face of the turned wedge looks east")
	_near(hit[1], Vector3.RIGHT, "and its normal with it")
	check.ok(Pointer.meet(part, Vector3(10, 25, 33), Vector3.DOWN).is_empty(),
			"beside the part misses")
	check.ok(Pointer.meet(part, Vector3(10, 25, 30), Vector3.UP).is_empty(), "facing away misses")
	var ball := Parts.fresh("sphere", Vector3.ZERO, Quaternion.IDENTITY)
	ball["size"] = Vector3(4, 2, 2)
	hit = Pointer.meet(ball, Vector3(10, 0, 0), Vector3.LEFT)
	_near(hit[0], 8.0, "a stretched sphere reaches as far as its box")
	check.ok(Pointer.meet(ball, Vector3(1.9, 5, 0.9), Vector3.DOWN).is_empty(),
			"and is round at the corners of that box")


func _near(got: Variant, wanted: Variant, what: String, slack := Close.SLACK) -> void:
	Close.near(check, got, wanted, what, slack)
