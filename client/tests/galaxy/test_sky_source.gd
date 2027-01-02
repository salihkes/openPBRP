# Tests which sky a world is given: Earth's unless its server's catalog describes another.
extends SceneTree

const SkySource := preload("res://src/galaxy/sky_source.gd")
const SystemSky := preload("res://src/galaxy/system_sky.gd")
const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const PlanetSky := preload("res://src/sky/sky.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const Checks := preload("res://tests/support/checks.gd")

const DESCRIPTION := "res://tests/galaxy/described_sky.json"
const WEATHER := "res://src/weather/weather.gd"
const CHECKS := 41
const CLOCKS := [946717200.0, 1798804800.0, 1798804800.25, 1798848103.5]
const EARTH_DAY := 86400.0
const RADIUS := 1280.0
# A catalog as Normal's and Classic's manifests carry it: nothing about the sky.
const PLAIN := {"shapes": {}, "moods": {}, "items": {}, "default_look": {}, "morphs": {}}


# Stands in for a weather that knows the length of the day.
class DayWeather:
	extends Node
	var sun_direction := Vector3.ZERO
	var solar_day_seconds := EARTH_DAY


# Stands in for a weather from before it could be told.
class OldWeather:
	extends Node
	var sun_direction := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var check := Checks.new()
	var described := JsonFile.read(DESCRIPTION)
	check.ok(not described.is_empty(), "the description is read")
	Ephemeris.load_data()
	_test_earth(check, SkySource.new({}), "an empty catalog")
	_test_earth(check, SkySource.new(PLAIN), "a catalog without a sky")
	_test_earth(check, SkySource.new({"sky": "cleveland"}), "a sky that is no description")
	_test_system(check, described)
	await _test_real_sky(check, described)
	_note_weather()
	check.finish(self, "sky_source", CHECKS)


# Under Earth's sky every answer is Ephemeris's own and nothing is told to the sky or weather.
func _test_earth(check: Checks, source: SkySource, title: String) -> void:
	check.ok(source.is_earth(), title + " gives Earth's sky")
	for clock: float in CLOCKS:
		var sun := source.sun_direction(clock)
		var stars := source.star_basis(clock)
		var bodies := source.sky_bodies(clock)
		check.ok(sun == Ephemeris.sun_direction(clock) and stars == Ephemeris.star_basis(clock)
				and is_same(bodies, Ephemeris.sky_bodies(clock)) and bodies.size() == 6,
				"%s: sun, stars and bodies at %d are Ephemeris's" % [title, clock])
	var sky := PlanetSky.new()
	var weather := DayWeather.new()
	var pole := sky.galactic_pole
	source.settle(sky, weather)
	check.ok(sky.galactic_pole == pole and weather.solar_day_seconds == EARTH_DAY,
			title + " leaves the Milky Way and the day alone")
	sky.free()
	weather.free()


func _test_system(check: Checks, described: Dictionary) -> void:
	var catalog := PLAIN.duplicate(true)
	catalog["sky"] = described
	var source := SkySource.new(catalog)
	var system := SystemSky.new(described)
	check.ok(not source.is_earth(), "a described sky is not Earth's")
	for clock: float in CLOCKS:
		check.same(source.sun_direction(clock), system.sun_direction(clock), "the system's sun")
		check.same(source.star_basis(clock), system.star_basis(clock), "the system's stars")
		var names := source.sky_bodies(clock).map(
				func(entry: Dictionary) -> String: return entry["name"])
		check.same(names, ["Cleveland I", "Cleveland II", "Cleveland IV", "Cleveland V"],
				"the system's planets")
		check.ok(source.sun_direction(clock).distance_to(Ephemeris.sun_direction(clock)) > 0.01,
				"it is not Earth's sun")
	var weather := DayWeather.new()
	var old := OldWeather.new()
	var sky := PlanetSky.new()
	source.settle(sky, weather)
	check.same(sky.galactic_pole, system.band_axis(), "the sky is told the band of stars")
	check.same(weather.solar_day_seconds, system.solar_day_seconds(), "the weather is told the day")
	source.settle(sky, old)
	check.ok(not ("solar_day_seconds" in old), "a weather that cannot be told is left as it is")
	for node: Node in [weather, old, sky]:
		node.free()


# The sky itself takes the system's sun, stars and planets and lights the world from that sun.
func _test_real_sky(check: Checks, described: Dictionary) -> void:
	var source := SkySource.new({"sky": described})
	var sky := PlanetSky.new()
	root.add_child(sky)
	sky.forced_quality = 0
	sky.setup(RADIUS)
	var weather := OldWeather.new()
	source.settle(sky, weather)
	weather.free()
	var clock: float = CLOCKS[1]
	var sun := source.sun_direction(clock)
	sky.set_viewer(sun * (RADIUS + 1.7))
	sky.sun_direction = sun
	sky.star_basis = source.star_basis(clock)
	sky.set_bodies(source.sky_bodies(clock))
	await process_frame
	await process_frame
	check.ok(sky.sun.visible and sky.sun.global_basis.z.distance_to(sun) < 1e-4,
			"the sun's light comes from the system's star")
	check.near(sky.daylight, 1.0, "it is day under that star", 0.01)
	sky.queue_free()


# Whether the weather can be told the day yet is another module's to decide; say which it is.
func _note_weather() -> void:
	var names := []
	for property: Dictionary in (load(WEATHER) as Script).get_script_property_list():
		names.append(property["name"])
	print("  weather  %s solar_day_seconds and %s sun_direction" % [
			"takes" if "solar_day_seconds" in names else "does not yet take",
			"takes" if "sun_direction" in names else "does not take"])
