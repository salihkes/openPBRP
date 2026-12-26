# Everything the galactic map can show, each thing with its place at the current clock.
extends RefCounted

const SpaceMath := preload("res://src/galaxy/space_math.gd")
const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const SolFile := preload("res://src/galaxy/sol_file.gd")
const StarCatalog := preload("res://src/galaxy/star_catalog.gd")
const ExoplanetOrbit := preload("res://src/galaxy/exoplanet_orbit.gd")
const SceneAxes := preload("res://src/galaxy/scene_axes.gd")

const SUN := Ephemeris.SUN
const SYSTEM_PREFIX := "system:"
const STAR_PREFIX := "star:"
const KIND_SUN := "sun"
const KIND_PLANET := "planet"
const KIND_MOON := "moon"
const KIND_STAR := "star"
const KIND_SYSTEM := "system"
const KIND_EXOPLANET := "exoplanet"
const PATH_SAMPLES := 128
const MOON_PATH_SAMPLES := 64
# How strongly the compressed scale bends distances; 2.2 spreads Mercury to Neptune.
const COMPRESSION_CURVE := 2.2
# Orbit paths are redrawn when the compression has moved this far.
const PATH_COMPRESSION_STEP := 0.01
const SUN_MAGNITUDE_AT_TEN_PARSECS := 4.83
# A world known only by its temperature is coloured from cold blue to hot red.
const COLD_KELVIN := 150.0
const HEAT_SPAN_KELVIN := 1400.0
const COLD_COLOR := Color(0.42, 0.62, 0.9)
const HOT_COLOR := Color(0.95, 0.42, 0.24)
const UNMEASURED_COLOR := Color(0.7, 0.72, 0.76)

# Each thing's place is its star (anchor, heliocentric ecliptic metres) plus an offset
# from it, both 64-bit, so a planet 2000 light-years away keeps its orbit.
var things := {}
var order: Array[String] = []
var open_system := ""
var clock := 0.0
# The farthest any planet gets from the Sun, metres.
var sol_extent := 1.0
var _compression := 0.0
var _path_clock := -INF
var _path_compression := -1.0
var _path_system := ""


func build() -> void:
	things.clear()
	order.clear()
	for id in Ephemeris.body_ids():
		_add_sol_body(id)
	for system in StarCatalog.systems:
		_add_system(system)
	for star in StarCatalog.stars:
		if star["distance_ly"] > 0.0:
			_add_star(star)


# Moves the Solar System bodies and the open system's planets to a clock. compression
# is 0 for true distances and 1 for the compressed Solar System scale.
func update(now: float, compression: float) -> void:
	clock = now
	_compression = compression
	for id in Ephemeris.body_ids():
		var place := Ephemeris.body_position(id, now)
		if id == Ephemeris.MOON:
			var earth: PackedFloat64Array = things[Ephemeris.EARTH]["offset"]
			place = SpaceMath.add(earth, Ephemeris.moon_offset(now))
		else:
			place = compress(place)
		things[id]["offset"] = place
		var turn := SceneAxes.basis(Ephemeris.body_orientation(id, now))
		things[id]["turn"] = turn.orthonormalized()
	for key in _open_planets():
		things[key]["offset"] = ExoplanetOrbit.offset(things[key]["data"], now)
	_refresh_paths()


# Absolute place: heliocentric metres in the ecliptic frame.
func place(key: String) -> PackedFloat64Array:
	var thing: Dictionary = things[key]
	return SpaceMath.add(thing["anchor"], thing["offset"])


# Place relative to a point, exact for things that share a star with that point.
func relative(key: String, point: PackedFloat64Array) -> PackedFloat64Array:
	var thing: Dictionary = things[key]
	return SpaceMath.add(SpaceMath.sub(thing["anchor"], point), thing["offset"])


# The widest orbit around a star, metres; 0 for a star with no known planets.
func extent(key: String) -> float:
	if key == SUN:
		return sol_extent
	var widest := 0.0
	for child: String in things[key]["children"]:
		var planet: Dictionary = things[child]["data"]
		widest = maxf(widest, float(planet.get("semi_major_m", 0.0))
				* (1.0 + float(planet.get("eccentricity", 0.0))))
	return widest


func is_star(key: String) -> bool:
	return things[key]["kind"] in [KIND_SUN, KIND_STAR, KIND_SYSTEM]


# Whether a thing's planetary system is laid out: the Sun's always, another star's
# while it is the open one.
func is_live(key: String) -> bool:
	var system: String = things[key]["system"]
	return system == SUN or system == open_system


# Radial squeeze of a heliocentric place onto the compressed Solar System scale.
func compress(place: PackedFloat64Array) -> PackedFloat64Array:
	var distance := SpaceMath.length(place)
	if _compression <= 0.0 or distance < 1.0:
		return place
	var curve := COMPRESSION_CURVE / SpaceMath.AU_M
	var squeezed := sol_extent * log(1.0 + curve * distance) / log(1.0 + curve * sol_extent)
	return SpaceMath.scale(place, lerpf(1.0, squeezed / distance, _compression))


