# Checks that the chart the cloud shader reads agrees with the weather the script reports.
extends SceneTree

const Weather := preload("res://src/weather/weather.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const Checks := preload("res://tests/support/checks.gd")
const CLOCK := 1798243200.0
const TOLERANCE := 2.5 / 255.0
const STRIDE := 5
const DRAWN_FRAMES := 3

var _check := Checks.new()
var _weather := Weather.new()


func _initialize() -> void:
	# A headless renderer draws nothing: run with a window and --rendering-method gl_compatibility.
	if DisplayServer.get_name() == "headless":
		_check.ok(false, "the chart test needs a window")
		_check.finish(self, "weather chart")
		return
	root.add_child(_weather)
	_weather.forced_quality = 0
	_weather.setup(20261226, 637.494)
	_run.call_deferred()


func _run() -> void:
	_weather.advance(CLOCK)
	var target := Engine.get_frames_drawn() + DRAWN_FRAMES
	while Engine.get_frames_drawn() < target:
		await process_frame
	var chart := _weather.field_texture().get_image()
	var worst := 0.0
	for y in range(0, chart.get_height(), STRIDE):
		for x in range(0, chart.get_width(), STRIDE):
			worst = maxf(worst, _gap(chart, x, y))
	_check.ok(worst <= TOLERANCE,
		"shader and script agree (largest gap %.4f, allowed %.4f)" % [worst, TOLERANCE])
	print("weather chart: largest gap %.4f (allowed %.4f)" % [worst, TOLERANCE])
	_check.finish(self, "weather chart")


# The largest difference in one texel between what was drawn and what the script reports there.
func _gap(chart: Image, x: int, y: int) -> float:
	var longitude := 360.0 * ((x + 0.5) / chart.get_width() - 0.5)
	var latitude := 180.0 * (0.5 - (y + 0.5) / chart.get_height())
	var tick := floorf(CLOCK / Weather.FIELD_INTERVAL) * Weather.FIELD_INTERVAL
	var wx := _weather.sample(Frame.direction(latitude, longitude), tick)
	var told := Color(wx.cover, wx.mass, wx.rain + wx.snow, wx.storm)
	var drawn := chart.get_pixel(x, y)
	var worst := 0.0
	for channel in 4:
		worst = maxf(worst, absf(drawn[channel] - told[channel]))
	return worst
