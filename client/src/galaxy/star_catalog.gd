# The real star catalogue and the Kepler planetary systems, placed in the ecliptic frame.
extends RefCounted

const SpaceMath := preload("res://src/galaxy/space_math.gd")
const DataReader := preload("res://src/galaxy/data_reader.gd")
const ExoplanetOrbit := preload("res://src/galaxy/exoplanet_orbit.gd")

const STARS_PATH := "res://content/galaxy/stars.json"
const KEPLER_PATH := "res://content/galaxy/kepler.json"
const SUN_RADIUS_M := 6.957e8
const EARTH_RADIUS_M := 6.3781e6
const UNKNOWN := -1.0
const EDGE_ON_DEG := 90.0
# Orbits nearer a parabola than this are drawn as if they had this eccentricity.
const MAX_ECCENTRICITY := 0.95
const SQUARE_DEGREES_PER_STERADIAN := 3282.80635
const MAX_STARS := 4096
const MAX_SYSTEMS := 256
const MAX_PLANETS := 16
const DEFAULT_COLOR := Color(1.0, 0.96, 0.92)

static var stars: Array[Dictionary] = []
static var systems: Array[Dictionary] = []
# name, direction (ecliptic unit vector) and radius (radians) of the Kepler field.
static var field := {}
# name, direction (ecliptic unit vector) and distance_ly of the galactic centre.
static var galactic_center := {}
static var _classes := {}
static var _ecliptic_from_equatorial := Basis.IDENTITY


static func load_data(ecliptic_from_equatorial: Basis) -> void:
	_ecliptic_from_equatorial = ecliptic_from_equatorial
	var star_file := DataReader.dictionary(STARS_PATH)
	_classes = DataReader.section(star_file, "classes")
	stars.clear()
	for row in DataReader.rows(star_file, "stars").slice(0, MAX_STARS):
		if _valid_place(row) and DataReader.has_number(row, "magnitude"):
			stars.append(_read_star(row))
	galactic_center = _read_landmark(DataReader.section(star_file, "galactic_center"))
	var kepler_file := DataReader.dictionary(KEPLER_PATH)
	field = _read_landmark(DataReader.section(kepler_file, "field"))
	systems.clear()
	for row in DataReader.rows(kepler_file, "systems").slice(0, MAX_SYSTEMS):
		if _valid_place(row) and DataReader.number(row, "distance_ly") > 0.0:
			systems.append(_read_system(row))


# Display colour of a star from its spectral type, or from its temperature.
static func class_color(spectral_type: String, teff_k: float) -> Color:
	for i in spectral_type.length():
		var letter := spectral_type[i]
		if _classes.get(letter) is Dictionary:
			return DataReader.color(_classes[letter], "color", DEFAULT_COLOR)
	var best := DEFAULT_COLOR
	var best_floor := UNKNOWN
	for letter: String in _classes:
		var entry := DataReader.section(_classes, letter)
		var floor_k := DataReader.number(entry, "min_teff_k")
		if teff_k >= floor_k and floor_k > best_floor and teff_k > 0.0:
			best_floor = floor_k
			best = DataReader.color(entry, "color", DEFAULT_COLOR)
	return best


# Heliocentric metres in the ecliptic frame of a point on the sky at a distance.
static func place(ra_deg: float, dec_deg: float, distance_ly: float) -> PackedFloat64Array:
	var equatorial := SpaceMath.spherical(deg_to_rad(ra_deg), deg_to_rad(dec_deg))
	var basis := _ecliptic_from_equatorial
	return SpaceMath.scale(SpaceMath.vector(
		basis.x.x * equatorial[0] + basis.y.x * equatorial[1] + basis.z.x * equatorial[2],
		basis.x.y * equatorial[0] + basis.y.y * equatorial[1] + basis.z.y * equatorial[2],
		basis.x.z * equatorial[0] + basis.y.z * equatorial[1] + basis.z.z * equatorial[2],
	), distance_ly * SpaceMath.LIGHT_YEAR_M)


static func _valid_place(row: Dictionary) -> bool:
	var ra := DataReader.number(row, "ra_deg", UNKNOWN)
	var dec := DataReader.number(row, "dec_deg", 2.0 * EDGE_ON_DEG)
	return ra >= 0.0 and ra < 360.0 and absf(dec) <= EDGE_ON_DEG \
			and not DataReader.text(row, "name").is_empty()


