# Checks the water film and snow cover on the ground: how they build, wear off and stay shared.
extends SceneTree

const GroundMoisture := preload("res://src/weather/ground_moisture.gd")
const WeatherField := preload("res://src/weather/weather_field.gd")
const Scripted := preload("res://tests/weather/scripted_weather.gd")
const Checks := preload("res://tests/support/checks.gd")
const CLOCK := 1798243200.0
const PLACE := Vector3(0.42, 0.62, 0.66)
const NOON_SUN := Vector3(0.42, 0.62, 0.66)
# Three degrees below the horizon at PLACE, where melting is most sensitive to the sun.
const LOW_SUN := Vector3(0.8203, -0.0193, -0.5717)
const MINUTE := 60.0
const DAY := 86400.0
const STEP := GroundMoisture.STEP
const WINDOW := GroundMoisture.WINDOW_STEPS * STEP
const EXPECTED_CHECKS := 1020
const FROST := -6.0
const MILD := 8.0
const WARM := 12.0

var _check := Checks.new()


func _init() -> void:
	_test_snow_builds_and_outlasts()
	_test_melts_faster_warm_and_sunny()
	_test_rain_wets_then_dries()
	_test_same_for_late_arrivals(Vector3.ZERO, 1e-9, "no sun in the sky")
	_test_same_for_late_arrivals(LOW_SUN, 1e-3, "a sun handed in each frame")
	_test_solar_day()
	_test_follow_matches_definition()
	_test_no_jump_at_restart()
	_test_real_weather_has_ground_state()
	_measure_catch_up()
	_check.finish(self, "ground", EXPECTED_CHECKS)


# Runs the bare model for some minutes under steady weather: (rain, snow, temperature, sunlight).
func _run(ground: Vector2, minutes: float, weather: Vector4) -> Vector2:
	for i in int(minutes * MINUTE / STEP):
		ground = GroundMoisture.advance(ground, weather.x, weather.y, weather.z, weather.w, STEP)
	return ground


func _test_snow_builds_and_outlasts() -> void:
	var snowfall := Vector4(0.0, 0.8, FROST, 0.0)
	var early := _run(Vector2.ZERO, 1.0, snowfall)
	var late := _run(Vector2.ZERO, 8.0, snowfall)
	var hour_later := _run(late, 60.0, Vector4(0.0, 0.0, FROST, 0.3))
	_check.ok(early.y > 0.2 and early.y < 0.6, "a minute of snow lies thin (%.2f)" % early.y)
	_check.ok(late.y > 0.9, "eight minutes of snow cover the ground (%.2f)" % late.y)
	_check.same(hour_later.y, late.y, "snow that fell in frost is still there an hour later")
	_check.ok(late.x < 0.01, "frozen ground is not wet")


func _test_melts_faster_warm_and_sunny() -> void:
	var snowy := Vector2(0.0, 1.0)
	var cold := _run(snowy, 5.0, Vector4(0.0, 0.0, -3.0, 1.0))
	var dark := _run(snowy, 5.0, Vector4(0.0, 0.0, MILD, 0.0))
	var sunny := _run(snowy, 5.0, Vector4(0.0, 0.0, MILD, 1.0))
	var rainy := _run(snowy, 5.0, Vector4(1.0, 0.0, MILD, 0.0))
	var long_sun := _run(snowy, 12.0, Vector4(0.0, 0.0, MILD, 1.0))
	_check.same(cold.y, 1.0, "snow does not melt in frost, even in sunlight")
	_check.ok(dark.y < 1.0 and dark.y > 0.6, "snow melts slowly on a mild night (%.2f)" % dark.y)
	_check.ok(sunny.y < dark.y - 0.4, "sun melts it much faster (%.2f)" % sunny.y)
	_check.ok(rainy.y < dark.y - 0.4, "rain melts it much faster (%.2f)" % rainy.y)
	_check.ok(sunny.x > 0.15, "meltwater wets the ground (%.2f)" % sunny.x)
	_check.same(long_sun.y, 0.0, "twelve sunny minutes clear the snow")


func _test_rain_wets_then_dries() -> void:
	var dry_night := Vector4(0.0, 0.0, WARM, 0.0)
	var wet := _run(Vector2.ZERO, 3.0, Vector4(0.8, 0.0, WARM, 0.0))
	var soon := _run(wet, 3.0, dry_night)
	var dark := _run(wet, 15.0, dry_night)
	var sunny := _run(wet, 15.0, Vector4(0.0, 0.0, WARM, 1.0))
	_check.ok(wet.x > 0.8, "three minutes of rain soak the ground (%.2f)" % wet.x)
	_check.ok(soon.x > 0.4 and soon.x < wet.x, "the ground stays wet after rain (%.2f)" % soon.x)
	_check.ok(dark.x < 0.15, "it dries within a quarter of an hour (%.2f)" % dark.x)
	_check.ok(sunny.x < dark.x * 0.2, "and far sooner in sunlight (%.3f, %.3f)" % [sunny.x, dark.x])


# Rain, then snow in frost, then a cold clear spell and a thaw, around CLOCK.
func _spells() -> Scripted:
	var weather := Scripted.new()
	weather.add(CLOCK - 80.0 * MINUTE, Vector4(0.0, 0.0, 9.0, 0.1))
	weather.add(CLOCK - 50.0 * MINUTE, Vector4(0.7, 0.0, 9.0, 0.9))
	weather.add(CLOCK - 20.0 * MINUTE, Vector4(0.0, 0.6, -4.0, 0.9))
	weather.add(CLOCK + 15.0 * MINUTE, Vector4(0.0, 0.0, -2.0, 0.2))
	weather.add(CLOCK + 60.0 * MINUTE, Vector4(0.0, 0.0, 9.0, 0.1))
	return weather


