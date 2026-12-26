# Checks the sphere maths: the latitude and longitude convention, frames, the flat-to-round map.
extends "res://tests/planet/planet_test.gd"

const Frame := preload("res://src/planet/surface_frame.gd")
const RADIUS := 637.494
const CENTER := Vector3(3.0, -2.0, 5.0)
# Vector3 holds 32-bit floats: a few millimetres are lost at this radius.
const FLOAT_SLACK := 0.005
const ARC_SLACK := 1e-3


func run() -> void:
	at_least = 400
	_check_convention()
	_check_round_trips()
	_check_frames()
	_check_flat_map()
	_check_transport()


func _check_convention() -> void:
	check.ok(Frame.direction(0.0, 0.0).is_equal_approx(Vector3(0, 0, 1)), "longitude 0 faces +Z")
	check.ok(Frame.direction(0.0, 90.0).is_equal_approx(Vector3(1, 0, 0)), "90 east faces +X")
	check.ok(Frame.direction(90.0, 0.0).is_equal_approx(Vector3(0, 1, 0)), "the north pole is +Y")
	var lat := deg_to_rad(41.01)
	var lon := deg_to_rad(28.98)
	var expected := Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))
	check.ok(Frame.direction(41.01, 28.98).is_equal_approx(expected),
			"direction follows the convention's formula")


func _check_round_trips() -> void:
	for latitude in range(-85, 86, 17):
		for longitude in range(-175, 176, 23):
			var back := Frame.coordinates(Frame.direction(latitude, longitude))
			check.near(back.x, latitude, "latitude round trip", 1e-4)
			check.near(back.y, longitude, "longitude round trip", 1e-4)


func _check_frames() -> void:
	var dir := Frame.direction(41.01, 28.98)
	check.near(Frame.north(dir).dot(dir), 0.0, "north is tangent", 1e-6)
	check.near(Frame.east(dir).dot(Frame.north(dir)), 0.0, "east is square to north", 1e-6)
	check.ok(Frame.north(dir).y > 0.0, "north climbs toward the pole")
	check.ok(Frame.east(dir).cross(Frame.north(dir)).is_equal_approx(dir),
			"east, north, up is right-handed")
	check.ok(Frame.up(CENTER, CENTER + dir * 9.0).is_equal_approx(dir), "up points from the centre")
	for heading_degrees in [0.0, 37.0, 90.0, 181.0, -60.0]:
		var facing := Frame.basis(dir, deg_to_rad(heading_degrees))
		check.ok(facing.is_equal_approx(facing.orthonormalized()), "heading basis is orthonormal")
		check.near(facing.determinant(), 1.0, "heading basis is right-handed", 1e-5)
		check.ok(facing.y.is_equal_approx(dir), "heading basis stands upright")
		var back := Frame.heading(dir, -facing.z) - deg_to_rad(heading_degrees)
		check.near(wrapf(back, -PI, PI), 0.0, "heading round trip", 1e-5)
		check.ok(Frame.upright(dir, facing).is_equal_approx(facing), "upright keeps a basis")
	check.ok((-Frame.basis(dir, 0.0).z).is_equal_approx(Frame.north(dir)), "heading 0 faces north")
	var eastward := -Frame.basis(dir, PI / 2.0).z
	check.ok(eastward.is_equal_approx(Frame.east(dir)), "heading 90 faces east")


func _check_flat_map() -> void:
	var frame := Frame.basis(Frame.direction(-33.0, 151.0), 0.4)
	for flat in [Vector3.ZERO, Vector3(10, 0, 0), Vector3(-80, 12, 45), Vector3(300, -4, -900),
			Vector3(0, 7, 0)]:
		var at := Frame.point(CENTER, RADIUS, frame, flat)
		check.near((at - CENTER).length(), RADIUS + flat.y, "point keeps the height", ARC_SLACK)
		var back := Frame.unproject(CENTER, RADIUS, frame, at)
		check.near(back.distance_to(flat), 0.0, "unproject undoes point %s" % flat, FLOAT_SLACK)
	var arc := Frame.point(CENTER, RADIUS, frame, Vector3(120, 0, 0))
	var walked := Frame.distance(RADIUS, frame.y, (arc - CENTER).normalized())
	check.near(walked, 120.0, "flat metres become arc metres", ARC_SLACK)


func _check_transport() -> void:
	var from := Frame.direction(10.0, 20.0)
	var to := Frame.walk(from, Frame.east(from), 250.0, RADIUS)
	check.near(Frame.distance(RADIUS, from, to), 250.0, "walk covers its arc", ARC_SLACK)
	var carried := Frame.transport(Frame.north(from) * 3.0, from, to)
	check.near(carried.length(), 3.0, "transport keeps length", 1e-5)
	check.near(carried.dot(to), 0.0, "transport keeps a tangent vector tangent", 1e-5)
	check.ok(Frame.transport(from, from, to).is_equal_approx(to), "transport carries up to up")
