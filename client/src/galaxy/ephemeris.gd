# Where the Sun, the Moon and the planets are at a given clock, in space and in Earth's sky.
extends RefCounted

const SpaceMath := preload("res://src/galaxy/space_math.gd")
const SolFile := preload("res://src/galaxy/sol_file.gd")
const SkyFrames := preload("res://src/galaxy/sky_frames.gd")
const StarCatalog := preload("res://src/galaxy/star_catalog.gd")

const SUN := SolFile.SUN
const EARTH := SolFile.EARTH
const MOON := SolFile.MOON
# Terrestrial Time minus UTC, fixed at its value since 2017.
const TERRESTRIAL_TIME_LEAD := 69.184
# General precession in longitude, degrees per century^1..2.
const PRECESSION_LONGITUDE := [1.3969713, 0.0003086]
const MOON_PATH_SAMPLES_MIN := 8

static var _loaded := false
static var _load_tried := false
static var _bodies := {}
static var _order := PackedStringArray()
static var _sky_ids := PackedStringArray()
static var _moon_series := {}
static var _moon_mass_share := 0.0
static var _equatorial_from_ecliptic := Basis.IDENTITY
static var _clock := NAN
static var _positions := {}
static var _star_basis := Basis.IDENTITY
static var _star_basis_fresh := false
static var _sky: Array[Dictionary] = []
static var _sky_fresh := false


# Reads the Solar System and the star catalogue from the galaxy pack.
static func load_data() -> void:
	_load_tried = true
	var sol := SolFile.new()
	if not sol.read():
		return
	_equatorial_from_ecliptic = sol.equatorial_from_ecliptic
	_bodies = sol.bodies
	_order = sol.order
	_sky_ids = sol.naked_eye
	_moon_series = sol.moon_series
	_loaded = _bodies.has(EARTH) and _bodies.has(MOON) and _bodies.has(SUN)
	if _loaded:
		var moon_gm: float = _bodies[MOON]["gm"]
		_moon_mass_share = moon_gm / (moon_gm + float(_bodies[EARTH]["gm"]))
	_clock = NAN
	StarCatalog.load_data(_equatorial_from_ecliptic.transposed())


static func is_loaded() -> bool:
	return _loaded


# Julian centuries of Terrestrial Time since J2000, for a clock in Unix seconds.
static func julian_centuries(clock: float) -> float:
	var date := SpaceMath.julian_date(clock + TERRESTRIAL_TIME_LEAD)
	return (date - SpaceMath.J2000_JD) / SpaceMath.DAYS_PER_CENTURY


# The Sun, the planets outward, then the Moon.
static func body_ids() -> PackedStringArray:
	return _order


# Radius, mass, spin, colour and the rest of one body; empty if unknown. Read only.
static func body(id: String) -> Dictionary:
	return _bodies.get(id, {})


# Heliocentric metres in the J2000 ecliptic frame: x to the March equinox, z to its north
# pole. Geometric: no light-time or aberration.
static func body_position(id: String, clock: float) -> PackedFloat64Array:
	_sync(clock)
	if not _loaded:
		return SpaceMath.vector()
	if not _positions.has(id):
		_positions[id] = _compute_position(id, julian_centuries(clock))
	return _positions[id]


# Unit vector to the Sun in Earth's own frame: +Y the north pole, longitude 0 at +Z.
static func sun_direction(clock: float) -> Vector3:
	var to_sun := SpaceMath.scale(body_position(EARTH, clock), -1.0)
	return _to_body_fixed(to_sun, clock)


# Rotation taking directions on the J2000 equator's axes to Earth's own frame.
static func star_basis(clock: float) -> Basis:
	_sync(clock)
	if not _star_basis_fresh:
		var days := SpaceMath.julian_date(clock) - SpaceMath.J2000_JD
		_star_basis = SkyFrames.earth_spin(days) * SkyFrames.precession(julian_centuries(clock))
		_star_basis_fresh = true
	return _star_basis


