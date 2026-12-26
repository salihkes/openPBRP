# Tests the ephemeris against JPL Horizons and US Naval Observatory values.
extends SceneTree

const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const SpaceMath := preload("res://src/galaxy/space_math.gd")
const SkyFrames := preload("res://src/galaxy/sky_frames.gd")
const SurfaceFrame := preload("res://src/planet/surface_frame.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const Checks := preload("res://tests/support/checks.gd")

const REFERENCE_PATH := "res://tests/galaxy/reference_ephemeris.json"
const CHECKS := 138
# Largest heliocentric direction error allowed, degrees. The source of the elements
# states errors up to 400 and 600 arcseconds for Jupiter and Saturn, far less inside.
const DIRECTION_LIMIT_DEG := {
	"mercury": 0.02, "venus": 0.02, "earth": 0.02, "mars": 0.03,
	"jupiter": 0.15, "saturn": 0.25, "uranus": 0.05, "neptune": 0.05,
}
const RANGE_LIMIT := 0.002
const MOON_DIRECTION_LIMIT_DEG := 0.5
const MOON_RANGE_LIMIT := 0.01
const SUN_LIMIT_DEG := 0.02
const PHASE_LIMIT := 0.01
const DEGREES_PER_HOUR := 15.0
const MINUTES_PER_DEGREE := 4.0
const SIDEREAL_DAY := 86164.0905
const J2000_NOON_UTC := 946728000.0
const J2000_SIDEREAL_DEG := 280.46061837
const YEAR_START_2026 := 1767225600.0
const TILT_DEG := 23.44
const COST_FRAMES := 2000
const COST_LIMIT_USEC := 500.0
const UNIT_SLACK := 1e-5

var _reference := {}


func _init() -> void:
	var check := Checks.new()
	_reference = JsonFile.read(REFERENCE_PATH)
	Ephemeris.load_data()
	check.ok(Ephemeris.is_loaded(), "data loads")
	_test_planets(check)
	_test_moon_place(check)
	_test_sun(check)
	_test_noon(check)
	_test_moon_phase(check)
	_test_star_basis(check)
	_test_sky_bodies(check)
	_test_galactic_frame(check)
	_test_orientations(check)
	_test_paths(check)
	_test_cost(check)
	check.finish(self, "ephemeris", CHECKS)


# What the sky asks for every frame must stay far below a frame's time.
func _test_cost(check: Checks) -> void:
	var started := Time.get_ticks_usec()
	for frame in COST_FRAMES:
		var clock := YEAR_START_2026 + frame / 60.0
		Ephemeris.sun_direction(clock)
		Ephemeris.star_basis(clock)
		Ephemeris.sky_bodies(clock)
	var each := float(Time.get_ticks_usec() - started) / COST_FRAMES
	print("  cost     %.1f microseconds a frame for sun, stars and sky bodies" % each)
	check.ok(each < COST_LIMIT_USEC, "a frame's ephemeris costs %.1f microseconds" % each)


func _clock_of(julian_date: float) -> float:
	return (julian_date - SpaceMath.UNIX_EPOCH_JD) * SpaceMath.SECONDS_PER_DAY \
			- Ephemeris.TERRESTRIAL_TIME_LEAD


func _angle_deg(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	var from := SpaceMath.normalized(a)
	var to := SpaceMath.normalized(b)
	return rad_to_deg(atan2(SpaceMath.length(SpaceMath.cross(from, to)), SpaceMath.dot(from, to)))


# A reference row's place in metres; the rows are in kilometres.
func _row_place(row: Array) -> PackedFloat64Array:
	var km := SpaceMath.KILOMETRE
	return SpaceMath.vector(row[1] * km, row[2] * km, row[3] * km)


func _test_planets(check: Checks) -> void:
	var tables: Dictionary = _reference["heliocentric"]
	for id: String in DIRECTION_LIMIT_DEG:
		var worst_angle := 0.0
		var worst_range := 0.0
		for row: Array in tables[id]:
			var expected := _row_place(row)
			var actual := Ephemeris.body_position(id, _clock_of(row[0]))
			worst_angle = maxf(worst_angle, _angle_deg(actual, expected))
			var ratio := SpaceMath.length(actual) / SpaceMath.length(expected)
			worst_range = maxf(worst_range, absf(ratio - 1.0))
		print("  %-8s direction error %.4f deg, range error %.5f%%" % [
				id, worst_angle, worst_range * 100.0])
		check.ok(worst_angle < DIRECTION_LIMIT_DEG[id], "%s direction %.4f" % [id, worst_angle])
		check.ok(worst_range < RANGE_LIMIT, "%s range %.5f" % [id, worst_range])


func _test_moon_place(check: Checks) -> void:
	var worst_angle := 0.0
	var worst_range := 0.0
	for row: Array in _reference["moon_geocentric"]["rows"]:
		var expected := _row_place(row)
		var actual := Ephemeris.moon_offset(_clock_of(row[0]))
		worst_angle = maxf(worst_angle, _angle_deg(actual, expected))
		var ratio := SpaceMath.length(actual) / SpaceMath.length(expected)
		worst_range = maxf(worst_range, absf(ratio - 1.0))
	print("  moon     direction error %.4f deg, range error %.4f%%" % [
			worst_angle, worst_range * 100.0])
	check.ok(worst_angle < MOON_DIRECTION_LIMIT_DEG, "moon direction %.4f" % worst_angle)
	check.ok(worst_range < MOON_RANGE_LIMIT, "moon range %.5f" % worst_range)


# Latitude and longitude in degrees of the point the Sun is overhead.
func _subsolar(clock: float) -> Vector2:
	return SurfaceFrame.coordinates(Ephemeris.sun_direction(clock))


func _test_sun(check: Checks) -> void:
	var worst_latitude := 0.0
	var worst_longitude := 0.0
	for row: Array in _reference["sun_from_greenwich"]["rows"]:
		var point := _subsolar(row[0])
		worst_latitude = maxf(worst_latitude, absf(point.x - row[3]))
		var expected_longitude: float = -row[4] * DEGREES_PER_HOUR
		worst_longitude = maxf(worst_longitude,
				absf(wrapf(point.y - expected_longitude, -180.0, 180.0)))
	print("  sun      subsolar latitude error %.4f deg, longitude error %.4f deg" % [
			worst_latitude, worst_longitude])
	check.ok(worst_latitude < SUN_LIMIT_DEG, "subsolar latitude %.4f" % worst_latitude)
	check.ok(worst_longitude < SUN_LIMIT_DEG, "subsolar longitude %.4f" % worst_longitude)
	var march := _subsolar(Time.get_unix_time_from_datetime_string("2026-03-20T14:46:00"))
	check.near(march.x, 0.0, "March equinox subsolar latitude", SUN_LIMIT_DEG)
	var june := _subsolar(Time.get_unix_time_from_datetime_string("2026-06-21T08:25:00"))
	check.near(june.x, TILT_DEG, "June solstice subsolar latitude", SUN_LIMIT_DEG)
	var december := _subsolar(Time.get_unix_time_from_datetime_string("2026-12-21T20:50:00"))
	check.near(december.x, -TILT_DEG, "December solstice subsolar latitude", SUN_LIMIT_DEG)


# At 12:00 UTC the Sun is off the Greenwich meridian by the equation of time; almanacs
# give its extremes as 14 min 14 s slow on 11 February and 16 min 26 s fast on 3 November.
func _test_noon(check: Checks) -> void:
	var east := 0.0
	var west := 0.0
	var east_day := 0
	var west_day := 0
	for day in 365:
		var noon := YEAR_START_2026 + (day + 0.5) * SpaceMath.SECONDS_PER_DAY
		var minutes := _subsolar(noon).y * MINUTES_PER_DEGREE
		if minutes > east:
			east = minutes
			east_day = day + 1
		if minutes < west:
			west = minutes
			west_day = day + 1
	print("  noon     sun up to %.2f min short of the meridian (day %d), %.2f min past (day %d)"
			% [east, east_day, -west, west_day])
	check.near(east, 14.23, "sun slowest, minutes", 0.1)
	check.near(-west, 16.43, "sun fastest, minutes", 0.1)
	check.ok(absi(east_day - 42) <= 2, "sun slowest near 11 February")
	check.ok(absi(west_day - 307) <= 2, "sun fastest near 3 November")


func _moon(clock: float) -> Dictionary:
	for entry in Ephemeris.sky_bodies(clock):
		if entry["id"] == Ephemeris.MOON:
			return entry
	return {}


func _test_moon_phase(check: Checks) -> void:
	for row: Array in _reference["moon_phases"]["rows"]:
		var phase: float = _moon(row[0])["phase"]
		var expected := 1.0 if row[2] else 0.0
		check.near(phase, expected, "moon phase at %s" % row[1], PHASE_LIMIT)
	var worst := 0.0
	var worst_size := 0.0
	for row: Array in _reference["moon_from_geocentre"]["rows"]:
		var moon := _moon(row[0])
		worst = maxf(worst, absf(float(moon["phase"]) - float(row[2])))
		var size := rad_to_deg(moon["angular_radius"])
		worst_size = maxf(worst_size, absf(size / float(row[3]) - 1.0))
	print("  moon     lit fraction error %.4f, angular size error %.3f%%" % [
			worst, worst_size * 100.0])
	check.ok(worst < PHASE_LIMIT, "moon lit fraction %.4f" % worst)
	check.ok(worst_size < MOON_RANGE_LIMIT, "moon angular size %.4f" % worst_size)


func _test_star_basis(check: Checks) -> void:
	var now := Time.get_unix_time_from_datetime_string("2026-12-26T00:00:00")
	var basis := Ephemeris.star_basis(now)
	check.near(basis.determinant(), 1.0, "star basis is a rotation", UNIT_SLACK)
	var polaris := Vector3.ZERO
	for star in Ephemeris.stars():
		if star["name"] == "Polaris":
			polaris = star["direction"]
	check.ok(polaris != Vector3.ZERO, "Polaris is in the catalogue")
	var off_pole := rad_to_deg((basis * polaris).angle_to(Vector3.UP))
	print("  polaris  %.3f deg from +Y" % off_pole)
	check.ok(off_pole < 1.0, "Polaris within a degree of +Y, got %.3f" % off_pole)
	var meridian := Ephemeris.equatorial_to_direction(J2000_SIDEREAL_DEG, 0.0)
	var at_epoch := Ephemeris.star_basis(J2000_NOON_UTC) * meridian
	check.ok(at_epoch.angle_to(Vector3.BACK) < deg_to_rad(0.001),
			"sidereal time at J2000 puts its meridian on longitude 0")
	var east := Ephemeris.star_basis(J2000_NOON_UTC) \
			* Ephemeris.equatorial_to_direction(J2000_SIDEREAL_DEG + 90.0, 0.0)
	check.ok(east.angle_to(Vector3.RIGHT) < deg_to_rad(0.001), "90 degrees east is +X")
	var later := Ephemeris.star_basis(now + SIDEREAL_DAY) * Vector3.RIGHT
	check.ok(later.angle_to(basis * Vector3.RIGHT) < deg_to_rad(0.001),
			"the sky repeats after a sidereal day")
	var quarter := Ephemeris.star_basis(now + SIDEREAL_DAY / 4.0) * Vector3.RIGHT
	var westward := (basis * Vector3.RIGHT).cross(quarter).dot(Vector3.UP)
	check.ok(westward < 0.0, "stars move westward")


func _test_sky_bodies(check: Checks) -> void:
	var now := Time.get_unix_time_from_datetime_string("2026-12-26T00:00:00")
	var seen := Ephemeris.sky_bodies(now)
	var names := seen.map(func(entry: Dictionary) -> String: return entry["id"])
	for id in ["moon", "mercury", "venus", "mars", "jupiter", "saturn"]:
		check.ok(names.has(id), "sky has " + id)
	check.ok(seen.size() == 6, "only the naked-eye bodies are listed")
	check.ok(is_same(seen, Ephemeris.sky_bodies(now)), "sky bodies are cached per clock")
	var sun := Ephemeris.sun_direction(now)
	for entry in seen:
		var direction: Vector3 = entry["direction"]
		var sun_side: Vector3 = entry["sun_side"]
		var id: String = entry["id"]
		check.near(direction.length(), 1.0, "%s direction is a unit vector" % id, UNIT_SLACK)
		check.near(sun_side.length(), 1.0, "%s sun side is a unit vector" % id, UNIT_SLACK)
		var lit := 0.5 * (1.0 + sun_side.dot(-direction))
		check.near(entry["phase"], lit, "%s phase matches its lit side" % id, 1e-4)
		check.ok(entry["angular_radius"] > 0.0, "%s has a size" % id)
		check.ok(entry["color"] is Color, "%s has a colour" % id)
	_test_elongations(check)
	check.near(sun.length(), 1.0, "sun direction is a unit vector", UNIT_SLACK)


func _test_elongations(check: Checks) -> void:
	var widest := {"mercury": 0.0, "venus": 0.0}
	for week in 520:
		var clock := YEAR_START_2026 + week * 7.0 * SpaceMath.SECONDS_PER_DAY
		var sun := Ephemeris.sun_direction(clock)
		for entry in Ephemeris.sky_bodies(clock):
			var apart := rad_to_deg(sun.angle_to(entry["direction"]))
			widest[entry["id"]] = maxf(widest.get(entry["id"], 0.0), apart)
	print("  widest elongation: mercury %.1f deg, venus %.1f deg" % [
			widest["mercury"], widest["venus"]])
	check.ok(widest["mercury"] > 25.0 and widest["mercury"] < 28.5, "Mercury elongation")
	check.ok(widest["venus"] > 45.0 and widest["venus"] < 47.9, "Venus elongation")


func _test_galactic_frame(check: Checks) -> void:
	var centre := Ephemeris.equatorial_to_galactic(266.41684, -29.00781)
	check.near(wrapf(centre.x, -180.0, 180.0), -0.056, "galactic centre longitude", 0.01)
	check.near(centre.y, -0.046, "galactic centre latitude", 0.01)
	var to_galactic := SkyFrames.galactic_from_equatorial()
	var pole := to_galactic * Ephemeris.equatorial_to_direction(192.85948, 27.12825)
	check.ok(pole.angle_to(Vector3.BACK) < deg_to_rad(0.01), "north galactic pole is +z")
	var anticentre := Ephemeris.equatorial_to_galactic(86.40, 28.94)
	check.near(anticentre.x, 180.0, "galactic anticentre longitude", 0.05)
	check.near(to_galactic.determinant(), 1.0, "galactic rotation", UNIT_SLACK)
	var north := Ephemeris.equatorial_from_ecliptic() * Vector3.BACK
	check.near(rad_to_deg(north.angle_to(Vector3.BACK)), 23.43928, "obliquity", 1e-3)


func _test_orientations(check: Checks) -> void:
	var now := Time.get_unix_time_from_datetime_string("2026-06-01T00:00:00")
	var earth_turn := Ephemeris.body_orientation(Ephemeris.EARTH, now)
	var axis := earth_turn * Vector3.UP
	check.near(rad_to_deg(axis.angle_to(Vector3.BACK)), TILT_DEG, "Earth's axis tilt", 0.01)
	var to_sun := SpaceMath.to_vector3(SpaceMath.normalized(
			SpaceMath.scale(Ephemeris.body_position(Ephemeris.EARTH, now), -1.0)))
	var mapped := earth_turn * Ephemeris.sun_direction(now)
	check.ok(mapped.angle_to(to_sun) < 1e-4, "orientation and sun direction agree")
	for id in Ephemeris.body_ids():
		var turn := Ephemeris.body_orientation(id, now)
		check.near(turn.determinant(), 1.0, "%s orientation is a rotation" % id, 1e-4)
	var saturn_pole: Vector3 = Ephemeris.body_orientation("saturn", now) * Vector3.UP
	var saturn_orbit := SpaceMath.to_vector3(SpaceMath.normalized(SpaceMath.cross(
			Ephemeris.body_position("saturn", now), Ephemeris.body_position("saturn", now + 1e7))))
	check.near(rad_to_deg(saturn_pole.angle_to(saturn_orbit)), 26.73, "Saturn's axial tilt", 0.1)


func _test_paths(check: Checks) -> void:
	var now := Time.get_unix_time_from_datetime_string("2026-12-26T00:00:00")
	for id in ["mercury", "earth", "mars", "neptune"]:
		var path := Ephemeris.orbit_path(id, now, 64)
		check.ok(path.size() == 65 * 3, "%s path length" % id)
		var first := SpaceMath.vector(path[0], path[1], path[2])
		var last := SpaceMath.vector(path[192], path[193], path[194])
		check.ok(SpaceMath.distance(first, last) < 1.0, "%s path closes" % id)
		var here := Ephemeris.body_position(id, now)
		var slack := 1e7 if id == Ephemeris.EARTH else 1.0
		check.ok(SpaceMath.distance(first, here) < slack, "%s path starts at the body" % id)
	var moon_path := Ephemeris.orbit_path(Ephemeris.MOON, now, 48)
	var moon_start := SpaceMath.vector(moon_path[0], moon_path[1], moon_path[2])
	check.ok(SpaceMath.distance(moon_start, Ephemeris.moon_offset(now)) < 1.0,
			"moon path starts at the moon")
	check.ok(Ephemeris.orbit_path("sun", now, 16).is_empty(), "the Sun has no path")
	check.ok(SpaceMath.length(Ephemeris.body_position("nowhere", now)) == 0.0,
			"an unknown body is at the origin")
