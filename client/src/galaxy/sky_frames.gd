# Rotations between the sky's frames: J2000 equator, equator of date, turning Earth, galaxy.
extends RefCounted

const SpaceMath := preload("res://src/galaxy/space_math.gd")

const ARCSECOND := PI / 648000.0
# Greenwich mean sidereal time (IAU 1982), degrees: constant, per UT day, per century^2,
# per century^3.
const SIDEREAL_TIME := [280.46061837, 360.98564736629, 0.000387933, -1.0 / 38710000.0]
# IAU 1976 precession angles zeta, z and theta in arcseconds per century^1..3.
const PRECESSION_ZETA := [2306.2181, 0.30188, 0.017998]
const PRECESSION_Z := [2306.2181, 1.09468, 0.018203]
const PRECESSION_THETA := [2004.3109, -0.42665, -0.041833]
# Rows of the J2000 equatorial to galactic rotation (ESA, Hipparcos catalogue vol. 1).
const GALACTIC_X := Vector3(-0.0548755604, -0.8734370902, -0.4838350155)
const GALACTIC_Y := Vector3(0.4941094279, -0.4448296300, 0.7469822445)
const GALACTIC_Z := Vector3(-0.8676661490, -0.1980763734, 0.4559837762)


# Equator of date to the game's Earth frame (+Y north, longitude 0 at +Z, 90 east at +X),
# from the Greenwich mean sidereal time at a count of UT days since J2000.
static func earth_spin(days: float) -> Basis:
	var t := days / SpaceMath.DAYS_PER_CENTURY
	var angle := deg_to_rad(fposmod(SIDEREAL_TIME[0] + SIDEREAL_TIME[1] * days
			+ SIDEREAL_TIME[2] * t * t + SIDEREAL_TIME[3] * t * t * t, 360.0))
	return Basis(Vector3(-sin(angle), 0.0, cos(angle)), Vector3(cos(angle), 0.0, sin(angle)),
			Vector3.UP)


# J2000 equator and equinox to those of date, t centuries past J2000.
static func precession(t: float) -> Basis:
	var zeta := _cubic(PRECESSION_ZETA, t) * ARCSECOND
	var z := _cubic(PRECESSION_Z, t) * ARCSECOND
	var theta := _cubic(PRECESSION_THETA, t) * ARCSECOND
	return Basis(Vector3.BACK, z) * Basis(Vector3.UP, -theta) * Basis(Vector3.BACK, zeta)


# J2000 equator to galactic axes: x to the galactic centre, z to the north galactic pole.
static func galactic_from_equatorial() -> Basis:
	return Basis(GALACTIC_X, GALACTIC_Y, GALACTIC_Z).transposed()


static func _cubic(rates: Array, t: float) -> float:
	return t * (rates[0] + t * (rates[1] + t * rates[2]))
