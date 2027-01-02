# Weather anywhere on the planet from twelve travelling pressure waves, a seed, clock and sun.
extends RefCounted

const WAVE_COUNT := 12
const BAND_SIZE := 4
const BAND_WAVENUMBERS := [2.8, 6.4, 12.6]
const BAND_PERIODS := [19800.0, 8100.0, 3400.0]
const BAND_WEIGHTS := [0.129, 0.081, 0.05]
const REFERENCE_RADIUS := 637.494
const CLOUD_DRIFT_PERIOD := 12600.0
const NORTH := Vector3.UP
# Background humidity, temperature offset in degrees C, condensable water, wind scale.
const CLIMATE := Vector4(0.35, 0.0, 1.0, 1.0)

var wave_vectors := PackedVector3Array()
var _phases := PackedFloat64Array()
var _frequencies := PackedFloat64Array()
var _phase_offset := 0.0
var _sun := Vector3.UP
# The moment the sun stood there; until one is given the sun stands still.
var _sun_clock := INF
var _solar_day := 86400.0


func _init(seed: int, planet_radius: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	_phase_offset = rng.randf() * TAU
	var scale := clampf(sqrt(planet_radius / REFERENCE_RADIUS), 0.72, 5.0)
	for i in WAVE_COUNT:
		var band := i / BAND_SIZE
		var normal := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		wave_vectors.append(normal * scale * BAND_WAVENUMBERS[band] * rng.randf_range(0.78, 1.25))
		_phases.append(rng.randf() * TAU)
		var period: float = BAND_PERIODS[band] * rng.randf_range(0.62, 1.38)
		_frequencies.append(TAU / period * CLIMATE.w)


# Tells the field where the sun stands at a moment of the clock, as a unit vector, and the
# seconds it takes to come round. The field knows of no sun but this one.
func set_sun(direction: Vector3, clock: float, solar_day_seconds: float) -> void:
	_sun = direction
	_sun_clock = clock
	_solar_day = solar_day_seconds


# Where the sun stands at any moment: the sun last given, carried round the polar axis.
func sun_at(clock: float) -> Vector3:
	if clock == _sun_clock or not is_finite(_sun_clock):
		return _sun
	return _sun.rotated(NORTH, TAU * (_sun_clock - clock) / _solar_day)


# Wave vectors with each wave's phase at clock in w, as the field shader takes them.
func modes(clock: float) -> PackedVector4Array:
	var out := PackedVector4Array()
	for i in WAVE_COUNT:
		var k := wave_vectors[i]
		out.append(Vector4(k.x, k.y, k.z, fposmod(_phases[i] + clock * _frequencies[i], TAU)))
	return out


# How far the cloud banks have turned about the polar axis, in radians, wrapped to one turn.
func cloud_phase(clock: float) -> float:
	return fposmod(_phase_offset + clock * CLIMATE.w * TAU / CLOUD_DRIFT_PERIOD, TAU)


func sample(direction: Vector3, clock: float) -> Dictionary:
	var up := direction.normalized()
	var air := _air(up, clock)
	var precip: float = air.precip
	var storm := smoothstep(0.746, 1.01, air.humid) * CLIMATE.z
	var still_air := smoothstep(0.42, 0.79, air.pocket - 0.19 * air.solar)
	var warm_column := smoothstep(2.6, 10.0, air.temperature)
	var wx := {
		"cover": _cover(air.humid),
		"mass": _mass(air.humid),
		"storm": storm,
		"rain": precip * (1.0 - air.snow_share),
		"snow": precip * air.snow_share,
		"temperature": air.temperature,
		"fog": smoothstep(0.33, 0.58, air.humid) * still_air * (1.0 - 0.9 * precip) * CLIMATE.z,
		"thunder": smoothstep(0.694, 0.96, air.humid) * CLIMATE.z * warm_column,
		"blizzard": smoothstep(0.19, 0.89, precip) * air.snow_share * (0.55 + 0.45 * storm),
	}
	_add_wind(wx, up, air, clock, precip)
	return wx


# What lying water and snow depend on: the rain and snow falling, the temperature in degrees
# Celsius, and shade, the share of sunlight the cloud overhead keeps off the ground.
func ground_inputs(direction: Vector3, clock: float) -> Dictionary:
	var air := _air(direction.normalized(), clock)
	return {
		"rain": air.precip * (1.0 - air.snow_share),
		"snow": air.precip * air.snow_share,
		"temperature": air.temperature,
		"shade": _cover(air.humid) * _mass(air.humid),
	}


# Pressure, humidity, precipitation and temperature of the air over a place.
func _air(up: Vector3, clock: float) -> Dictionary:
	var air := _pressure(up, modes(clock))
	var sun := sun_at(clock)
	air["solar"] = clampf(sun.dot(up), -1.0, 1.0)
	air["humid"] = CLIMATE.x + air.pressure
	air["precip"] = smoothstep(0.565, 0.86, air.humid) * CLIMATE.z
	air["temperature"] = _temperature(up, sun, air.solar, air.pressure)
	air["snow_share"] = 1.0 - smoothstep(-1.0, 2.6, air.temperature)
	return air


static func _cover(humid: float) -> float:
	return 0.035 + 0.96 * smoothstep(0.055, 0.735, humid)


static func _mass(humid: float) -> float:
	return 0.10 + 0.89 * smoothstep(0.20, 0.90, humid)


func _pressure(up: Vector3, waves: PackedVector4Array) -> Dictionary:
	var pressure := 0.0
	var gradient := Vector3.ZERO
	var pocket := 0.5
	for i in WAVE_COUNT:
		var k := wave_vectors[i]
		var along := k.dot(up)
		var weight: float = BAND_WEIGHTS[i / BAND_SIZE]
		pressure += sin(along + waves[i].w) * weight
		gradient += k * (weight * cos(along + waves[i].w))
		if i == 5:
			pocket += 0.25 * sin(along + waves[1].w)
		if i == 2:
			pocket += 0.25 * cos(along + waves[7].w)
	return {"pressure": pressure, "gradient": gradient, "pocket": pocket}


func _temperature(up: Vector3, sun: Vector3, solar: float, pressure: float) -> float:
	var polar := up.dot(NORTH)
	var season := polar * sun.dot(NORTH)
	return 29.5 + CLIMATE.y - 49.0 * polar * polar + 22.0 * season + solar * 4.1 - 5.0 * pressure


func _add_wind(wx: Dictionary, up: Vector3, air: Dictionary, clock: float, precip: float) -> void:
	var polar := absf(up.dot(NORTH))
	var westerly := smoothstep(0.35, 0.66, polar) * (1.0 - smoothstep(0.80, 0.96, polar))
	var east := NORTH.cross(up)
	var slope: Vector3 = air.gradient
	var flow := east * lerpf(-3.2, 4.8, westerly)
	if slope.length_squared() > 1e-12:
		flow += up.cross(slope.normalized()) * 2.5
	var squall: float = maxf(wx.blizzard, wx.thunder)
	var gust := 0.5 + 0.5 * sin(fposmod(clock * 0.0038, TAU) + 13.0 * air.pocket + _phase_offset)
	var storm: float = wx.storm
	var wind := flow * CLIMATE.w * (0.74 + 0.72 * precip + 1.2 * storm)
	wind += flow / maxf(0.1, flow.length()) * squall * (6.0 + 4.0 * gust)
	wx["wind"] = wind
	wx["gust"] = wind.length() * (1.08 + 0.15 * gust) + squall * (1.0 + 2.0 * gust)
