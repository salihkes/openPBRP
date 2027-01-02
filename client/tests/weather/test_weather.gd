# Checks that the weather is a pure, continuous function of seed, direction and clock.
extends SceneTree

const WeatherField := preload("res://src/weather/weather_field.gd")
const Thunder := preload("res://src/weather/thunder.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const Checks := preload("res://tests/support/checks.gd")
const RADIUS := 637.494
const CLOCK := 1798243200.0
const JUNE := 1782043200.0
const DAY := 86400.0
const TROPIC := 23.4
const UNIT_KEYS := ["cover", "mass", "rain", "snow", "fog", "storm", "thunder", "blizzard"]
const SCALAR_KEYS := ["cover", "mass", "rain", "snow", "fog", "storm", "thunder", "blizzard",
	"temperature", "gust"]
const EXPECTED_CHECKS := 44656

var _check := Checks.new()


func _init() -> void:
	_test_deterministic()
	_test_ranges_and_tangent_wind()
	_test_seam()
	_test_poles()
	_test_seasons()
	_test_given_sun()
	_test_thunder_schedule()
	_check.finish(self, "weather", EXPECTED_CHECKS)


func _gap(a: Dictionary, b: Dictionary) -> float:
	var worst := 0.0
	for key: String in SCALAR_KEYS:
		var scale := 1.0 if key in UNIT_KEYS else 20.0
		worst = maxf(worst, absf(a[key] - b[key]) / scale)
	return maxf(worst, (a.wind as Vector3).distance_to(b.wind) / 10.0)


func _test_deterministic() -> void:
	var a := WeatherField.new(4242, RADIUS)
	var b := WeatherField.new(4242, RADIUS)
	var other := WeatherField.new(4243, RADIUS)
	var differs := false
	for i in 200:
		var d := Frame.direction(-90.0 + i * 0.9, i * 37.0)
		var clock := CLOCK + i * 911.0
		var first := a.sample(d, clock)
		_check.ok(first == b.sample(d, clock), "same seed gives the same weather at sample %d" % i)
		_check.ok(first == a.sample(d, clock), "repeating sample %d changes nothing" % i)
		differs = differs or _gap(first, other.sample(d, clock)) > 0.01
	_check.ok(differs, "another seed gives other weather")


func _test_ranges_and_tangent_wind() -> void:
	var field := WeatherField.new(7, RADIUS)
	var wet := 0
	for i in 4000:
		var d := Frame.direction(-90.0 + fmod(i * 7.3, 180.0), i * 11.7)
		var wx := field.sample(d, CLOCK + i * 173.0)
		var wind: Vector3 = wx.wind
		for key: String in UNIT_KEYS:
			_check.ok(wx[key] >= 0.0 and wx[key] <= 1.0, "%s within 0..1 (got %f)" % [key, wx[key]])
		_check.ok(wx.temperature > -90.0 and wx.temperature < 70.0, "temperature is earthly")
		_check.ok(absf(wind.dot(d)) < 1e-4, "wind lies along the ground")
		_check.ok(wind.length() < 60.0, "wind speed is bounded")
		wet += 1 if wx.rain + wx.snow > 0.05 else 0
	_check.ok(wet > 40 and wet < 2400, "it rains sometimes but not always (%d of 4000)" % wet)


func _test_seam() -> void:
	var field := WeatherField.new(99, RADIUS)
	for i in 60:
		var latitude := -87.0 + i * 2.9
		var west := field.sample(Frame.direction(latitude, 179.999), CLOCK)
		var east := field.sample(Frame.direction(latitude, -179.999), CLOCK)
		_check.ok(_gap(west, east) < 0.002, "no jump across longitude 180 at %.1f N" % latitude)
		var near := field.sample(Frame.direction(latitude, 0.001), CLOCK)
		var far := field.sample(Frame.direction(latitude, -0.001), CLOCK)
		_check.ok(_gap(near, far) < 0.002, "no jump across longitude 0 at %.1f N" % latitude)


func _test_poles() -> void:
	var field := WeatherField.new(99, RADIUS)
	for pole: float in [90.0, -90.0]:
		var at_pole := field.sample(Frame.direction(pole, 0.0), CLOCK)
		for i in 24:
			var ring := field.sample(Frame.direction(pole - signf(pole) * 0.02, i * 15.0), CLOCK)
			_check.ok(_gap(at_pole, ring) < 0.01, "weather is continuous at latitude %.0f" % pole)


# The weather takes its seasons from the sun its owner gives it, and from no other.
func _test_seasons() -> void:
	var field := WeatherField.new(99, RADIUS)
	field.set_sun(Frame.direction(TROPIC, 0.0), JUNE, DAY)
	var june := _mean_temperature(field, 60.0, JUNE) - _mean_temperature(field, -60.0, JUNE)
	field.set_sun(Frame.direction(-TROPIC, 0.0), CLOCK, DAY)
	var december := _mean_temperature(field, 60.0, CLOCK) - _mean_temperature(field, -60.0, CLOCK)
	_check.ok(june > 8.0, "the north is the warmer half in June (by %.1f degrees)" % june)
	_check.ok(december < -8.0, "the south is the warmer half in December (by %.1f)" % -december)


# The sun of any other moment is the sun given, carried round the polar axis once a solar day.
func _test_given_sun() -> void:
	var field := WeatherField.new(99, RADIUS)
	var still := Frame.direction(10.0, 40.0)
	_check.same(field.sun_at(CLOCK), Vector3.UP, "with no sun given it stands over the pole")
	field.set_sun(still, CLOCK, DAY)
	_check.same(field.sun_at(CLOCK), still, "the sun now is the sun given")
	var west := Frame.direction(10.0, -50.0)
	_check.ok(field.sun_at(CLOCK + DAY * 0.25).distance_to(west) < 1e-5,
		"a quarter of a day on it stands a quarter turn to the west")
	_check.ok(field.sun_at(CLOCK - DAY).distance_to(still) < 1e-5, "a day ago it stood here too")
	var warm := field.sample(still, CLOCK)
	field.set_sun(-still, CLOCK, DAY)
	var cold := field.sample(still, CLOCK)
	_check.ok(warm.temperature > cold.temperature + 5.0, "the air is warmer under the sun given")
	field.set_sun(still, CLOCK, DAY * 0.5)
	_check.ok(field.sun_at(CLOCK + DAY * 0.25).distance_to(-still.reflect(Vector3.UP)) > 1.0
		and field.sun_at(CLOCK + DAY * 0.5).distance_to(still) < 1e-5,
		"a shorter solar day brings it round sooner")


func _mean_temperature(field: WeatherField, latitude: float, from: float) -> float:
	var sum := 0.0
	const SAMPLES := 240
	for i in SAMPLES:
		sum += field.sample(Frame.direction(latitude, i * 37.0), from + i * 1777.0).temperature
	return sum / SAMPLES


func _test_thunder_schedule() -> void:
	var here := Frame.direction(38.0, 27.0)
	var neighbour := Frame.direction(38.2, 27.1)
	var dues := {}
	for slot in range(1000, 1040):
		var a := Thunder.stroke(slot, here)
		var b := Thunder.stroke(slot, neighbour)
		var into_slot: float = a.due - slot * Thunder.SLOT
		var is_shared: bool = a.due == b.due and a.gate == b.gate
		_check.ok(is_shared, "neighbours share the stroke of slot %d" % slot)
		_check.ok(into_slot >= 0.0 and into_slot < Thunder.SLOT, "a stroke falls inside its slot")
		dues[snappedf(into_slot, 0.001)] = true
	var far_away := Thunder.stroke(1000, Frame.direction(-20.0, 140.0))
	_check.ok(dues.size() > 30, "strokes come at different moments of their slots")
	_check.ok(Thunder.stroke(1000, here).due != far_away.due, "another patch has its own strokes")
