# Tests the arithmetic of moving, resizing and rotating parts, and of reading handle drags.
extends SceneTree

const Check := preload("res://tests/support/checks.gd")
const Close := preload("res://tests/build/close.gd")
const Moves := preload("res://plugins/build/moves.gd")
const Parts := preload("res://plugins/build/parts.gd")
const Units := preload("res://plugins/build/units.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const RADIUS := 637.494
const QUARTER := PI * 0.5

var check := Check.new()


func _initialize() -> void:
	_test_bounds()
	_test_move_modes()
	_test_resize_normal()
	_test_resize_both()
	_test_resize_limits()
	_test_rotate_about_the_centre()
	_test_rotate_local()
	_test_rotate_about_the_last()
	_test_frames()
	_test_reading_drags()
	_test_resting_on_a_surface()
	check.finish(self, "test_moves", 74)


# A block on the equator at Greenwich, upright unless a turn is given.
static func _part(id: int, offset: Vector3, turn := Quaternion.IDENTITY) -> Dictionary:
	var part := Parts.fresh("block", Vector3(0, 0, RADIUS) + offset, turn)
	part["id"] = id
	return part


func _test_bounds() -> void:
	var a := _part(1, Vector3.ZERO)
	var b := _part(2, Vector3(2, 0, 0), Quaternion(Vector3.UP, QUARTER))
	var box := Moves.bounds([a, b], Basis.IDENTITY)
	_near(box["half"], Vector3(1.3, 0.1, 0.4), "half extents of two blocks")
	_near(box["centre"], Vector3(0.9, 0, RADIUS), "centre of two blocks")
	_near(Moves.reach(b, Vector3.RIGHT), 0.2, "a turned block reaches along its short side")
	_near(Moves.reach(a, Vector3(1, 1, 0).normalized()), 0.5 * sqrt(0.5),
			"reach along a diagonal")


func _test_move_modes() -> void:
	var a := _part(1, Vector3.ZERO)
	var b := _part(2, Vector3(2, 0, 0), Quaternion(Vector3.UP, QUARTER))
	var frame := Units.frame(a["at"])
	var moved := Moves.moved([a, b], Moves.GLOBAL, frame, 0, 0.6)
	_near(moved[0]["at"] - a["at"], Vector3(0.6, 0, 0), "global +x is east")
	_near(moved[1]["at"] - b["at"], Vector3(0.6, 0, 0), "global moves every part alike")
	moved = Moves.moved([a, b], Moves.GLOBAL, frame, 3, 0.4)
	_near(moved[0]["at"] - a["at"], Vector3(0, 0, -0.4), "global -y is down, toward the centre")
	moved = Moves.moved([a, b], Moves.LOCAL, frame, 0, 0.6)
	_near(moved[0]["at"] - a["at"], Vector3(0.6, 0, 0), "local: the upright part along its x")
	_near(moved[1]["at"] - b["at"], Vector3(0, 0, -0.6), "local: the turned part along its own x")
	moved = Moves.moved([a, b], Moves.LAST, Moves.frame(Moves.LAST, [a, b], b), 0, 0.6)
	_near(moved[0]["at"] - a["at"], Vector3(0, 0, -0.6), "last: every part along the last one's x")
	_near(moved[1]["at"] - b["at"], Vector3(0, 0, -0.6), "last: the last part too")
	check.ok(a["at"] == Vector3(0, 0, RADIUS), "the parts given are left untouched")
	check.same(moved[0]["turn"], a["turn"], "moving does not turn")
	check.same(moved[0]["size"], a["size"], "moving does not resize")


func _test_resize_normal() -> void:
	var a := _part(1, Vector3.ZERO)
	var b := _part(2, Vector3(2, 0, 0), Quaternion(Vector3.UP, QUARTER))
	var sized := Moves.resized([a, b], false, 0, 0.2)
	_near(sized[0]["size"], Vector3(1.0, 0.2, 0.4), "normal: the side grows by the pull")
	_near(sized[0]["at"] - a["at"], Vector3(0.1, 0, 0), "normal: the centre follows by half")
	_near(sized[1]["size"], Vector3(1.0, 0.2, 0.4), "normal: every part grows on that face")
	_near(sized[1]["at"] - b["at"], Vector3(0, 0, -0.1), "normal: each along its own axis")
	sized = Moves.resized([a], false, 1, 0.2)
	_near(sized[0]["at"] - a["at"], Vector3(-0.1, 0, 0), "normal: the -x face moves the other way")
	_near(sized[0]["size"].x, 1.0, "normal: and still grows")
	sized = Moves.resized([a], false, 2, -0.1)
	_near(sized[0]["size"].y, 0.1, "normal: pushing a face in shrinks")
	_near(sized[0]["at"] - a["at"], Vector3(0, -0.05, 0), "normal: the far face stays put")


func _test_resize_both() -> void:
	var a := _part(1, Vector3.ZERO)
	var sized := Moves.resized([a], true, 4, 0.2)
	_near(sized[0]["size"], Vector3(0.8, 0.2, 0.8), "both: the side grows by twice the pull")
	_near(sized[0]["at"], a["at"], "both: the centre stays")
	sized = Moves.resized([a], true, 5, -0.1)
	_near(sized[0]["size"].z, 0.2, "both: shrinking takes from both faces")


func _test_resize_limits() -> void:
	var thin := _part(1, Vector3.ZERO)
	var thick := _part(2, Vector3(2, 0, 0))
	thick["size"] = Vector3(0.8, 1.0, 0.4)
	var sized := Moves.resized([thin, thick], false, 2, -5.0)
	_near(sized[0]["size"].y, Parts.SMALLEST_SIDE, "no side goes under the smallest")
	_near(sized[1]["size"].y, 1.0 - (0.2 - Parts.SMALLEST_SIDE), "and the others shrink no further")
	_near(sized[0]["at"] - thin["at"], Vector3(0, -(0.2 - Parts.SMALLEST_SIDE) * 0.5, 0),
			"the centre moves by half of what was allowed")
	sized = Moves.resized([thin, thick], true, 2, 500.0)
	_near(sized[1]["size"].y, Parts.LARGEST_SIDE, "no side goes over the largest")
	_near(sized[0]["size"].y, 0.2 + Parts.LARGEST_SIDE - 1.0, "and the others grow no further")


func _test_rotate_about_the_centre() -> void:
	var a := _part(1, Vector3(1, 0, 0))
	var b := _part(2, Vector3(-1, 0, 0))
	var frame := Units.frame(Vector3(0, 0, RADIUS))
	var pivot := Vector3(0, 0, RADIUS)
	var turned := Moves.rotated([a, b], Moves.CENTER, frame, pivot, 1, QUARTER)
	_near(turned[0]["at"], pivot + Vector3(0, 1, 0), "centre: east swings to north about up")
	_near(turned[1]["at"], pivot + Vector3(0, -1, 0), "centre: the other side swings opposite")
	_near(Basis(turned[0]["turn"]).x, Vector3(0, 1, 0), "centre: parts turn with the swing")
	_near(Basis(turned[0]["turn"]).z, Vector3.BACK, "centre: the axis itself stays")
	var back := Moves.rotated(turned, Moves.CENTER, frame, pivot, 1, -QUARTER)
	_near(back[0]["at"], a["at"], "centre: turning back returns the place")
	check.ok(back[0]["turn"].is_equal_approx(a["turn"]), "centre: and the turn")


func _test_rotate_local() -> void:
	var a := _part(1, Vector3(1, 0, 0))
	var b := _part(2, Vector3(-1, 0, 0), Quaternion(Vector3.RIGHT, QUARTER))
	var turned := Moves.rotated([a, b], Moves.LOCAL, Basis.IDENTITY, Vector3.ZERO, 1, QUARTER)
	_near(turned[0]["at"], a["at"], "local: no part leaves its place")
	_near(turned[1]["at"], b["at"], "local: no part leaves its place")
	_near(Basis(turned[0]["turn"]).x, Vector3.FORWARD, "local: the upright part about its y")
	_near(Basis(turned[1]["turn"]).y, Vector3.BACK, "local: the tilted part keeps its own y")
	_near(Basis(turned[1]["turn"]).x, Vector3.UP, "local: and turns about it")


func _test_rotate_about_the_last() -> void:
	var a := _part(1, Vector3(1, 0, 0))
	var last := _part(2, Vector3.ZERO, Quaternion(Vector3.RIGHT, QUARTER))
	var basis := Moves.frame(Moves.LAST, [a, last], last)
	var turned := Moves.rotated([a, last], Moves.LAST, basis, last["at"], 1, QUARTER)
	_near(turned[1]["at"], last["at"], "last: the last part turns in place")
	_near(turned[0]["at"], last["at"] + Vector3(0, 1, 0), "last: the others swing around it")
	_near(Basis(turned[1]["turn"]).y, Vector3.BACK, "last: about the last part's own y")


func _test_frames() -> void:
	var spot := Frame.direction(41.01, 28.98) * (RADIUS + 1.0)
	var a := Parts.fresh("block", spot, Quaternion(Vector3.RIGHT, 0.3))
	var b := Parts.fresh("block", spot + Vector3(0.5, 0, 0), Quaternion(Vector3.UP, 1.1))
	var frame := Moves.frame(Moves.GLOBAL, [a, b], b)
	_near(frame.y, (spot + Vector3(0.25, 0, 0)).normalized(), "global frame: up at the middle")
	_near(frame.x.y, 0.0, "global frame: east is level")
	check.ok(Moves.frame(Moves.CENTER, [a, b], b).is_equal_approx(frame), "centre uses the same")
	check.ok(Moves.frame(Moves.LAST, [a, b], b).is_equal_approx(Basis(b["turn"])),
			"last: the focus part's axes")
	check.ok(Moves.frame(Moves.LOCAL, [a, b], b).is_equal_approx(Basis(b["turn"])),
			"local: handles sit on the focus part")
	var pole := Parts.fresh("block", Vector3(0.001, RADIUS, 0), Quaternion.IDENTITY)
	var polar := Moves.frame(Moves.GLOBAL, [pole], pole)
	_near(polar.determinant(), 1.0, "global frame near the pole is sound", 1.0e-6)
	_near(polar.y, pole["at"].normalized(), "global frame near the pole: up")
	var moved := Moves.moved([pole], Moves.GLOBAL, polar, 2, 1.0)
	_near(moved[0]["at"].length() - pole["at"].length(), 1.0, "up near the pole raises the part")


func _test_reading_drags() -> void:
	var eye := Vector3(0, 5, 10)
	var toward := (Vector3(3, 0, 0) - eye).normalized()
	_near(Moves.along_axis(eye, toward, Vector3.ZERO, Vector3.RIGHT), 3.0,
			"a ray through the axis reads the point it crosses")
	toward = (Vector3(-2, 1, 0) - eye).normalized()
	_near(Moves.along_axis(eye, toward, Vector3.ZERO, Vector3.RIGHT), -2.0,
			"a ray passing over the axis reads the nearest point", 0.2)
	_near(Moves.along_axis(eye, Vector3.RIGHT, Vector3.ZERO, Vector3.RIGHT), 0.0,
			"a ray along the axis reads where it started")
	var down := Vector3.DOWN
	var angle := Moves.angle_about(Vector3(0, 9, -2), down, Vector3.ZERO, Vector3.UP, Vector3.BACK)
	_near(absf(angle), PI, "straight behind the reference is half a turn")
	angle = Moves.angle_about(Vector3(2, 9, 0), down, Vector3.ZERO, Vector3.UP, Vector3.BACK)
	_near(angle, QUARTER, "right-handed about up: from south toward east is positive")
	angle = Moves.angle_about(Vector3(2, 9, 2), down, Vector3.ZERO, Vector3.UP, Vector3.BACK)
	_near(angle, QUARTER * 0.5, "half way")
	check.ok(is_nan(Moves.angle_about(eye, Vector3.RIGHT, Vector3.ZERO, Vector3.UP, Vector3.BACK)),
			"a ray along the ring's plane reads nothing")
	check.ok(is_nan(Moves.angle_about(eye, Vector3.UP, Vector3.ZERO, Vector3.UP, Vector3.BACK)),
			"a ray pointing away reads nothing")
	for around: Vector3 in [Vector3.UP, Vector3.RIGHT, Vector3.BACK, Vector3(1, 2, 3).normalized()]:
		var reference := Moves.square_to(around)
		_near(reference.dot(around), 0.0, "reference square to %s" % around)
		_near(reference.length(), 1.0, "reference is a unit")


func _test_resting_on_a_surface() -> void:
	var grabbed := _part(1, Vector3.ZERO)
	var up := Vector3.BACK
	var ground := Vector3(0.33, 0.47, RADIUS - 1.0)
	var offset := Moves.rest_offset(grabbed, ground, up, 0.2)
	_near(offset.dot(up), -1.0 + 0.2, "the part rests its nearest face on the surface")
	var across := Moves.square_to(up)
	var along := up.cross(across)
	for slide: float in [offset.dot(across), offset.dot(along)]:
		_near(slide / 0.2, roundf(slide / 0.2), "the slide is a whole number of increments")
	_near(Vector2(offset.x, offset.y).length(), Vector2(0.4, 0.4).length(), "to the nearest step")
	var free := Moves.rest_offset(grabbed, ground, up, 0.0)
	_near(grabbed["at"] + free, ground + up * 0.2, "without an increment it follows exactly")
	var wall := Moves.rest_offset(grabbed, Vector3(3, 0, RADIUS), Vector3.LEFT, 0.0)
	_near((grabbed["at"] + wall).x, 3.0 - 0.4, "against a wall it rests its side")


func _near(got: Variant, wanted: Variant, what: String, slack := Close.SLACK) -> void:
	Close.near(check, got, wanted, what, slack)
