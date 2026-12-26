# Checks the galaxy pack's data files: ranges, duplicates, known values and physics.
extends SceneTree

const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const SolFile := preload("res://src/galaxy/sol_file.gd")
const SpaceMath := preload("res://src/galaxy/space_math.gd")
const StarCatalog := preload("res://src/galaxy/star_catalog.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const Checks := preload("res://tests/support/checks.gd")

const PACK := "res://content/galaxy/"
const ALLOWED_EXTENSIONS := ["json", "txt"]
const PLANETS := ["mercury", "venus", "earth", "mars", "jupiter", "saturn", "uranus", "neptune"]
const GRAVITATION := 6.6743e-11
const EARTH_YEAR_DAYS := 365.256
const REQUIRED_STARS := ["Sirius", "Canopus", "Rigil Kentaurus", "Toliman", "Proxima Centauri",
		"Barnard's Star", "Wolf 359", "Vega", "Polaris", "Betelgeuse", "TRAPPIST-1"]
# name: [right ascension, declination, distance in light-years], from SIMBAD-era
# textbook values, to catch a swapped column or unit.
const KNOWN_STARS := {
	"Sirius": [101.287, -16.716, 8.6], "Vega": [279.234, 38.784, 25.0],
	"Polaris": [37.95, 89.264, 433.0], "Proxima Centauri": [217.43, -62.68, 4.24],
	"Arcturus": [213.915, 19.182, 36.7], "Betelgeuse": [88.793, 7.407, 498.0],
}
# Planets each required system must list.
const REQUIRED_SYSTEMS := {
	"Kepler-22": 1, "Kepler-452": 1, "Kepler-186": 5, "Kepler-62": 5, "Kepler-442": 1,
	"Kepler-90": 8, "Kepler-16": 1, "Kepler-11": 6, "Kepler-10": 3, "Kepler-444": 5,
}
const FIELD_HALF_WIDTH_DEG := 10.0
# The archive's composite rows mix papers: two planets are 22% off their own star mass.
const THIRD_LAW_SLACK := 0.25
const FIGURES_AGREE := 0.003
const CHECKS := 3465

var _check := Checks.new()


func _init() -> void:
	_test_pack_holds_only_data()
	_test_sol(_read("sol.json"))
	_test_stars(_read("stars.json"))
	_test_kepler(_read("kepler.json"))
	_test_loaded()
	_check.finish(self, "data", CHECKS)


func _read(file_name: String) -> Dictionary:
	var parsed := JsonFile.read(PACK + file_name)
	_check.ok(not parsed.is_empty(), file_name + " is a JSON object")
	return parsed


func _test_pack_holds_only_data() -> void:
	for file_name in DirAccess.get_files_at(PACK):
		_check.ok(file_name.get_extension() in ALLOWED_EXTENSIONS,
				"%s is a data file" % file_name)
	_check.ok(FileAccess.file_exists(PACK + "SOURCES.txt"), "SOURCES.txt is present")


func _test_sol(sol: Dictionary) -> void:
	_check.ok(str(sol.get("frame", "")).contains("J2000"), "sol.json states its frame")
	_check.near(sol.get("epoch_jd", 0.0), SpaceMath.J2000_JD, "sol.json states its epoch", 0.0)
	var ids := []
	for planet: Dictionary in sol.get("planets", []):
		ids.append(planet["id"])
		_test_planet(planet, float(sol["sun"]["gm_km3_s2"]))
	_check.ok(ids == PLANETS, "the eight planets, in order")
	_check.near(sol["planets"][2]["elements"]["a_au"][0], 1.00000261, "Earth's a matches JPL", 0.0)
	var jupiter_motion: float = sol["planets"][4]["elements"]["mean_longitude_deg"][1]
	_check.near(jupiter_motion, 3034.74612775, "Jupiter's mean motion matches JPL", 0.0)
	var moon: Dictionary = sol["moon"]
	_check.ok(moon["series"]["longitude_deg"]["sine"].size() == 6, "six longitude terms")
	_check.near(moon["mean_orbit"]["semi_major_axis_km"], 384400.0, "Moon's distance", 100.0)
	_test_bulk(moon)
	_test_bulk(sol["sun"])


func _test_planet(planet: Dictionary, sun_gm: float) -> void:
	var id: String = planet["id"]
	var elements: Dictionary = planet["elements"]
	for key: String in SolFile.ELEMENT_KEYS:
		_check.ok(elements.get(key) is Array and elements[key].size() == 2,
				"%s has %s and its rate" % [id, key])
	var a: float = elements["a_au"][0]
	var e: float = elements["e"][0]
	_check.ok(a > 0.3 and a < 31.0, "%s semi-major axis" % id)
	_check.ok(e >= 0.0 and e < 0.25, "%s eccentricity" % id)
	_check.ok(absf(elements["inclination_deg"][0]) < 7.1, "%s inclination" % id)
	var period: float = EARTH_YEAR_DAYS * pow(a, 1.5)
	var listed: float = planet["orbit_period_days"]
	_check.near(listed / period, 1.0, "%s period follows Kepler's third law" % id, FIGURES_AGREE)
	var motion: float = elements["mean_longitude_deg"][1] / SpaceMath.DAYS_PER_CENTURY
	_check.near(motion * listed / 360.0, 1.0, "%s mean motion matches its period" % id,
			FIGURES_AGREE)
	_check.ok(float(planet["gm_km3_s2"]) < sun_gm / 1000.0, "%s is lighter than the Sun" % id)
	_test_bulk(planet)


func _test_bulk(body: Dictionary) -> void:
	var id: String = body["id"]
	_check.ok(float(body["radius_km"]) > 1000.0, "%s radius" % id)
	var from_mass: float = GRAVITATION * float(body["mass_kg"]) / 1e9
	_check.near(from_mass / float(body["gm_km3_s2"]), 1.0, "%s mass matches its GM" % id, 0.003)
	_check.ok(absf(body["pole_dec_deg"]) <= 90.0, "%s pole declination" % id)
	_check.ok(float(body["pole_ra_deg"]) >= 0.0 and float(body["pole_ra_deg"]) < 360.0,
			"%s pole right ascension" % id)
	_check.ok(Color.html_is_valid(body["color"]), "%s colour" % id)
	_check.ok(not is_zero_approx(body["rotation_hours"]), "%s spin" % id)


func _test_stars(file: Dictionary) -> void:
	var stars: Array = file.get("stars", [])
	_check.ok(stars.size() >= 300, "at least 300 stars, got %d" % stars.size())
	var names := {}
	var ids := {}
	var bright := 0
	var last_magnitude := -INF
	for star: Dictionary in stars:
		_test_star(star)
		_check.ok(not names.has(star["name"]), "star name %s is unique" % star["name"])
		_check.ok(not ids.has(star["id"]), "star id %s is unique" % star["id"])
		names[star["name"]] = star
		ids[star["id"]] = true
		_check.ok(star["magnitude"] >= last_magnitude, "%s is in order" % star["name"])
		last_magnitude = star["magnitude"]
		bright += int(star["magnitude"] <= float(file["bright_limit_magnitude"]))
	_check.ok(bright >= 100, "at least the 100 brightest, got %d" % bright)
	_check.ok(float(stars[99]["magnitude"]) < 2.7, "the 100th brightest is about 2.6")
	for star_name: String in REQUIRED_STARS:
		_check.ok(names.has(star_name), "catalogue has %s" % star_name)
	for star_name: String in KNOWN_STARS:
		var known: Array = KNOWN_STARS[star_name]
		var star: Dictionary = names.get(star_name, {})
		_check.near(star.get("ra_deg", 0.0), known[0], star_name + " right ascension", 0.01)
		_check.near(star.get("dec_deg", 0.0), known[1], star_name + " declination", 0.01)
		_check.near(star.get("distance_ly", 0.0) / known[2], 1.0, star_name + " distance", 0.01)
	for letter in ["O", "B", "A", "F", "G", "K", "M"]:
		_check.ok(Color.html_is_valid(file["classes"][letter]["color"]), "class %s" % letter)


func _test_star(star: Dictionary) -> void:
	var star_name: String = star.get("name", "")
	_check.ok(not star_name.is_empty(), "a star has a name")
	_check.ok(star["ra_deg"] >= 0.0 and star["ra_deg"] < 360.0, star_name + " RA range")
	_check.ok(absf(star["dec_deg"]) <= 90.0, star_name + " declination range")
	_check.ok(star["magnitude"] > -1.6 and star["magnitude"] < 19.0, star_name + " magnitude")
	var distance: Variant = star["distance_ly"]
	_check.ok(distance == null or (distance > 4.2 and distance < 5000.0),
			star_name + " distance range")
	_check.ok(not str(star["spectral_type"]).is_empty(), star_name + " spectral type")


func _test_kepler(file: Dictionary) -> void:
	var systems := {}
	for system: Dictionary in file.get("systems", []):
		_check.ok(not systems.has(system["name"]), "%s is listed once" % system["name"])
		systems[system["name"]] = system
		_test_system(system, file["field"])
	for system_name: String in REQUIRED_SYSTEMS:
		var planets: Array = systems.get(system_name, {}).get("planets", [])
		_check.ok(planets.size() == REQUIRED_SYSTEMS[system_name],
				"%s has %d planets" % [system_name, REQUIRED_SYSTEMS[system_name]])
	_check.near(systems["Kepler-22"]["planets"][0]["period_days"], 289.86, "Kepler-22 b", 0.01)
	_check.near(systems["Kepler-452"]["planets"][0]["period_days"], 384.84, "Kepler-452 b", 0.01)
	_check.near(systems["Kepler-452"]["distance_ly"], 1800.0, "Kepler-452 distance", 30.0)
	_check.ok(systems["Kepler-16"]["circumbinary"], "Kepler-16 b circles two stars")


func _test_system(system: Dictionary, field: Dictionary) -> void:
	var system_name: String = system["name"]
	var centre := Ephemeris.equatorial_to_direction(field["ra_deg"], field["dec_deg"])
	var place := Ephemeris.equatorial_to_direction(system["ra_deg"], system["dec_deg"])
	_check.ok(rad_to_deg(centre.angle_to(place)) < FIELD_HALF_WIDTH_DEG,
			system_name + " lies in the Kepler field")
	_check.ok(system["distance_ly"] > 50.0 and system["distance_ly"] < 5000.0,
			system_name + " distance range")
	_check.ok(system["teff_k"] > 2500.0 and system["teff_k"] < 8000.0, system_name + " heat")
	var letters := {}
	for planet: Dictionary in system["planets"]:
		var planet_name := "%s %s" % [system_name, planet["letter"]]
		_check.ok(not letters.has(planet["letter"]), planet_name + " is listed once")
		letters[planet["letter"]] = true
		_check.ok(planet["period_days"] > 0.3 and planet["period_days"] < 2000.0,
				planet_name + " period")
		_check.ok(planet["radius_earths"] > 0.2 and planet["radius_earths"] < 20.0,
				planet_name + " radius")
		var e: Variant = planet["eccentricity"]
		_check.ok(e == null or (e >= 0.0 and e < 0.9), planet_name + " eccentricity")
		if system["star_count"] == 1:
			_test_third_law(planet, system["mass_suns"], planet_name)


func _test_third_law(planet: Dictionary, star_mass: float, planet_name: String) -> void:
	var years: float = planet["period_days"] / EARTH_YEAR_DAYS
	var expected := pow(years * years * star_mass, 1.0 / 3.0)
	_check.near(planet["semi_major_axis_au"] / expected, 1.0,
			planet_name + " orbit size follows Kepler's third law", THIRD_LAW_SLACK)


func _test_loaded() -> void:
	Ephemeris.load_data()
	_check.ok(Ephemeris.body_ids().size() == 10, "ten Solar System bodies load")
	_check.ok(StarCatalog.stars.size() >= 300, "the stars load")
	_check.ok(StarCatalog.systems.size() >= 10, "the Kepler systems load")
	var sirius := StarCatalog.class_color("A1Vm", 0.0)
	var red := StarCatalog.class_color("", 3300.0)
	_check.ok(sirius.b > sirius.r, "an A star is blue-white")
	_check.ok(red.r > red.b, "a 3300 K star is red")
	_check.ok(not StarCatalog.field.is_empty(), "the Kepler field loads")
	_check.near(rad_to_deg(StarCatalog.field["radius"]), 6.05, "field radius, degrees", 0.05)
