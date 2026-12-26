# Water film and snow lying on the ground at one place, as a pure function of place and clock.
extends RefCounted

const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
# Seconds of the clock one step covers.
const STEP := 20.0
# Steps between one chain's restart and the other's; a chain runs for twice this.
const WINDOW_STEPS := 120
const CHAINS := 2
# Places are rounded to cells this wide, in radians, so neighbours share one history.
const CELL := 0.05
const SOLAR_DAY := 86400.0
const UNLIMITED := 1 << 30
const NO_CELL := Vector3i(1 << 30, 0, 0)

# x is the water film and y the snow cover, each 0 to 1. Valid once follow() returns true.
var state := Vector2.ZERO

# Anything with ground_inputs(direction, clock), as weather_field.gd has.
var _weather: Object
var _cell := NO_CELL
var _place := Vector3.UP
var _born := PackedInt64Array([-1, -1])
var _reached := PackedInt64Array([0, 0])
var _value := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
var _before := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])


func _init(weather: Object) -> void:
	_weather = weather


# One step of the surface model. ground is (water film, snow cover); rain and snow are rates
# from 0 to 1, temperature is in degrees Celsius, sunlight runs from 0 to 1, dt is in seconds.
static func advance(ground: Vector2, rain: float, snow: float, temperature: float,
		sunlight: float, dt: float) -> Vector2:
	if dt <= 0.0:
		return ground
	var warmth := smoothstep(-1.0, 6.4, temperature)
	var sun := clampf(sunlight, 0.0, 1.0)
	# Melting uses up the snow that lies and feeds its water into the film.
	var melt := minf(ground.y, warmth * (0.0008 + 0.0025 * sun + 0.003 * rain) * dt)
	var snowfall := clampf(snow, 0.0, 1.0) * 0.009
	var cover := 1.0 - (1.0 - ground.y + melt) * exp(-snowfall * dt)
	# Rain fills the film; it drains throughout and dries faster in warm sunlight.
	var fill := 0.038 * clampf(rain, 0.0, 1.0) + 0.65 * melt / dt
	var rate := fill + 0.0017 + warmth * (0.0007 + 0.0035 * sun)
	var water := lerpf(ground.x, fill / rate, 1.0 - exp(-rate * dt))
	return Vector2(clampf(water, 0.0, 1.0), clampf(cover, 0.0, 1.0))


# Brings state up to clock for the place under direction in at most max_steps steps; false
# while still catching up. sun is the unit vector to the sun now; zero means the ephemeris.
func follow(direction: Vector3, clock: float, sun: Vector3, max_steps: int) -> bool:
	var cell := Vector3i((direction.normalized() / CELL).round())
	if cell != _cell:
		_cell = cell
		_place = Vector3(cell).normalized()
		_born.fill(-1)
	var index := floori(clock / STEP)
	var left := max_steps
	for chain in CHAINS:
		left = _bring(chain, index, clock, sun, left)
	if _reached[0] != index + 1 or _reached[1] != index + 1:
		return false
	state = _blend(clock / STEP, index)
	return true


# The state at a place and time worked out from nothing: what follow() converges on.
func at(direction: Vector3, clock: float, sun: Vector3) -> Vector2:
	var fresh: RefCounted = get_script().new(_weather)
	fresh.follow(direction, clock, sun, UNLIMITED)
	return fresh.state


# Steps one chain toward the step after index and returns the steps still allowed. A chain
# restarts from bare dry ground on a schedule of the clock, the same for every client.
func _bring(chain: int, index: int, clock: float, sun: Vector3, left: int) -> int:
	var period := CHAINS * WINDOW_STEPS
	var start := (index - chain * WINDOW_STEPS) / period * period + chain * WINDOW_STEPS
	if _born[chain] != start or _reached[chain] > index + 1:
		_born[chain] = start
		_reached[chain] = start
		_value[chain] = Vector2.ZERO
		_before[chain] = Vector2.ZERO
	while _reached[chain] <= index and left > 0:
		_before[chain] = _value[chain]
		_value[chain] = _step(_value[chain], _reached[chain], clock, sun)
		_reached[chain] += 1
		left -= 1
	return left


func _step(ground: Vector2, index: int, clock: float, sun: Vector3) -> Vector2:
	var time := (index + 0.5) * STEP
	var wx: Dictionary = _weather.ground_inputs(_place, time)
	var daylight := smoothstep(-0.14, 0.22, _place.dot(_sun_at(time, clock, sun)))
	return advance(ground, wx.rain, wx.snow, wx.temperature, daylight * (1.0 - wx.shade), STEP)


# Where the sun stood at another time: the sun now, carried round the polar axis.
static func _sun_at(time: float, clock: float, sun: Vector3) -> Vector3:
	if sun == Vector3.ZERO:
		return Ephemeris.sun_direction(time)
	return sun.rotated(Vector3.UP, TAU * (clock - time) / SOLAR_DAY)


# A chain counts for nothing when it starts and when it ends, so no restart shows in the sum.
func _blend(steps: float, index: int) -> Vector2:
	var blended := Vector2.ZERO
	for chain in CHAINS:
		var age := (steps - _born[chain]) / WINDOW_STEPS
		var held := _before[chain].lerp(_value[chain], steps - index)
		blended += held * (1.0 - absf(age - 1.0))
	return blended
