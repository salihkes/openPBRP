# Tests studs and metres, snapping, and the east, up, south frame anywhere on the planet.
extends SceneTree

const Check := preload("res://tests/support/checks.gd")
const Close := preload("res://tests/build/close.gd")
const Units := preload("res://plugins/build/units.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const RADIUS := 637.494
const EXACT := 1.0e-6
# Within a metre of a pole the shared sphere maths hands out one fixed east, a hair off square.
const POLAR_LATITUDE := 89.9
const POLAR_SLACK := 2.0e-3
const PLACES := [
	[41.01, 28.98], [0.0, 0.0], [-33.9, 151.2], [89.0, 10.0], [89.9999, -120.0],
	[89.99999, 45.0], [90.0, 0.0], [-90.0, 0.0], [-89.99995, 77.0], [12.0, 180.0],
]

var check := Check.new()


func _initialize() -> void:
	_test_studs()
	_test_snap()
	_test_frame_on_the_equator()
	for place: Array in PLACES:
		_test_frame_at(place[0], place[1])
	_test_coordinates()
	check.finish(self, "test_units", 101)


func _test_studs() -> void:
	Close.near(check, Units.metres(1.0), 0.2, "one stud in metres")
	Close.near(check, Units.metres(5.0), 1.0, "five studs in metres")
	Close.near(check, Units.studs(102.4), 512.0, "largest side in studs")
	Close.near(check, Units.studs(Units.metres(3.7)), 3.7, "studs round trip")
	Close.near(check, Units.metres3(Vector3(4, 1, 2)), Vector3(0.8, 0.2, 0.4), "default block size")


func _test_snap() -> void:
	Close.near(check, Units.snap(0.26, 0.2), 0.2, "snap down")
	Close.near(check, Units.snap(0.31, 0.2), 0.4, "snap up")
	Close.near(check, Units.snap(-0.31, 0.2), -0.4, "snap negative")
	Close.near(check, Units.snap(0.09, 0.2), 0.0, "snap to nothing")
	Close.near(check, Units.snap(0.123, 0.0), 0.123, "no increment leaves the value")
	Close.near(check, Units.snap(0.123, -1.0), 0.123, "negative increment leaves the value")
	var step := deg_to_rad(15.0)
	Close.near(check, Units.snap(deg_to_rad(22.0), step), step, "snap angle")
	Close.near(check, Units.snap(deg_to_rad(23.0), step), 2.0 * step, "snap angle up")


func _test_frame_on_the_equator() -> void:
	var frame := Units.frame(Vector3(0, 0, RADIUS))
	Close.near(check, frame.x, Vector3.RIGHT, "east at Greenwich on the equator")
	Close.near(check, frame.y, Vector3.BACK, "up at Greenwich on the equator")
	Close.near(check, frame.z, Vector3.DOWN, "south at Greenwich on the equator")
	frame = Units.frame(Vector3(RADIUS, 0, 0))
	Close.near(check, frame.x, Vector3.FORWARD, "east at 90 east")
	Close.near(check, frame.z, Vector3.DOWN, "south at 90 east")


func _test_frame_at(latitude: float, longitude: float) -> void:
	var up := Frame.direction(latitude, longitude)
	var frame := Units.frame(up * (RADIUS + 3.0))
	var label := "frame at %s, %s" % [latitude, longitude]
	var is_polar := absf(latitude) > POLAR_LATITUDE
	var square := POLAR_SLACK if is_polar else EXACT
	Close.near(check, frame.y, up, label + " up")
	Close.near(check, frame.x.length(), 1.0, label + " east is a unit", EXACT)
	Close.near(check, frame.z.length(), 1.0, label + " south is a unit", EXACT)
	Close.near(check, frame.x.dot(frame.y), 0.0, label + " east square to up", square)
	Close.near(check, frame.x.dot(frame.z), 0.0, label + " east square to south", square)
	Close.near(check, frame.y.dot(frame.z), 0.0, label + " up square to south", square)
	Close.near(check, frame.determinant(), 1.0, label + " right-handed", square)
	if not is_polar:
		check.ok(frame.z.y < 0.0, label + " south points away from the north pole")
		Close.near(check, frame.x.y, 0.0, label + " east is level with the equator", EXACT)


func _test_coordinates() -> void:
	var at := Frame.direction(41.01, 28.98) * (RADIUS + 2.5)
	var place := Units.coordinates(at, RADIUS)
	Close.near(check, place.x, 41.01, "latitude")
	Close.near(check, place.y, 28.98, "longitude")
	Close.near(check, place.z, 2.5, "height")