# The Moon and the naked-eye planets from Earth's centre, in Earth's own frame. phase is
# the lit fraction of the disc; sun_side points from the body to the Sun. Read only.
static func sky_bodies(clock: float) -> Array[Dictionary]:
	_sync(clock)
	if not _sky_fresh:
		_sky.clear()
		for id in _sky_ids:
			_sky.append(_seen_from_earth(id, clock))
		_sky_fresh = true
	return _sky


# Unit vector on the J2000 equator's axes: x to the equinox, z to the celestial pole.
static func equatorial_to_direction(ra_deg: float, dec_deg: float) -> Vector3:
	return SpaceMath.to_vector3(SpaceMath.spherical(deg_to_rad(ra_deg), deg_to_rad(dec_deg)))


# Galactic longitude and latitude in degrees, as (l, b).
static func equatorial_to_galactic(ra_deg: float, dec_deg: float) -> Vector2:
	var along := SkyFrames.galactic_from_equatorial() * equatorial_to_direction(ra_deg, dec_deg)
	var longitude := fposmod(rad_to_deg(atan2(along.y, along.x)), 360.0)
	return Vector2(longitude, rad_to_deg(asin(clampf(along.z, -1.0, 1.0))))


static func equatorial_from_ecliptic() -> Basis:
	return _equatorial_from_ecliptic


# Rotation from a body's own frame (+Y its north pole) to the ecliptic frame.
# Exact for Earth; other bodies turn about their true pole from an arbitrary meridian.
static func body_orientation(id: String, clock: float) -> Basis:
	if id == EARTH:
		return (star_basis(clock) * _equatorial_from_ecliptic).transposed()
	var pole: Vector3 = body(id).get("pole", Vector3.BACK)
	var side := pole.cross(Vector3.RIGHT).normalized()
	var hours: float = body(id).get("rotation_hours", 0.0)
	if is_zero_approx(hours):
		return Basis(side, pole, side.cross(pole))
	var days := julian_centuries(clock) * SpaceMath.DAYS_PER_CENTURY
	var turns := days * SpaceMath.HOURS_PER_DAY / hours
	return Basis(pole, fposmod(turns, 1.0) * TAU) * Basis(side, pole, side.cross(pole))


# One revolution of a body as flat x, y, z triples starting at the body itself:
# heliocentric metres for a planet, geocentric metres for the Moon.
static func orbit_path(id: String, clock: float, samples: int) -> PackedFloat64Array:
	var t := julian_centuries(clock)
	if id == MOON:
		return _moon_path(t, maxi(samples, MOON_PATH_SAMPLES_MIN))
	var path := PackedFloat64Array()
	if not body(id).has("elements"):
		return path
	var orbit := SolFile.orbit_at(body(id)["elements"], t)
	var start := SpaceMath.solve_kepler(
			orbit[SolFile.MEAN_LONGITUDE] - orbit[SolFile.PERIHELION], orbit[SolFile.ECCENTRICITY])
	for i in samples + 1:
		path.append_array(SpaceMath.ellipse_point(start + TAU * i / samples,
				orbit[SolFile.SEMI_MAJOR], orbit[SolFile.ECCENTRICITY],
				orbit[SolFile.INCLINATION], orbit[SolFile.NODE],
				orbit[SolFile.PERIHELION] - orbit[SolFile.NODE]))
	return path


# The Moon relative to Earth's centre, metres in the ecliptic frame.
static func moon_offset(clock: float) -> PackedFloat64Array:
	return SpaceMath.sub(body_position(MOON, clock), body_position(EARTH, clock))


# The star catalogue, brightest first; a star's direction is on the J2000 equator's axes
# and its distance_ly is -1 when unknown. Read only.
static func stars() -> Array[Dictionary]:
	return StarCatalog.stars


static func _sync(clock: float) -> void:
	if clock == _clock:
		return
	if not _load_tried:
		load_data()
	_clock = clock
	_positions.clear()
	_star_basis_fresh = false
	_sky_fresh = false


