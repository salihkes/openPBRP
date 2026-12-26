# Tests the Kepler solver and the orbit geometry against known values.
extends SceneTree

const SpaceMath := preload("res://src/galaxy/space_math.gd")
const Checks := preload("res://tests/support/checks.gd")

# [eccentricity, mean anomaly, eccentric anomaly] in degrees, from the worked table in
# Meeus, Astronomical Algorithms, chapter 30, re-derived by bisection.
const KNOWN_ANOMALIES := [
	[0.1, 5.0, 5.554589], [0.2, 5.0, 6.246908], [0.5, 5.0, 9.950063],
	[0.9, 5.0, 33.344447], [0.99, 2.0, 32.361007], [0.0167, 100.0, 100.939452],
	[0.2056, -170.0, -171.700430],
]
const ANOMALY_TOLERANCE_DEG := 1e-6
const CHECKS := 16


func _init() -> void:
	var check := Checks.new()
	_test_known_anomalies(check)
	_test_residuals(check)
	_test_geometry(check)
	check.finish(self, "space_math", CHECKS)


func _test_known_anomalies(check: Checks) -> void:
	for row: Array in KNOWN_ANOMALIES:
		var anomaly := SpaceMath.solve_kepler(deg_to_rad(row[1]), row[0])
		var what := "E for e=%s M=%s" % [row[0], row[1]]
		check.near(rad_to_deg(anomaly), row[2], what, ANOMALY_TOLERANCE_DEG)


func _test_residuals(check: Checks) -> void:
	var worst := 0.0
	for e_step in 100:
		var e := e_step * 0.0099
		for m_step in 361:
			var m := deg_to_rad(m_step - 180.0)
			var anomaly := SpaceMath.solve_kepler(m, e)
			worst = maxf(worst, absf(wrapf(anomaly - e * sin(anomaly) - m, -PI, PI)))
	check.ok(worst < 1e-12, "Kepler residual %s over e in [0, 0.98]" % worst)
	var wrapped := SpaceMath.solve_kepler(deg_to_rad(725.0), 0.3)
	check.near(wrapped, SpaceMath.solve_kepler(deg_to_rad(5.0), 0.3), "wraps M", 1e-12)


func _test_geometry(check: Checks) -> void:
	var a := SpaceMath.AU_M
	var e := 0.25
	var periapsis := SpaceMath.kepler_position(0.0, a, e, 0.0, 0.0, 0.0)
	check.near(periapsis[0], a * (1.0 - e), "periapsis on +x", 1.0)
	check.near(periapsis[1], 0.0, "periapsis y", 1.0)
	var apoapsis := SpaceMath.kepler_position(PI, a, e, 0.0, 0.0, 0.0)
	check.near(apoapsis[0], -a * (1.0 + e), "apoapsis on -x", 1.0)
	var polar := SpaceMath.kepler_position(0.0, a, 0.0, PI / 2.0, 0.0, PI / 2.0)
	check.near(polar[2], a, "inclined 90 degrees, quarter turn from the node, is at +z", 1.0)
	var turned := SpaceMath.kepler_position(0.0, a, 0.0, 0.0, PI / 2.0, 0.0)
	check.near(turned[1], a, "node at 90 degrees puts periapsis on +y", 1.0)
	var start := SpaceMath.ellipse_point(1.0, a, e, 0.3, 0.7, 1.1)
	var matched := SpaceMath.kepler_position(1.0 - e * sin(1.0), a, e, 0.3, 0.7, 1.1)
	check.near(SpaceMath.distance(start, matched), 0.0, "ellipse_point matches", 1e-3)
	var up := SpaceMath.cross(SpaceMath.vector(1.0), SpaceMath.vector(0.0, 1.0))
	check.near(up[2], 1.0, "cross product is right-handed", 1e-15)
