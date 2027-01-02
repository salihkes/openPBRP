# The seeded weather under Earth's own sun, for tests that look for a spell of weather.
extends "res://src/weather/weather_field.gd"

const Ephemeris := preload("res://src/galaxy/ephemeris.gd")


func sun_at(clock: float) -> Vector3:
	return Ephemeris.sun_direction(clock)