func _test_same_for_late_arrivals(sun: Vector3, allowed: float, title: String) -> void:
	var weather := _spells()
	var early := GroundMoisture.new(weather)
	var late := GroundMoisture.new(weather)
	var worst := 0.0
	var compared := 0
	for i in 2000:
		var clock := CLOCK - 30.0 * MINUTE + i * 2.7
		var sun_now := sun.rotated(Vector3.UP, -TAU * (clock - CLOCK) / DAY)
		var is_early_ready := early.follow(PLACE, clock, sun_now, 40)
		if clock < CLOCK + 3.0 * MINUTE or not late.follow(PLACE, clock, sun_now, 40):
			continue
		if is_early_ready:
			worst = maxf(worst, (early.state - late.state).length())
			compared += 1
	_check.ok(compared > 500, "the late arrival catches up (%d moments compared)" % compared)
	_check.ok(worst <= allowed, "early and late arrivals agree with %s (%.10f)" % [title, worst])
	print("ground: early and late arrivals differ by at most %.10f with %s" % [worst, title])


# The ground's past is lit by the sun now carried back round the pole, at the rate of the solar
# day it is told of.
func _test_solar_day() -> void:
	var earthly := GroundMoisture.new(_spells())
	var hurried := GroundMoisture.new(_spells())
	hurried.solar_day_seconds = DAY / 24.0
	# Five minutes into the thaw, with the sun near the horizon.
	var clock := CLOCK + 20.0 * MINUTE
	var a := earthly.at(PLACE, clock, LOW_SUN)
	var b := hurried.at(PLACE, clock, LOW_SUN)
	var again := GroundMoisture.new(_spells()).at(PLACE, clock, LOW_SUN)
	_check.same(a, again, "the same sun and solar day give the same ground")
	var apart := (a - b).length()
	_check.ok(apart > 1e-4, "a shorter solar day gives another (%.5f)" % apart)


func _test_follow_matches_definition() -> void:
	var follower := GroundMoisture.new(_spells())
	for i in 400:
		var clock := CLOCK - 10.0 * MINUTE + i * 13.3
		if not follower.follow(PLACE, clock, NOON_SUN, 60):
			continue
		var defined := follower.at(PLACE, clock, NOON_SUN)
		var gap := (follower.state - defined).length()
		_check.ok(gap < 1e-9, "following equals working it out afresh")
	var moved := follower.at(Vector3(0.0, 0.0, 1.0), CLOCK, NOON_SUN)
	var same_cell := follower.at(Vector3(0.004, 0.003, 1.0), CLOCK, NOON_SUN)
	_check.same(moved, same_cell, "two people standing together share one history")


func _test_no_jump_at_restart() -> void:
	var follower := GroundMoisture.new(_spells())
	var restart := ceilf(CLOCK / WINDOW) * WINDOW
	var seen := 0.0
	var worst := 0.0
	var last := Vector2.INF
	for i in 1200:
		var clock := restart - 300.0 + i * 0.5
		follower.follow(PLACE, clock, NOON_SUN, GroundMoisture.UNLIMITED)
		if last.is_finite():
			worst = maxf(worst, (follower.state - last).length())
		last = follower.state
		seen = maxf(seen, last.y)
	_check.ok(seen > 0.5, "snow lies across the restart (%.2f)" % seen)
	_check.ok(worst < 0.003, "nothing jumps when a chain starts again (%.5f a step)" % worst)


func _test_real_weather_has_ground_state() -> void:
	var ground := GroundMoisture.new(WeatherField.new(20261226, 637.494))
	var wet := 0
	var snowy := 0
	for i in 600:
		var lat := asin(-1.0 + 2.0 * (i + 0.5) / 600.0)
		var lon := i * 2.399963
		var d := Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))
		var state := ground.at(d, CLOCK + i * 977.0, NOON_SUN)
		var least := minf(state.x, state.y)
		var most := maxf(state.x, state.y)
		_check.ok(least >= 0.0 and most <= 1.0, "state within 0..1")
		wet += 1 if state.x > 0.1 else 0
		snowy += 1 if state.y > 0.1 else 0
	_check.ok(wet > 20 and wet < 500, "some of the planet is wet (%d of 600 places)" % wet)
	_check.ok(snowy > 5 and snowy < 400, "some of the planet lies under snow (%d of 600)" % snowy)


# Prints what the longest catch-up costs: both chains at their oldest, just before a restart.
func _measure_catch_up() -> void:
	var ground := GroundMoisture.new(WeatherField.new(20261226, 637.494))
	var worst_moment := ceilf(CLOCK / (2.0 * WINDOW)) * 2.0 * WINDOW - 1.0
	var steps := 3 * GroundMoisture.WINDOW_STEPS + GroundMoisture.CHAINS
	const ROUNDS := 20
	var start := Time.get_ticks_usec()
	for i in ROUNDS:
		ground.at(PLACE.rotated(Vector3.UP, i * 0.3), worst_moment, NOON_SUN)
	var each := (Time.get_ticks_usec() - start) / float(ROUNDS)
	print("ground: the longest catch-up is %d steps and took %.2f ms here (%.1f us a step)"
		% [steps, each / 1000.0, each / steps])
