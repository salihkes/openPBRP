# Reads the Solar System file into one record for the Sun, each planet and the Moon.
extends RefCounted

const SpaceMath := preload("res://src/galaxy/space_math.gd")
const DataReader := preload("res://src/galaxy/data_reader.gd")

const PATH := "res://content/galaxy/sol.json"
const SUN := "sun"
const EARTH := "earth"
const MOON := "moon"
# The order of an orbit's elements, in the file's keys and in the packed arrays.
const ELEMENT_KEYS := ["a_au", "e", "inclination_deg", "mean_longitude_deg",
		"perihelion_longitude_deg", "node_longitude_deg"]
const SEMI_MAJOR := 0
const ECCENTRICITY := 1
const INCLINATION := 2
const MEAN_LONGITUDE := 3
const PERIHELION := 4
const NODE := 5
const RADIANS_PER_DEGREE := PI / 180.0
# What turns each element's file value into metres or radians, in the same order.
const ELEMENT_UNITS := [SpaceMath.AU_M, 1.0, RADIANS_PER_DEGREE, RADIANS_PER_DEGREE,
		RADIANS_PER_DEGREE, RADIANS_PER_DEGREE]
const CUBIC_METRES_PER_CUBIC_KM := 1e9
const DEFAULT_POLE_DECLINATION_DEG := 90.0

var bodies := {}
# The Sun, the planets outward, then the Moon.
var order := PackedStringArray()
var naked_eye := PackedStringArray()
var moon_series := {}
var equatorial_from_ecliptic := Basis.IDENTITY


# False, with nothing filled in, when the file cannot be used.
func read() -> bool:
	var sol := DataReader.dictionary(PATH)
	if sol.is_empty():
		return false
	var obliquity := deg_to_rad(DataReader.number(sol, "obliquity_deg"))
	equatorial_from_ecliptic = Basis(Vector3.RIGHT, obliquity)
	_add_body(DataReader.section(sol, SUN), "")
	for planet in DataReader.rows(sol, "planets"):
		_add_body(planet, SUN)
	var moon := DataReader.section(sol, MOON)
	_add_body(moon, EARTH)
	moon_series = _read_series(DataReader.section(moon, "series"))
	return true


# A packed orbit's [a, e, inclination, mean longitude, perihelion longitude, node
# longitude] t centuries past J2000, in metres and radians.
static func orbit_at(elements: PackedFloat64Array, t: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for i in ELEMENT_KEYS.size():
		out.append(elements[2 * i] + elements[2 * i + 1] * t)
	return out


func _add_body(source: Dictionary, parent: String) -> void:
	var id := DataReader.text(source, "id")
	if id.is_empty() or bodies.has(id):
		return
	var pole := SpaceMath.to_vector3(SpaceMath.spherical(
			deg_to_rad(DataReader.number(source, "pole_ra_deg")),
			deg_to_rad(DataReader.number(source, "pole_dec_deg", DEFAULT_POLE_DECLINATION_DEG))))
	var entry := {
		"id": id,
		"name": DataReader.text(source, "name", id),
		"parent": parent,
		"radius_m": DataReader.number(source, "radius_km") * SpaceMath.KILOMETRE,
		"gm": DataReader.number(source, "gm_km3_s2") * CUBIC_METRES_PER_CUBIC_KM,
		"mass_kg": DataReader.number(source, "mass_kg"),
		"rotation_hours": DataReader.number(source, "rotation_hours"),
		"axial_tilt_deg": DataReader.number(source, "axial_tilt_deg"),
		"orbit_period_days": DataReader.number(source, "orbit_period_days"),
		"pole": equatorial_from_ecliptic.transposed() * pole,
		"color": DataReader.color(source, "color", Color.GRAY),
		"haze_color": DataReader.color(source, "haze_color", Color.BLACK),
		"banded": DataReader.flag(source, "banded"),
		"spectral_type": DataReader.text(source, "spectral_type"),
		"mean_orbit": DataReader.section(source, "mean_orbit"),
		"rings": DataReader.section(source, "rings"),
	}
	if source.get("elements") is Dictionary:
		entry["elements"] = _read_elements(source["elements"])
	bodies[id] = entry
	order.append(id)
	if DataReader.flag(source, "naked_eye"):
		naked_eye.append(id)


# Six [value, rate per century] pairs in ELEMENT_KEYS order, in metres and radians.
static func _read_elements(source: Dictionary) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for i in ELEMENT_KEYS.size():
		var pair := DataReader.numbers(source.get(ELEMENT_KEYS[i]), 2)
		out.append(pair[0] * ELEMENT_UNITS[i])
		out.append(pair[1] * ELEMENT_UNITS[i])
	return out


static func _read_series(source: Dictionary) -> Dictionary:
	var longitude := DataReader.section(source, "longitude_deg")
	var parallax := DataReader.section(source, "parallax_deg")
	return {
		"longitude_mean": DataReader.numbers(longitude.get("mean"), 2),
		"longitude": _read_terms(longitude.get("sine")),
		"latitude": _read_terms(DataReader.section(source, "latitude_deg").get("sine")),
		"parallax_mean": DataReader.number(parallax, "mean"),
		"parallax": _read_terms(parallax.get("cosine")),
	}


# Flat [amplitude, phase, rate] triples in degrees.
static func _read_terms(source: Variant) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	if not source is Array:
		return out
	for term: Variant in source:
		out.append_array(DataReader.numbers(term, 3))
	return out
