# Checks that the ground is continuous where cube faces and tiles meet; addressing inverts.
extends "res://tests/planet/planet_test.gd"

const Cube := preload("res://src/planet/cube_sphere.gd")
const Tiles := preload("res://src/planet/tiles.gd")
const EARTH := "res://content/earth/earth.tscn"
const TILE_INDEX := "res://content/earth/tiles.json"
const REFERENCE_METRES := 9000.0
const ADDRESS_SLACK := 1e-5
const SAMPLES := 96
const EDGES := [Vector4(0, 0, 0, 1), Vector4(1, 0, 1, 1), Vector4(0, 0, 1, 0), Vector4(0, 1, 1, 1)]
# One height step of rounding on either side, in metres of ground.
const SLACK := 0.0012

var _tiles: Tiles


func run() -> void:
	at_least = 4000
	var planet: Node3D = load(EARTH).instantiate()
	root.add_child(planet)
	await process_frame
	_tiles = planet.get_node("Tiles")
	_check_addressing()
	for face in Cube.FACE_COUNT:
		check.ok(_tiles.load_now(Tiles.key(face, 0, 0, 0)), "base tile of face %d loads" % face)
	var coarse := _worst_face_seam(false)
	check.ok(coarse < SLACK, "base tiles agree along every cube edge (worst %.5f m)" % coarse)
	var fine := _worst_face_seam(true)
	check.ok(fine < SLACK, "finest tiles agree along every cube edge (worst %.5f m)" % fine)
	var inner := _worst_tile_seam()
	check.ok(inner < SLACK, "neighbouring tiles agree along their edge (worst %.5f m)" % inner)
	print("seams: worst step across cube edges %.5f m (base), %.5f m (finest); tile edges %.5f m"
			% [coarse, fine, inner])


func _check_addressing() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 3
	for i in 2000:
		var dir := Vector3(random.randfn(), random.randfn(), random.randfn()).normalized()
		var at := Cube.locate(dir)
		check.ok(at.x >= 0.0 and at.x <= 1.0 and at.y >= 0.0 and at.y <= 1.0,
				"a direction lands inside its face")
		check.near(Cube.direction(int(at.z), at.x, at.y).distance_to(dir), 0.0,
				"face addressing inverts", ADDRESS_SLACK)
	for face in Cube.FACE_COUNT:
		var axes := Cube.AXES[face]
		check.ok(axes.y.cross(axes.x).is_equal_approx(axes.z),
				"face %d winds the same way as the others" % face)


# Samples every edge of every face from both faces that share it.
func _worst_face_seam(is_finest: bool) -> float:
	var worst := 0.0
	for face in Cube.FACE_COUNT:
		for edge: Vector4 in EDGES:
			worst = maxf(worst, _worst_along(face, edge, is_finest))
	return worst


func _worst_along(face: int, edge: Vector4, is_finest: bool) -> float:
	var worst := 0.0
	for i in SAMPLES + 1:
		var here := Vector2(edge.x, edge.y).lerp(Vector2(edge.z, edge.w), float(i) / SAMPLES)
		worst = maxf(worst, _step_across(face, here, is_finest))
	return worst


func _step_across(face: int, here: Vector2, is_finest: bool) -> float:
	var dir := Cube.direction(face, here.x, here.y)
	var outward := Cube.direction(face, lerpf(-0.01, 1.01, here.x), lerpf(-0.01, 1.01, here.y))
	var other := Cube.face_of(outward)
	if other == face:
		return 0.0
	var there := Cube.on_face(other, dir).clamp(Vector2.ZERO, Vector2.ONE)
	if is_finest:
		_load_finest(face, here)
		_load_finest(other, there)
	var near_side := _tiles.height_on(Vector3(here.x, here.y, face))
	return absf(near_side - _tiles.height_on(Vector3(there.x, there.y, other)))


func _load_finest(face: int, at: Vector2) -> void:
	var across := 1 << (_tiles.levels - 1)
	var x := mini(int(at.x * across), across - 1)
	var y := mini(int(at.y * across), across - 1)
	_tiles.load_now(Tiles.key(face, _tiles.levels - 1, x, y))


# Walks the line between two finest tiles of one face, reading it from each tile in turn.
func _worst_tile_seam() -> float:
	var level := _tiles.levels - 1
	var across := float(1 << level)
	var left := Tiles.key(4, level, 3, 2)
	var right := Tiles.key(4, level, 4, 2)
	var fresh := Tiles.new()
	root.add_child(fresh)
	fresh.open(TILE_INDEX)
	fresh.set_relief(_tiles.scale_metres * REFERENCE_METRES)
	var worst := 0.0
	for i in SAMPLES:
		var at := Vector3(4.0 / across, (2.0 + float(i) / SAMPLES) / across, 4)
		_tiles.load_now(left)
		fresh.load_now(right)
		worst = maxf(worst, absf(_tiles.height_on(at - Vector3(1e-7, 0, 0)) - fresh.height_on(at)))
	fresh.queue_free()
	return worst
