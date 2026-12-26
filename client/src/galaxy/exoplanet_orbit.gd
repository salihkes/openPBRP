# Where a catalogued exoplanet is on its orbit, as seen from here now.
extends RefCounted

const SpaceMath := preload("res://src/galaxy/space_math.gd")


# Fits the orbit plane to the line of sight and the inclination. Transits do not show its
# turn about that line, so the node is put due east on the sky and periapsis at mid-transit.
static func orient(planet: Dictionary, star_place: PackedFloat64Array, inclination: float,
		celestial_pole: PackedFloat64Array) -> void:
	var sight := SpaceMath.normalized(star_place)
	var east := SpaceMath.normalized(SpaceMath.cross(celestial_pole, sight))
	var north := SpaceMath.cross(sight, east)
	planet["node"] = east
	planet["toward_observer"] = SpaceMath.add(SpaceMath.scale(sight, -sin(inclination)),
			SpaceMath.scale(north, cos(inclination)))


# The planet relative to its star, metres in the ecliptic frame.
static func offset(planet: Dictionary, clock: float) -> PackedFloat64Array:
	return _orbit_point(planet, _eccentric_anomaly(planet, clock))


# One revolution as flat x, y, z triples relative to the star, starting at the planet.
static func path(planet: Dictionary, clock: float, samples: int) -> PackedFloat64Array:
	var start := _eccentric_anomaly(planet, clock)
	var out := PackedFloat64Array()
	for i in samples + 1:
		out.append_array(_orbit_point(planet, start + TAU * i / samples))
	return out


static func _eccentric_anomaly(planet: Dictionary, clock: float) -> float:
	var days := SpaceMath.julian_date(clock) - float(planet["transit_epoch_bjd"])
	var mean_anomaly := TAU * fposmod(days / float(planet["period_days"]), 1.0)
	return SpaceMath.solve_kepler(mean_anomaly, planet["eccentricity"])


static func _orbit_point(planet: Dictionary, eccentric_anomaly: float) -> PackedFloat64Array:
	var a: float = planet["semi_major_m"]
	var e: float = planet["eccentricity"]
	var along := a * (cos(eccentric_anomaly) - e)
	var across := a * sqrt(1.0 - e * e) * sin(eccentric_anomaly)
	return SpaceMath.add(SpaceMath.scale(planet["toward_observer"], along),
			SpaceMath.scale(planet["node"], across))
