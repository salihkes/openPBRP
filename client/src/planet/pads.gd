# Building pads: flattened ground under a placed scene, written into height tiles.
extends RefCounted

const Cube := preload("res://src/planet/cube_sphere.gd")
# An equal-angle face squeezes directions by up to 1.5 at its corners; this covers it.
const WINDOW_MARGIN := 1.55
const STEEPEST_PLANE := 0.7
# A pad that must not affect water fades out over this much height above the water line.
const SHORE_BAND := 0.03
const HEIGHT_STEPS := 65535.0
const HEIGHT_BYTES := 3

var _pad: Dictionary
var _store: Node
var _axes: Basis
var _side: int
var _source: PackedByteArray
var _heights: PackedByteArray
var _reach_cosine: float


# A pad pulls the ground within half metres of direction to target metres above the datum,
# fading over falloff. A planar pad is a tangent plane; otherwise it follows the sphere.
static func make(direction: Vector3, target: float, half: float, falloff: float,
		planar: bool, affect_water: bool) -> Dictionary:
	return {
		"direction": direction,
		"target": target,
		"half": half,
		"falloff": maxf(falloff, 0.01),
		"planar": planar,
		"affect_water": affect_water,
	}


# The samples of a tile a pad can reach, as columns and rows of the tile's image.
static func window(pad: Dictionary, tile: Object, store: Node) -> Rect2i:
	var at := Cube.on_face(tile.face, pad.direction)
	if at == Cube.BEHIND:
		return Rect2i()
	var middle := _in_samples(at, tile, store)
	var reach := Vector2.ONE * _reach_in_samples(pad, tile, store)
	var limit: Vector2i = Vector2i.ONE * store.side
	var first := Vector2i((middle - reach).floor()).clamp(Vector2i.ZERO, limit)
	var last := Vector2i((middle + reach).ceil() + Vector2.ONE).clamp(Vector2i.ZERO, limit)
	return Rect2i(first, last - first)


# Blends rows first to last of one pad into a tile's heights, reading the untouched ground from
# source. rows are rows of the tile's image; the pad's window() says which it can reach.
static func apply(pad: Dictionary, tile: Object, store: Node, source: PackedByteArray,
		heights: PackedByteArray, rows: Vector2i) -> void:
	new(pad, tile, store, source, heights).write(tile, window(pad, tile, store), rows)


func _init(pad: Dictionary, tile: Object, store: Node, source: PackedByteArray,
		heights: PackedByteArray) -> void:
	_pad = pad
	_store = store
	_axes = Cube.AXES[tile.face]
	_side = store.side
	_source = source
	_heights = heights
	_reach_cosine = cos(minf((pad.half + pad.falloff) / store.radius, PI))


# Walks the rows asked for; on each, only the columns inside the pad's circle.
func write(tile: Object, area: Rect2i, rows: Vector2i) -> void:
	var middle := _in_samples(Cube.on_face(tile.face, _pad.direction), tile, _store)
	var reach := _reach_in_samples(_pad, tile, _store)
	var slants := PackedFloat32Array()
	for column in range(area.position.x, area.end.x):
		slants.append(_slant(column, tile.x, tile))
	for row in range(maxi(rows.x, area.position.y), mini(rows.y, area.end.y)):
		var half := sqrt(maxf(reach * reach - (row - middle.y) * (row - middle.y), 0.0))
		var first := maxi(area.position.x, floori(middle.x - half))
		var last := mini(area.end.x, ceili(middle.x + half) + 1)
		var slant_v := _slant(row, tile.y, tile)
		for column in range(first, last):
			_blend(Vector3(slants[column - area.position.x], slant_v, 1.0), row * _side + column)


static func _in_samples(at: Vector2, tile: Object, store: Node) -> Vector2:
	var across := float(store.tile_size << tile.level)
	return at * across - Vector2(tile.x, tile.y) * store.tile_size + Vector2.ONE * store.border


static func _reach_in_samples(pad: Dictionary, tile: Object, store: Node) -> float:
	var across := float(store.tile_size << tile.level)
	return (pad.half + pad.falloff) / store.radius / (PI / 2.0) * WINDOW_MARGIN * across


# The cube coordinate of a sample: its column or row, counted from the tile at index along.
func _slant(sample: int, along: int, tile: Object) -> float:
	var across := float(_store.tile_size << tile.level)
	var at: float = (along * _store.tile_size + sample - _store.border) / across
	return tan((at * 2.0 - 1.0) * Cube.QUARTER)


func _blend(cube: Vector3, sample: int) -> void:
	var dir := (_axes * cube).normalized()
	var cosine: float = dir.dot(_pad.direction)
	if cosine < _reach_cosine:
		return
	var at := sample * HEIGHT_BYTES
	var distance: float = acos(minf(cosine, 1.0)) * _store.radius
	# The height interpolator spans two samples each side of the rim. A quintic
	# shoulder keeps its second derivative continuous where it meets the flat pad.
	var t := clampf((distance - _pad.half) / _pad.falloff, 0.0, 1.0)
	var weight := 1.0 - t * t * t * (10.0 + t * (6.0 * t - 15.0))
	if not _pad.affect_water:
		weight *= _dryness(dir, _source.decode_u16(at) * _store.gain + _store.bias)
	if weight <= 0.0:
		return
	var target: float = _pad.target
	if _pad.planar:
		target = (_store.radius + target) / maxf(cosine, STEEPEST_PLANE) - _store.radius
	var current: float = _heights.decode_u16(at) * _store.gain + _store.bias
	var steps: float = roundf((lerpf(current, target, weight) - _store.bias) / _store.gain)
	_heights.encode_u16(at, int(clampf(steps, 0.0, HEIGHT_STEPS)))


# 0 at and below the water line, 1 once the untouched ground stands clear of it.
func _dryness(dir: Vector3, ground: float) -> float:
	var water: float = _store.water_level(dir)
	return smoothstep(0.0, clampf(absf(_pad.target - water), 0.01, SHORE_BAND), ground - water)
