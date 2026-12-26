# Studs, increments and the axes builders call global on a round planet.
extends RefCounted

const Frame := preload("res://src/planet/surface_frame.gd")
const STUD := 0.2
const SMALL := 1.0e-9
const CENTRE := Vector3.ZERO
const FACING_NORTH := 0.0


static func metres(studs: float) -> float:
	return studs * STUD


static func studs(length: float) -> float:
	return length / STUD


static func metres3(studs_vector: Vector3) -> Vector3:
	return studs_vector * STUD


# The nearest whole number of increments; an increment of zero or less leaves the value alone.
static func snap(value: float, increment: float) -> float:
	if increment <= SMALL:
		return value
	return roundf(value / increment) * increment


# The axes builders call global where a position stands: x east, y up, z south.
static func frame(position: Vector3) -> Basis:
	return Frame.basis(Frame.up(CENTRE, position), FACING_NORTH)


# Latitude, longitude in degrees and height above the planet's radius in metres.
static func coordinates(position: Vector3, radius: float) -> Vector3:
	var place := Frame.coordinates(position)
	return Vector3(place.x, place.y, position.length() - radius)
