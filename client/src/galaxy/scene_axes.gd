# The map's own axes: the ecliptic frame turned so that its north is Godot's y.
extends RefCounted

const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const SkyFrames := preload("res://src/galaxy/sky_frames.gd")


static func vector(ecliptic: Vector3) -> Vector3:
	return Vector3(ecliptic.x, ecliptic.z, -ecliptic.y)


# A 64-bit ecliptic place in metres, scaled into map units.
static func point(ecliptic: PackedFloat64Array, units_per_metre: float) -> Vector3:
	return Vector3(ecliptic[0] * units_per_metre, ecliptic[2] * units_per_metre,
			-ecliptic[1] * units_per_metre)


static func basis(ecliptic: Basis) -> Basis:
	return Basis(vector(ecliptic.x), vector(ecliptic.y), vector(ecliptic.z))


# Rotation from map axes to galactic axes (x to the centre, z to the north pole).
static func to_galactic() -> Basis:
	var ecliptic_from_scene := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
	return SkyFrames.galactic_from_equatorial() * Ephemeris.equatorial_from_ecliptic() \
			* ecliptic_from_scene