static func _compute_position(id: String, t: float) -> PackedFloat64Array:
	if id == MOON:
		return SpaceMath.add(_compute_position(EARTH, t), _moon_geocentric(t))
	if not body(id).has("elements"):
		return SpaceMath.vector()
	var orbit := SolFile.orbit_at(body(id)["elements"], t)
	var position := SpaceMath.kepler_position(
			orbit[SolFile.MEAN_LONGITUDE] - orbit[SolFile.PERIHELION],
			orbit[SolFile.SEMI_MAJOR], orbit[SolFile.ECCENTRICITY], orbit[SolFile.INCLINATION],
			orbit[SolFile.NODE], orbit[SolFile.PERIHELION] - orbit[SolFile.NODE])
	if id != EARTH:
		return position
	# Earth's elements are those of the Earth-Moon barycentre.
	return SpaceMath.sub(position, SpaceMath.scale(_moon_geocentric(t), _moon_mass_share))


# The Moon from Earth's centre, metres in the ecliptic frame, from its position series.
static func _moon_geocentric(t: float) -> PackedFloat64Array:
	var mean: PackedFloat64Array = _moon_series["longitude_mean"]
	var longitude := mean[0] + mean[1] * t + _series_sum(_moon_series["longitude"], t, false)
	# The series is on the equinox of date; this brings it back to that of J2000.
	longitude -= PRECESSION_LONGITUDE[0] * t + PRECESSION_LONGITUDE[1] * t * t
	var latitude := deg_to_rad(_series_sum(_moon_series["latitude"], t, false))
	var parallax: float = _moon_series["parallax_mean"]
	parallax += _series_sum(_moon_series["parallax"], t, true)
	var range_m := float(_bodies[EARTH]["radius_m"]) / sin(deg_to_rad(parallax))
	longitude = deg_to_rad(longitude)
	return SpaceMath.vector(range_m * cos(latitude) * cos(longitude),
			range_m * cos(latitude) * sin(longitude), range_m * sin(latitude))


static func _series_sum(terms: PackedFloat64Array, t: float, cosine: bool) -> float:
	var total := 0.0
	for i in range(0, terms.size(), 3):
		var angle := deg_to_rad(terms[i + 1] + terms[i + 2] * t)
		total += terms[i] * (cos(angle) if cosine else sin(angle))
	return total


static func _moon_path(t: float, samples: int) -> PackedFloat64Array:
	var period: float = body(MOON)["mean_orbit"].get("sidereal_period_days", 0.0)
	var path := PackedFloat64Array()
	for i in samples + 1:
		var later := period * i / samples / SpaceMath.DAYS_PER_CENTURY
		path.append_array(_moon_geocentric(t + later))
	return path


static func _to_body_fixed(ecliptic: PackedFloat64Array, clock: float) -> Vector3:
	var unit := SpaceMath.to_vector3(SpaceMath.normalized(ecliptic))
	return (star_basis(clock) * (_equatorial_from_ecliptic * unit)).normalized()


static func _seen_from_earth(id: String, clock: float) -> Dictionary:
	var place := body_position(id, clock)
	var from_earth := SpaceMath.sub(place, body_position(EARTH, clock))
	var range_m := SpaceMath.length(from_earth)
	var to_sun := SpaceMath.scale(place, -1.0)
	var to_earth := SpaceMath.scale(from_earth, -1.0)
	var lit := SpaceMath.dot(SpaceMath.normalized(to_sun), SpaceMath.normalized(to_earth))
	var entry: Dictionary = body(id)
	return {
		"id": id,
		"name": entry["name"],
		"direction": _to_body_fixed(from_earth, clock),
		"angular_radius": asin(clampf(float(entry["radius_m"]) / range_m, 0.0, 1.0)),
		"color": entry["color"],
		"phase": 0.5 * (1.0 + lit),
		"sun_side": _to_body_fixed(to_sun, clock),
		"distance": range_m,
	}