static func _read_star(row: Dictionary) -> Dictionary:
	var star := _read_place(row)
	star["designation"] = DataReader.text(row, "designation")
	star["id"] = DataReader.text(row, "id")
	return star


# The fields stars and planetary systems share.
static func _read_place(row: Dictionary) -> Dictionary:
	var ra := DataReader.number(row, "ra_deg")
	var dec := DataReader.number(row, "dec_deg")
	var distance := DataReader.number(row, "distance_ly", UNKNOWN)
	var spectral_type := DataReader.text(row, "spectral_type")
	var teff := DataReader.number(row, "teff_k")
	return {
		"name": DataReader.text(row, "name"),
		"ra_deg": ra,
		"dec_deg": dec,
		"distance_ly": distance if distance > 0.0 else UNKNOWN,
		"magnitude": DataReader.number(row, "magnitude"),
		"spectral_type": spectral_type,
		"direction": SpaceMath.to_vector3(SpaceMath.spherical(deg_to_rad(ra), deg_to_rad(dec))),
		"place": place(ra, dec, maxf(distance, 0.0)),
		"color": class_color(spectral_type, teff),
	}


static func _read_landmark(row: Dictionary) -> Dictionary:
	if not _valid_place(row):
		return {}
	var area := DataReader.number(row, "area_sq_deg") / SQUARE_DEGREES_PER_STERADIAN
	return {
		"name": DataReader.text(row, "name"),
		"direction": SpaceMath.to_vector3(SpaceMath.normalized(
				place(DataReader.number(row, "ra_deg"), DataReader.number(row, "dec_deg"), 1.0))),
		"distance_ly": DataReader.number(row, "distance_ly", UNKNOWN),
		# The cone with the same solid angle as the field.
		"radius": acos(clampf(1.0 - area / TAU, -1.0, 1.0)),
	}


static func _read_system(row: Dictionary) -> Dictionary:
	var system := _read_place(row)
	system["teff_k"] = DataReader.number(row, "teff_k")
	system["radius_m"] = DataReader.number(row, "radius_suns", 1.0) * SUN_RADIUS_M
	system["radius_suns"] = DataReader.number(row, "radius_suns", UNKNOWN)
	system["mass_suns"] = DataReader.number(row, "mass_suns", UNKNOWN)
	system["star_count"] = int(DataReader.number(row, "star_count", 1.0))
	system["circumbinary"] = DataReader.flag(row, "circumbinary")
	var planets: Array[Dictionary] = []
	for source in DataReader.rows(row, "planets").slice(0, MAX_PLANETS):
		var period := DataReader.number(source, "period_days")
		var axis := DataReader.number(source, "semi_major_axis_au")
		if period > 0.0 and axis > 0.0 and not DataReader.text(source, "letter").is_empty():
			planets.append(_read_planet(source, system))
	system["planets"] = planets
	return system


static func _read_planet(source: Dictionary, system: Dictionary) -> Dictionary:
	var inclination := DataReader.number(source, "inclination_deg", EDGE_ON_DEG)
	var eccentricity := DataReader.number(source, "eccentricity", UNKNOWN)
	var planet := {
		"letter": DataReader.text(source, "letter"),
		"name": "%s %s" % [system["name"], DataReader.text(source, "letter")],
		"period_days": DataReader.number(source, "period_days"),
		"semi_major_m": DataReader.number(source, "semi_major_axis_au") * SpaceMath.AU_M,
		"radius_m": DataReader.number(source, "radius_earths", 1.0) * EARTH_RADIUS_M,
		"radius_earths": DataReader.number(source, "radius_earths", UNKNOWN),
		"eccentricity": clampf(eccentricity, 0.0, MAX_ECCENTRICITY),
		"eccentricity_known": eccentricity >= 0.0,
		"inclination_deg": inclination,
		"inclination_known": DataReader.has_number(source, "inclination_deg"),
		"transit_epoch_bjd": DataReader.number(source, "transit_epoch_bjd", SpaceMath.J2000_JD),
		"equilibrium_temp_k": DataReader.number(source, "equilibrium_temp_k", UNKNOWN),
		"discovered": int(DataReader.number(source, "discovered")),
	}
	var pole := SpaceMath.from_vector3(_ecliptic_from_equatorial * Vector3.BACK)
	ExoplanetOrbit.orient(planet, system["place"], deg_to_rad(inclination), pole)
	return planet
