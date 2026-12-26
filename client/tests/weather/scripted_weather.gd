# Weather by script for tests: the same everywhere, changing with the clock through its spells.
extends "res://src/weather/weather_field.gd"

const CALM := {"rain": 0.0, "snow": 0.0, "temperature": 12.0, "shade": 0.1}

# Each spell is {"until": clock, "rain", "snow", "temperature", "shade"}; the first not yet
# over applies.
var spells: Array = []


func _init() -> void:
	super(1, 637.494)


# Adds a spell lasting until a clock: weather is (rain, snow, temperature, shade), and extras
# may give "blizzard", "thunder" and "wind".
func add(until: float, weather: Vector4, extras := {}) -> void:
	var spell := {"until": until, "rain": weather.x, "snow": weather.y,
		"temperature": weather.z, "shade": weather.w}
	spell.merge(extras)
	spells.append(spell)


func ground_inputs(_direction: Vector3, clock: float) -> Dictionary:
	for spell: Dictionary in spells:
		if clock < spell.until:
			return spell
	return CALM


func sample(direction: Vector3, clock: float) -> Dictionary:
	var wx := super(direction, clock)
	var now := ground_inputs(direction, clock)
	wx.rain = now.rain
	wx.snow = now.snow
	wx.temperature = now.temperature
	wx.cover = clampf(now.shade * 1.4 + 0.25, 0.0, 0.995)
	wx.mass = clampf(now.shade + 0.2, 0.0, 0.99)
	wx.fog = 0.0
	wx.storm = 0.0
	wx.thunder = float(now.get("thunder", 0.0))
	wx.blizzard = float(now.get("blizzard", 0.0))
	wx.wind = wx.wind.normalized() * float(now.get("wind", 2.0))
	return wx