# The planets of the open Kepler system, if one is open.
func _open_planets() -> Array[String]:
	if things.has(open_system) and things[open_system]["kind"] == KIND_SYSTEM:
		return things[open_system]["children"]
	return []


func _add(key: String, kind: String, fields: Dictionary) -> void:
	var thing := {
		"kind": kind, "name": key, "parent": "", "system": key,
		"radius_m": 0.0, "color": Color.WHITE, "magnitude": 0.0, "data": {},
		"anchor": SpaceMath.vector(), "offset": SpaceMath.vector(),
		"children": [] as Array[String], "turn": Basis.IDENTITY,
		"path": PackedVector3Array(), "frame": Basis.IDENTITY,
	}
	thing.merge(fields, true)
	things[key] = thing
	order.append(key)
	if things.has(thing["parent"]):
		things[thing["parent"]]["children"].append(key)


func _add_sol_body(id: String) -> void:
	var data := Ephemeris.body(id)
	var kind := KIND_SUN if id == SUN else (KIND_MOON if data["parent"] != SUN else KIND_PLANET)
	_add(id, kind, {
		"name": data["name"], "parent": data["parent"], "system": SUN,
		"radius_m": data["radius_m"], "color": data["color"], "data": data,
		"magnitude": SUN_MAGNITUDE_AT_TEN_PARSECS,
	})
	if data.has("elements"):
		var orbit := SolFile.orbit_at(data["elements"], 0.0)
		var farthest := orbit[SolFile.SEMI_MAJOR] * (1.0 + orbit[SolFile.ECCENTRICITY])
		sol_extent = maxf(sol_extent, farthest)


func _add_star(star: Dictionary) -> void:
	_add(STAR_PREFIX + str(star["id"]), KIND_STAR, {
		"name": star["name"], "parent": SUN, "color": star["color"],
		"magnitude": star["magnitude"], "data": star, "anchor": star["place"],
	})


func _add_system(system: Dictionary) -> void:
	var key := SYSTEM_PREFIX + str(system["name"])
	var planets: Array = system["planets"]
	_add(key, KIND_SYSTEM, {
		"name": system["name"], "parent": SUN, "color": system["color"],
		"magnitude": system["magnitude"], "data": system, "anchor": system["place"],
		"radius_m": system["radius_m"],
		"frame": _orbit_frame(planets[0]) if not planets.is_empty() else Basis.IDENTITY,
	})
	for planet: Dictionary in planets:
		_add("%s/%s" % [key, planet["letter"]], KIND_EXOPLANET, {
			"name": planet["name"], "parent": key, "system": key, "data": planet,
			"radius_m": planet["radius_m"], "anchor": system["place"],
			"color": _temperature_color(planet["equilibrium_temp_k"]),
		})


# Map axes with y along the normal of a planet's orbit, to look down on a system.
static func _orbit_frame(planet: Dictionary) -> Basis:
	var toward := SceneAxes.point(planet["toward_observer"], 1.0)
	var node := SceneAxes.point(planet["node"], 1.0)
	var normal := toward.cross(node).normalized()
	return Basis(node, normal, node.cross(normal))


static func _temperature_color(kelvin: float) -> Color:
	if kelvin <= 0.0:
		return UNMEASURED_COLOR
	var heat := clampf((kelvin - COLD_KELVIN) / HEAT_SPAN_KELVIN, 0.0, 1.0)
	return COLD_COLOR.lerp(HOT_COLOR, heat)


func _refresh_paths() -> void:
	var day := SpaceMath.SECONDS_PER_DAY
	var stale := absf(clock - _path_clock) > day or _path_system != open_system
	if not stale and absf(_compression - _path_compression) < PATH_COMPRESSION_STEP:
		return
	_path_clock = clock
	_path_compression = _compression
	_path_system = open_system
	for id in Ephemeris.body_ids():
		things[id]["path"] = _sol_path(id)
	for key in _open_planets():
		var path := ExoplanetOrbit.path(things[key]["data"], clock, PATH_SAMPLES)
		things[key]["path"] = _scene_path(path, false)


# Orbit in map axes, metres from the body it goes around.
func _sol_path(id: String) -> PackedVector3Array:
	if id == Ephemeris.MOON:
		return _scene_path(Ephemeris.orbit_path(id, clock, MOON_PATH_SAMPLES), false)
	return _scene_path(Ephemeris.orbit_path(id, clock, PATH_SAMPLES), true)


func _scene_path(flat: PackedFloat64Array, squeeze: bool) -> PackedVector3Array:
	var path := PackedVector3Array()
	for i in range(0, flat.size(), 3):
		var point := SpaceMath.vector(flat[i], flat[i + 1], flat[i + 2])
		path.append(SceneAxes.point(compress(point) if squeeze else point, 1.0))
	return path
