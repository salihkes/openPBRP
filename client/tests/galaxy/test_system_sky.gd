# Tests the sky of a described star system against the answers of the game that described it.
extends SceneTree

const SystemSky := preload("res://src/galaxy/system_sky.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const Checks := preload("res://tests/support/checks.gd")

const SOURCE := "res://src/galaxy/system_sky.gd"
# The description as the game that has this system printed it.
const DESCRIPTION := "res://tests/galaxy/described_sky.json"
# What a server here hands its players, where this copy of the project has it.
const SERVED := "res://../server/assets/worlds/heritage/sky.json"
const REFERENCE := "res://tests/galaxy/reference_system_sky.json"
const CHECKS := 200
# That game turns its planet with 32-bit rotations, so its own answers carry this much noise.
const CLOSE := 1e-5
const UNIX_AT_EPOCH := 946717200.0
# The sun in the place's own axes, from that game's own catalog:
# seconds since its epoch, then the direction.
const SUNS := [
	[0.0, Vector3(-0.3858266, 0.4001381, 0.8312805)],
	[43200.0, Vector3(0.3780868, 0.4025299, -0.8336785)],
	[1000000.0, Vector3(0.5702740, 0.4478923, -0.6886074)],
	[852087600.0, Vector3(0.9666821, -0.2008450, 0.1587043)],
]
const UNIX_OF_LAST_SUN := 1798804800.0
const NEIGHBOURS := ["Cleveland I", "Cleveland II", "Cleveland IV", "Cleveland V"]
const STAR_COLOR := Color(0.96, 0.96, 1.0)
const BAND_AXIS := Vector3(0.25, 0.95, -0.35)
const SKY_KEYS := ["name", "direction", "angular_radius", "color", "phase", "sun_side"]
# Names that would tie the script to this game: the other game runs the same file.
const TIES := ["Game.", "Net.", "Packs.", "Settings.", "Identity.", "class_name", "preload(",
	"load(", "res://"]
const NOON_DAYS := 1700
const NOON_LIMIT_DEG := 20.0
# Counted in turns instead of days, noon is half the world away after this many.
const DRIFT_TURNS := 211
const COST_FRAMES := 2000
const COST_LIMIT_USEC := 500.0

var _described := {}
var _sky: SystemSky
var _worst := {}


func _init() -> void:
	var check := Checks.new()
	_described = JsonFile.read(DESCRIPTION)
	check.ok(not _described.is_empty(), "the description is read")
	_sky = SystemSky.new(_described)
	_test_served(check)
	_test_given_suns(check)
	_test_reference(check)
	_test_bodies(check)
	_test_constants(check)
	_test_solar_day(check)
	_test_moon(check)
	_test_stands_alone(check)
	_test_cost(check)
	check.finish(self, "system_sky", CHECKS)


# The copy the server serves must be the one tested here.
func _test_served(check: Checks) -> void:
	if not FileAccess.file_exists(SERVED):
		print("  served   the served sky.json is not in this copy of the project")
		return
	check.ok(JsonFile.read(SERVED) == _described, "the server hands out the one tested here")


func _test_given_suns(check: Checks) -> void:
	for row: Array in SUNS:
		var sun := _sky.sun_direction(row[0] + UNIX_AT_EPOCH)
		check.ok(sun.distance_to(row[1]) < CLOSE, "sun at epoch %d: got %s, wanted %s" % [
				row[0], sun, row[1]])
	check.same(_sky.epoch_seconds(UNIX_OF_LAST_SUN), SUNS[3][0],
		"Unix seconds on that game's clock")
	check.same(_sky.unix_seconds(SUNS[3][0]), UNIX_OF_LAST_SUN, "and back again")
	check.ok(_sky.sun_direction(UNIX_OF_LAST_SUN).distance_to(SUNS[3][1]) < CLOSE,
			"sun at Unix %d" % UNIX_OF_LAST_SUN)


func _note(what: String, error: float) -> void:
	_worst[what] = maxf(_worst.get(what, 0.0), error)


func _xyz(triple: Array) -> Vector3:
	return Vector3(triple[0], triple[1], triple[2])


func _test_reference(check: Checks) -> void:
	var rows: Array = JsonFile.read(REFERENCE).get("rows", [])
	check.ok(rows.size() >= 12, "reference moments are read")
	for row: Dictionary in rows:
		var clock: float = row["unix"]
		# Unix seconds of these years are 64-bit floats a quarter of a microsecond apart.
		check.near(_sky.epoch_seconds(clock), row["epoch"], "epoch of Unix %d" % clock, 1e-6)
		_note("sun", _sky.sun_direction(clock).distance_to(_xyz(row["sun"])))
		var size := _sky.sun_angular_radius(clock)
		var star_radius: float = _described["star"]["radius_m"]
		_note("sun size", absf(size - asin(star_radius / float(row["sun_distance"]))))
		var stars := _sky.star_basis(clock)
		var wanted: Array = row["stars"]
		for axis in 3:
			_note("stars", stars[axis].distance_to(_xyz(wanted[axis])))
		check.near(stars.determinant(), 1.0, "star basis is a rotation")
		var seen := _sky.sky_bodies(clock)
		check.same(seen.size(), row["bodies"].size(), "every neighbour is listed")
		for i in seen.size():
			_check_body(check, seen[i], row["bodies"][i])
	for what: String in _worst:
		var error := String.num_scientific(_worst[what])
		print("  %-26s largest difference from that game  %s" % [what, error])
		check.ok(_worst[what] < CLOSE, "%s differs by %s" % [what, error])


func _check_body(check: Checks, got: Dictionary, wanted: Dictionary) -> void:
	var title: String = got["name"]
	check.same(got["index"], int(wanted["index"]), "%s is in its place" % title)
	var direction := _xyz(wanted["direction"])
	var sun_side := _xyz(wanted["sun_side"])
	_note(title + " direction", (got["direction"] as Vector3).distance_to(direction))
	_note(title + " sun side", (got["sun_side"] as Vector3).distance_to(sun_side))
	var range_m: float = wanted["distance"]
	_note(title + " range, share", absf(float(got["distance"]) / range_m - 1.0))
	var size := asin(float(wanted["radius_m"]) / range_m)
	_note(title + " size", absf(float(got["angular_radius"]) - size))
	var lit := 0.5 * (1.0 + sun_side.dot(-direction))
	_note(title + " lit share", absf(float(got["phase"]) - lit))


func _test_bodies(check: Checks) -> void:
	var seen := _sky.sky_bodies(UNIX_OF_LAST_SUN)
	check.ok(is_same(seen, _sky.sky_bodies(UNIX_OF_LAST_SUN)), "sky bodies are kept per clock")
	var names := seen.map(func(entry: Dictionary) -> String: return entry["name"])
	check.same(names, NEIGHBOURS, "the neighbours, inward first")
	for entry in seen:
		var title: String = entry["name"]
		for key: String in SKY_KEYS:
			check.ok(entry.has(key), "%s states its %s" % [title, key])
		check.near((entry["direction"] as Vector3).length(), 1.0, title + " direction is a unit")
		check.near((entry["sun_side"] as Vector3).length(), 1.0, title + " sun side is a unit")
		check.ok(entry["color"] is Color, title + " has a colour")
		check.ok(entry["phase"] >= 0.0 and entry["phase"] <= 1.0, title + " lit share is a share")
		check.ok(entry["angular_radius"] > 0.0 and entry["angular_radius"] < 1e-4,
				title + " is a point of light from here")
	# An inner planet beside the sun shows its dark side; an outer one is always nearly full.
	var sun := _sky.sun_direction(UNIX_OF_LAST_SUN)
	for entry in seen:
		var elongation := sun.angle_to(entry["direction"])
		if entry["distance"] < _sky_range(UNIX_OF_LAST_SUN) and elongation < 0.5:
			check.ok(entry["phase"] < 0.5, "%s shows its dark side" % entry["name"])
	check.ok(seen[3]["phase"] > 0.9, "the outermost neighbour is nearly full")


# Metres from the body stood on to its star.
func _sky_range(clock: float) -> float:
	return float(_described["star"]["radius_m"]) / sin(_sky.sun_angular_radius(clock))


func _test_constants(check: Checks) -> void:
	check.ok(_sky.band_axis().distance_to(BAND_AXIS.normalized()) < 1e-7, "the star band's axis")
	check.near(_sky.band_axis().length(), 1.0, "the axis is a unit vector", 1e-6)
	check.same(_sky.star_color(), STAR_COLOR, "the star's colour")
	var size := _sky.sun_angular_radius(UNIX_AT_EPOCH)
	check.near(size, 0.00535, "the star's disc near its closest", 1e-5)
	check.near(_sky.sun_direction(UNIX_OF_LAST_SUN).length(), 1.0, "sun direction is a unit")


# The stated day is the turn lengthened by the year, and noon stays put when counted in it.
func _test_solar_day(check: Checks) -> void:
	var home: Dictionary = _described["body"]
	var turn: float = home["spin_hours"] * 3600.0
	var year: float = home["orbit"]["period_days"] * 86400.0
	check.near(_sky.solar_day_seconds(), turn * year / (year - turn), "the day from turn and year",
			1e-6)
	check.near(_sky.solar_day_seconds(), 86605.4847, "the described day, seconds", 1e-3)
	var start := UNIX_OF_LAST_SUN
	var first := _noon_offset_deg(start)
	var widest := 0.0
	for day in NOON_DAYS:
		var offset := _noon_offset_deg(start + day * _sky.solar_day_seconds())
		widest = maxf(widest, absf(wrapf(offset - first, -180.0, 180.0)))
	print("  noon     wanders %.2f degrees over %d days, and does not drift" % [widest, NOON_DAYS])
	check.ok(widest < NOON_LIMIT_DEG, "noon wanders %.2f degrees" % widest)
	var turned := _noon_offset_deg(start + DRIFT_TURNS * turn)
	check.ok(absf(wrapf(turned - first, -180.0, 180.0)) > 150.0,
			"counted in turns, noon drifts away")


# Longitude under the sun, degrees east.
func _noon_offset_deg(clock: float) -> float:
	var sun := _sky.sun_direction(clock)
	return rad_to_deg(atan2(sun.x, sun.z))


# A body may go round another: it is then that body's place plus its own orbit.
func _test_moon(check: Checks) -> void:
	var described: Dictionary = _described.duplicate(true)
	var moon: Dictionary = described["neighbours"][2].duplicate(true)
	moon["index"] = 9
	moon["name"] = "A moon"
	moon["orbit"]["parent"] = 3
	moon["orbit"]["a_m"] = 5000.0
	moon["orbit"]["period_days"] = 2.5
	described["neighbours"].append(moon)
	var sky := SystemSky.new(described)
	var seen := sky.sky_bodies(UNIX_OF_LAST_SUN)
	check.same(seen.size(), 5, "the moon is listed")
	var parent: Dictionary = seen[2]
	var child: Dictionary = seen[4]
	var apart: Vector3 = child["direction"] * float(child["distance"]) \
			- parent["direction"] * float(parent["distance"])
	var reach: float = 5000.0 * (1.0 + float(moon["orbit"]["ecc"]))
	var nearest: float = 5000.0 * (1.0 - float(moon["orbit"]["ecc"]))
	check.ok(apart.length() < reach * 1.001 and apart.length() > nearest * 0.999,
			"the moon is %.0f m from its planet" % apart.length())
	check.same(_sky.sky_bodies(UNIX_OF_LAST_SUN).size(), 4, "the first sky is untouched")


func _test_stands_alone(check: Checks) -> void:
	var text := FileAccess.get_file_as_string(SOURCE)
	check.ok(text.length() > 0, "the source is read")
	for tie: String in TIES:
		check.ok(not text.contains(tie), "the source does not use %s" % tie)


# What the sky asks for every frame must stay far below a frame's time.
func _test_cost(check: Checks) -> void:
	var started := Time.get_ticks_usec()
	for frame in COST_FRAMES:
		var clock := UNIX_OF_LAST_SUN + frame / 60.0
		_sky.sun_direction(clock)
		_sky.star_basis(clock)
		_sky.sky_bodies(clock)
	var each := float(Time.get_ticks_usec() - started) / COST_FRAMES
	print("  cost     %.1f microseconds a frame for sun, stars and sky bodies" % each)
	check.ok(each < COST_LIMIT_USEC, "a frame's sky costs %.1f microseconds" % each)
