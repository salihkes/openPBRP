# Checks the CPU's height and water answers against the source atlas at named places.
extends "res://tests/planet/planet_test.gd"

const Frame := preload("res://src/planet/surface_frame.gd")
const Cube := preload("res://src/planet/cube_sphere.gd")
const EARTH := "res://content/earth/earth.tscn"
# surface.png carries the same heights as heightmap.png in two 8-bit channels, which Godot reads.
const SOURCE := "res://../tools/bake/sources/earth/surface.png"
const LOWEST_METRES := -12000.0
const SPAN_METRES := 21000.0
const REFERENCE_METRES := 9000.0
const NODES_PER_FACE := 1024.0
# Two height steps of rounding, in metres of ground.
const NODE_SLACK := 0.0015
const LEVEL_SLACK := 0.01
const DEEP_SEA := 3.0
const VICTORIA_METRES := 1151.0
# Places well away from any lake, whose beds the bake reshapes: [name, latitude, longitude].
const PLACES := [
	["Istanbul", 41.01, 28.98], ["Everest", 27.99, 86.93], ["Mariana Trench", 11.35, 142.2],
	["mid-Atlantic", 30.0, -40.0], ["Sahara", 23.0, 10.0], ["Amazon", -3.0, -60.0],
	["Greenland", 72.0, -40.0], ["Antarctica", -80.0, 0.0], ["near the north pole", 89.5, 12.0],
	["date line", 0.0, 179.9], ["past the date line", -17.0, -179.9], ["cube corner", 35.26, 45.0],
	["Andes", -32.6, -70.0], ["Tibet", 33.0, 88.0], ["Sydney", -33.87, 151.2],
]

var _planet: Node3D
var _source: Image


func run() -> void:
	at_least = 50
	_planet = load(EARTH).instantiate()
	root.add_child(_planet)
	await process_frame
	_check_water()
	_source = Image.new()
	_source.load_png_from_buffer(FileAccess.get_file_as_bytes(SOURCE))
	var worst := 0.0
	for place: Array in PLACES:
		worst = maxf(worst, _check_place(place[0], Frame.direction(place[1], place[2])))
	print("heights: %d places, worst difference at a tile sample %.5f m" % [PLACES.size(), worst])


# Compares at the tile sample nearest a place, where the answer must equal the atlas exactly.
func _check_place(title: String, dir: Vector3) -> float:
	var at := Cube.locate(dir)
	var node := Cube.direction(int(at.z), roundf(at.x * NODES_PER_FACE) / NODES_PER_FACE,
			roundf(at.y * NODES_PER_FACE) / NODES_PER_FACE)
	check.ok(_planet.load_detail_at(node), "%s: the finest tile loads from disk" % title)
	var expected: float = _source_metres(node) / REFERENCE_METRES * _planet.relief
	var found: float = _planet.surface_radius(node) - _planet.radius
	check.near(found, expected, "%s: ground height matches the atlas" % title, NODE_SLACK)
	var here: float = _planet.surface_radius(dir) - _planet.radius
	var around: Vector2 = _source_range(dir) / REFERENCE_METRES * _planet.relief
	check.ok(here > around.x - 0.05 and here < around.y + 0.05,
			"%s: height between samples stays within its surroundings" % title)
	return absf(found - expected)


func _check_water() -> void:
	var istanbul := Frame.direction(41.01, 28.98)
	var atlantic := Frame.direction(30.0, -40.0)
	var dead_sea := Frame.direction(31.5, 35.5)
	for dir in [istanbul, atlantic, dead_sea]:
		_planet.load_detail_at(dir)
	check.ok(_planet.surface_radius(istanbul) > _planet.sea_radius, "Istanbul stands above the sea")
	check.same(_planet.water_radius(istanbul), 0.0, "water over Istanbul")
	check.same(_planet.water_radius(atlantic), _planet.sea_radius, "water in the mid-Atlantic")
	check.ok(_planet.surface_radius(atlantic) < _planet.sea_radius - DEEP_SEA,
			"the mid-Atlantic seabed lies deep")
	check.ok(_planet.surface_radius(dead_sea) < _planet.sea_radius, "the Dead Sea basin lies low")
	check.same(_planet.water_radius(dead_sea), 0.0, "water in a closed basin below sea level")
	_check_lakes()
	var desert := Frame.direction(23.0, 10.0)
	var normal: Vector3 = _planet.surface_normal(desert)
	check.ok(normal.dot(desert) > 0.7, "the ground's normal points away from the centre")


func _check_lakes() -> void:
	var victoria := Frame.direction(-1.0, 33.0)
	var caspian := Frame.direction(42.0, 50.5)
	_planet.load_detail_at(victoria)
	_planet.load_detail_at(caspian)
	var level: float = _planet.radius + VICTORIA_METRES / REFERENCE_METRES * _planet.relief
	check.near(_planet.water_radius(victoria), level, "Lake Victoria stands at its own level",
			LEVEL_SLACK)
	check.ok(_planet.water_radius(victoria) > _planet.surface_radius(victoria),
			"Lake Victoria has a bed under it")
	var caspian_level: float = _planet.water_radius(caspian)
	check.ok(caspian_level > 0.0 and caspian_level < _planet.sea_radius,
			"the Caspian stands below sea level")


# The atlas's height in real metres at a direction, by the same bilinear rule as the bake.
func _source_metres(dir: Vector3) -> float:
	var spot := _source_spot(dir)
	var x := floori(spot.x)
	var y := mini(floori(spot.y), _source.get_height() - 2)
	var top := lerpf(_pixel_metres(x, y), _pixel_metres(x + 1, y), spot.x - x)
	var bottom := lerpf(_pixel_metres(x, y + 1), _pixel_metres(x + 1, y + 1), spot.x - x)
	return lerpf(top, bottom, spot.y - y)


# Lowest and highest atlas height in the pixels around a direction.
func _source_range(dir: Vector3) -> Vector2:
	var spot := _source_spot(dir)
	var limits := Vector2(INF, -INF)
	for offset in 16:
		var pixel := Vector2i(spot.floor()) + Vector2i(offset % 4 - 1, offset / 4 - 1)
		var metres := _pixel_metres(pixel.x, pixel.y)
		limits = Vector2(minf(limits.x, metres), maxf(limits.y, metres))
	return limits


func _source_spot(dir: Vector3) -> Vector2:
	var place := Frame.coordinates(dir)
	var row := (90.0 - place.x) / 180.0 * _source.get_height() - 0.5
	return Vector2(
		(place.y + 180.0) / 360.0 * _source.get_width() - 0.5,
		clampf(row, 0.0, _source.get_height() - 1.0)
	)


func _pixel_metres(x: int, y: int) -> float:
	var pixel := _source.get_pixel(posmod(x, _source.get_width()),
			clampi(y, 0, _source.get_height() - 1))
	return (pixel.r8 * 256 + pixel.g8) / 65535.0 * SPAN_METRES + LOWEST_METRES
