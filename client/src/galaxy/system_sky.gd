# The sky over one body of a described star system: what Ephemeris answers for Earth.
extends RefCounted

# Another game runs this same file: it may name no autoload, load no script and have no class name.

const DAY_SECONDS := 86400.0
const HOUR_SECONDS := 3600.0
const KEPLER_STEPS := 7
const KEPLER_TOLERANCE := 1e-13
# The parent of a body that goes round the star itself.
const STAR := -1

var _unix_at_epoch := 0.0
var _star := {}
var _home := {}
var _neighbours: Array = []
var _orbits := {}
var _band_axis := Vector3.UP
var _clock := NAN
var _places := {}
# Rows of the rotation taking the system's own axes (+X its equinox, +Z its north) to the
# body's: +Y the north pole, longitude 0 at +Z, 90 degrees east at +X.
var _turn := PackedFloat64Array()
var _sky: Array[Dictionary] = []
var _sky_fresh := false


# description is the `sky` of a server's manifest.
func _init(description: Dictionary) -> void:
	_unix_at_epoch = description["clock"]["unix_at_epoch"]
	_star = description["star"]
	_home = description["body"]
	_neighbours = description["neighbours"]
	for entry: Dictionary in [_home] + _neighbours:
		_orbits[int(entry["index"])] = entry["orbit"]
	var axis: Array = description["band_axis"]
	_band_axis = Vector3(axis[0], axis[1], axis[2]).normalized()


# Unit vector to the star in the body's own frame, for a clock in Unix seconds.
func sun_direction(clock: float) -> Vector3:
	_sync(clock)
	return -_to_body_fixed(_place(_home_index()))


# Rotation taking directions on the system's axes to the body's own frame.
func star_basis(clock: float) -> Basis:
	_sync(clock)
	return Basis(Vector3(_turn[0], _turn[3], _turn[6]), Vector3(_turn[1], _turn[4], _turn[7]),
			Vector3(_turn[2], _turn[5], _turn[8]))


# Every other body of the system, in this one's frame and metres. Read only. phase is the lit
# fraction of the disc; sun_side points from the body to the star.
func sky_bodies(clock: float) -> Array[Dictionary]:
	_sync(clock)
	if not _sky_fresh:
		_sky.clear()
		for entry: Dictionary in _neighbours:
			_sky.append(_seen_from_home(entry))
		_sky_fresh = true
	return _sky


# From one noon to the next, on average over the body's year.
func solar_day_seconds() -> float:
	return _home["solar_day_seconds"]


# The pole of the band of stars, on the system's axes.
func band_axis() -> Vector3:
	return _band_axis


func star_color() -> Color:
	var color: Array = _star["color"]
	return Color(color[0], color[1], color[2])


# Half the angle the star's disc covers from the body's centre, in radians.
func sun_angular_radius(clock: float) -> float:
	_sync(clock)
	var range_m := _length(_place(_home_index()))
	return asin(clampf(float(_star["radius_m"]) / range_m, 0.0, 1.0))


# Seconds on the described system's own calendar for a clock in Unix seconds.
func epoch_seconds(clock: float) -> float:
	return clock - _unix_at_epoch


func unix_seconds(epoch: float) -> float:
	return epoch + _unix_at_epoch


func _home_index() -> int:
	return int(_home["index"])


func _sync(clock: float) -> void:
	if clock == _clock:
		return
	_clock = clock
	_places.clear()
	_sky_fresh = false
	var epoch := epoch_seconds(clock)
	var turns := epoch / (float(_home["spin_hours"]) * HOUR_SECONDS) + float(_home["spin_phase"])
	var spin := TAU * fposmod(turns, 1.0)
	var tilt: float = _home["tilt"]
	_turn = PackedFloat64Array([
		-sin(spin), cos(spin) * cos(tilt), -cos(spin) * sin(tilt),
		0.0, sin(tilt), cos(tilt),
		cos(spin), sin(spin) * cos(tilt), -sin(spin) * sin(tilt),
	])


