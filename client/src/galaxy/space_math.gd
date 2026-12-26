# 64-bit astronomical vectors and the Kepler orbit solver.
extends RefCounted

const AU_M := 149597870700.0
const LIGHT_YEAR_M := 9.4607304725808e15
const KILOMETRE := 1000.0
const SECONDS_PER_DAY := 86400.0
const HOURS_PER_DAY := 24.0
const UNIX_EPOCH_JD := 2440587.5
const J2000_JD := 2451545.0
const DAYS_PER_CENTURY := 36525.0
const KEPLER_TOLERANCE := 1e-13
const KEPLER_MAX_STEPS := 40
# Above this eccentricity Newton's method must start from the far end of the orbit.
const STEEP_ECCENTRICITY := 0.8
const DEGENERATE_LENGTH := 1e-300


static func vector(x: float = 0.0, y: float = 0.0, z: float = 0.0) -> PackedFloat64Array:
	return PackedFloat64Array([x, y, z])


static func add(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([a[0] + b[0], a[1] + b[1], a[2] + b[2]])


static func sub(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([a[0] - b[0], a[1] - b[1], a[2] - b[2]])


static func scale(a: PackedFloat64Array, s: float) -> PackedFloat64Array:
	return PackedFloat64Array([a[0] * s, a[1] * s, a[2] * s])


static func mix(a: PackedFloat64Array, b: PackedFloat64Array, t: float) -> PackedFloat64Array:
	return PackedFloat64Array([
		a[0] + (b[0] - a[0]) * t,
		a[1] + (b[1] - a[1]) * t,
		a[2] + (b[2] - a[2]) * t,
	])


static func dot(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


static func cross(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2],
			a[0] * b[1] - a[1] * b[0]])


static func length(a: PackedFloat64Array) -> float:
	return sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


static func distance(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return length(sub(a, b))


static func normalized(a: PackedFloat64Array) -> PackedFloat64Array:
	var size := length(a)
	if size <= DEGENERATE_LENGTH:
		return PackedFloat64Array([1.0, 0.0, 0.0])
	return PackedFloat64Array([a[0] / size, a[1] / size, a[2] / size])


# Unit vector at a longitude and latitude in radians: x at (0, 0), z at the pole.
static func spherical(longitude: float, latitude: float) -> PackedFloat64Array:
	return PackedFloat64Array([cos(latitude) * cos(longitude),
			cos(latitude) * sin(longitude), sin(latitude)])


# Only for directions and for offsets from a nearby origin: Vector3 is 32-bit.
static func to_vector3(a: PackedFloat64Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func from_vector3(v: Vector3) -> PackedFloat64Array:
	return PackedFloat64Array([v.x, v.y, v.z])


# Julian date of a clock in Unix seconds.
static func julian_date(clock: float) -> float:
	return clock / SECONDS_PER_DAY + UNIX_EPOCH_JD


# Eccentric anomaly E of M = E - e sin E, for 0 <= e < 1.
static func solve_kepler(mean_anomaly: float, eccentricity: float) -> float:
	var m := fposmod(mean_anomaly + PI, TAU) - PI
	var anomaly := m if eccentricity < STEEP_ECCENTRICITY else PI * signf(m)
	for i in KEPLER_MAX_STEPS:
		var error := anomaly - eccentricity * sin(anomaly) - m
		var step := error / (1.0 - eccentricity * cos(anomaly))
		anomaly -= step
		if absf(step) < KEPLER_TOLERANCE:
			break
	return anomaly


# Position on a Kepler ellipse, relative to the focus, in the reference frame the
# angles are measured in. Angles in radians; the result has the unit of semi_major.
static func kepler_position(mean_anomaly: float, semi_major: float, eccentricity: float,
		inclination: float, node: float, periapsis_argument: float) -> PackedFloat64Array:
	var anomaly := solve_kepler(mean_anomaly, eccentricity)
	return ellipse_point(anomaly, semi_major, eccentricity, inclination, node, periapsis_argument)


# The same position from the eccentric anomaly, for drawing whole orbits.
static func ellipse_point(eccentric_anomaly: float, semi_major: float, eccentricity: float,
		inclination: float, node: float, periapsis_argument: float) -> PackedFloat64Array:
	var x := semi_major * (cos(eccentric_anomaly) - eccentricity)
	var y := semi_major * sqrt(1.0 - eccentricity * eccentricity) * sin(eccentric_anomaly)
	return _from_orbit_plane(x, y, inclination, node, periapsis_argument)


# Rz(node) * Rx(inclination) * Rz(periapsis_argument) applied to (x, y, 0).
static func _from_orbit_plane(x: float, y: float, inclination: float, node: float,
		periapsis_argument: float) -> PackedFloat64Array:
	var cn := cos(node)
	var sn := sin(node)
	var cw := cos(periapsis_argument)
	var sw := sin(periapsis_argument)
	var ci := cos(inclination)
	var si := sin(inclination)
	return PackedFloat64Array([
		(cn * cw - sn * sw * ci) * x + (-cn * sw - sn * cw * ci) * y,
		(sn * cw + cn * sw * ci) * x + (-sn * sw + cn * cw * ci) * y,
		(sw * si) * x + (cw * si) * y,
	])