# Metres from the star on the system's axes. Geometric: no light-time.
func _place(index: int) -> PackedFloat64Array:
	if _places.has(index):
		return _places[index]
	var orbit: Dictionary = _orbits[index]
	var days := epoch_seconds(_clock) / DAY_SECONDS
	var mean_longitude := float(orbit["mean_lon0"]) \
			+ TAU * fposmod(days / float(orbit["period_days"]), 1.0)
	var mean_anomaly := mean_longitude - float(orbit["peri"]) - float(orbit["asc"])
	var place := _kepler_position(mean_anomaly, orbit["a_m"], orbit["ecc"], orbit["inc"],
			orbit["asc"], orbit["peri"])
	var parent := int(orbit["parent"])
	if parent != STAR:
		var around := _place(parent)
		place = PackedFloat64Array([
			around[0] + place[0], around[1] + place[1], around[2] + place[2]])
	_places[index] = place
	return place


func _seen_from_home(entry: Dictionary) -> Dictionary:
	var place := _place(int(entry["index"]))
	var home := _place(_home_index())
	var from_home := PackedFloat64Array([
		place[0] - home[0], place[1] - home[1], place[2] - home[2]])
	var range_m := _length(from_home)
	var from_sun := _unit(place)
	var toward := _unit(from_home)
	var lit := from_sun[0] * toward[0] + from_sun[1] * toward[1] + from_sun[2] * toward[2]
	var color: Array = entry["color"]
	return {
		"index": int(entry["index"]),
		"name": entry["name"],
		"direction": _to_body_fixed(from_home),
		"angular_radius": asin(clampf(float(entry["radius_m"]) / range_m, 0.0, 1.0)),
		"color": Color(color[0], color[1], color[2]),
		"phase": 0.5 * (1.0 + lit),
		"sun_side": -_to_body_fixed(place),
		"distance": range_m,
	}


# The unit vector along a vector on the system's axes, in the body's own frame.
func _to_body_fixed(along: PackedFloat64Array) -> Vector3:
	var unit := _unit(along)
	return Vector3(
		_turn[0] * unit[0] + _turn[1] * unit[1] + _turn[2] * unit[2],
		_turn[3] * unit[0] + _turn[4] * unit[1] + _turn[5] * unit[2],
		_turn[6] * unit[0] + _turn[7] * unit[1] + _turn[8] * unit[2])


static func _unit(a: PackedFloat64Array) -> PackedFloat64Array:
	var size := _length(a)
	return PackedFloat64Array([a[0] / size, a[1] / size, a[2] / size])


static func _length(a: PackedFloat64Array) -> float:
	return sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


# Eccentric anomaly E of M = E - e sin E.
static func _solve_kepler(mean_anomaly: float, eccentricity: float) -> float:
	var m := fposmod(mean_anomaly + PI, TAU) - PI
	var anomaly := m + eccentricity * sin(m) * (1.0 + eccentricity * cos(m))
	for i in KEPLER_STEPS:
		var error := anomaly - eccentricity * sin(anomaly) - m
		var step := error / (1.0 - eccentricity * cos(anomaly))
		anomaly -= step
		if absf(step) < KEPLER_TOLERANCE:
			break
	return anomaly


# Position on a Kepler ellipse from its focus: Rz(node) * Rx(inclination) * Rz(periapsis)
# applied to the point in the orbit's plane.
static func _kepler_position(mean_anomaly: float, semi_major: float, eccentricity: float,
		inclination: float, node: float, periapsis: float) -> PackedFloat64Array:
	var anomaly := _solve_kepler(mean_anomaly, eccentricity)
	var x := semi_major * (cos(anomaly) - eccentricity)
	var y := semi_major * sqrt(maxf(0.0, 1.0 - eccentricity * eccentricity)) * sin(anomaly)
	var cn := cos(node)
	var sn := sin(node)
	var cw := cos(periapsis)
	var sw := sin(periapsis)
	var ci := cos(inclination)
	var si := sin(inclination)
	return PackedFloat64Array([
		(cn * cw - sn * sw * ci) * x + (-cn * sw - sn * cw * ci) * y,
		(sn * cw + cn * sw * ci) * x + (-sn * sw + cn * cw * ci) * y,
		(sw * si) * x + (cw * si) * y,
	])
