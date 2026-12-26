# Streams the planet's height and colour tiles and answers height questions from them.
@tool
extends Node

signal changed

const Cube := preload("res://src/planet/cube_sphere.gd")
const Budget := preload("res://src/core/frame_budget.gd")
const Pads := preload("res://src/planet/pads.gd")
const Download := preload("res://src/planet/tile_download.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const PACKS := "/root/Packs"
const LOCAL_BLOBS := "res://../server/assets/blobs"
const IN_FLIGHT_LIMIT := 4
const KEPT_TILES := 120
const RETRY_MSEC := 4000
# Rows of a pad written per task, so that even a town-sized pad never stalls a frame.
const STAMP_ROWS := 6
const SHA_LENGTH := 64
const HEIGHT_STEPS := 65535.0
const HEIGHT_BYTES := 3

var tile_size := 0
var border := 0
var side := 0
var levels := 0
var radius := 1.0
# Metres of ground per height step, and the ground height of step zero.
var gain := 0.0
var bias := 0.0
# Metres of ground per metre of the atlas's heights.
var scale_metres := 0.0
var water: Node

var _height_extension := ""
var _colour_extension := ""
var _lowest_metres := 0.0
var _span_metres := 0.0
var _reference_metres := 1.0
var _entries := {}
var _base: Array[int] = []
var _tiles := {}
var _flying := {}
var _retry_at := {}
var _pads: Array[Dictionary] = []
var _pads_changes := 0
var _rewrites := 0
var _work: Array[Callable] = []


class Tile:
	var key: int
	var face: int
	var level: int
	var x: int
	var y: int
	var source: PackedByteArray
	var heights: PackedByteArray
	var height_texture: ImageTexture
	var colour_texture: ImageTexture
	var used: int
	var pads_seen: int


static func key(face: int, level: int, x: int, y: int) -> int:
	return face << 28 | level << 24 | y << 12 | x


func _process(_delta: float) -> void:
	while not _work.is_empty() and Budget.remains():
		_work.pop_front().call()


# Reads the tile index; false if it is missing or malformed.
func open(path: String) -> bool:
	var listing := JsonFile.read(path)
	if not _adopt_layout(listing):
		return false
	for name: String in listing.get("tiles", {}):
		if not _adopt_entry(name, listing["tiles"][name]):
			return false
	for face in Cube.FACE_COUNT:
		_base.append(key(face, 0, 0, 0))
	return _base.all(func(tile_key: int) -> bool: return _entries.has(tile_key))


func set_relief(relief: float) -> void:
	scale_metres = relief / _reference_metres
	gain = _span_metres / HEIGHT_STEPS * scale_metres
	bias = _lowest_metres * scale_metres


func has(tile_key: int) -> bool:
	return _tiles.has(tile_key)


func is_base_loaded() -> bool:
	return _base.all(func(tile_key: int) -> bool: return _tiles.has(tile_key))


func is_idle() -> bool:
	return _flying.is_empty() and _work.is_empty()


# True when every loaded tile carries the pads last given to set_pads.
func are_pads_written() -> bool:
	return _rewrites == 0


# How many tiles are in memory now.
func held() -> int:
	return _tiles.size()


# The finest loaded tile covering a patch of the given level, or null before any has arrived.
func best(face: int, level: int, x: int, y: int) -> Tile:
	for at in range(mini(level, levels - 1), -1, -1):
		var shift := level - at
		var tile: Tile = _tiles.get(key(face, at, x >> shift, y >> shift))
		if tile != null:
			tile.used = Engine.get_process_frames()
			return tile
	return null


# Lowest and highest ground of a patch in metres, from the index alone.
func limits(face: int, level: int, x: int, y: int) -> Vector2:
	var shift := maxi(level - (levels - 1), 0)
	var entry: Array = _entries.get(key(face, level - shift, x >> shift, y >> shift), [])
	if entry.is_empty():
		return Vector2.ZERO
	return Vector2(entry[2] * gain + bias, entry[3] * gain + bias)


# Starts fetching the first of these tiles that are missing, most urgent first.
func request(tile_keys: Array) -> void:
	for tile_key in _base:
		_fetch_if_missing(tile_key)
	for tile_key: int in tile_keys:
		_fetch_if_missing(tile_key)


# Takes a tile's two files as they arrive; decoding waits for a frame with time to spare.
func receive(tile_key: int, height_bytes: PackedByteArray, colour_bytes: PackedByteArray) -> void:
	_work.append(_decode.bind(tile_key, height_bytes, colour_bytes))


# Loads a tile at once from this machine's disk; only for the editor and tests.
func load_now(tile_key: int) -> bool:
	if _tiles.has(tile_key):
		return true
	if not _entries.has(tile_key) or not is_local():
		return false
	var entry: Array = _entries[tile_key]
	var height_bytes := _local(entry[0], _height_extension)
	var tile := _decoded(tile_key, height_bytes, _local(entry[1], _colour_extension))
	if tile == null:
		return false
	_write_pads_now(tile)
	_publish(tile)
	return true


func is_local() -> bool:
	var packs := get_node_or_null(PACKS)
	return Engine.is_editor_hint() or packs == null or packs.is_local()


# Ground height in metres above the datum, with pads, from the finest tile loaded there.
func height(dir: Vector3) -> float:
	return height_on(Cube.locate(dir))


# The same without pads.
func source_height(dir: Vector3) -> float:
	return height_on(Cube.locate(dir), true)


func is_finest_at(dir: Vector3) -> bool:
	var tile := _finest(Cube.locate(dir))
	return tile != null and tile.level == levels - 1


func finest_key(dir: Vector3) -> int:
	var at := Cube.locate(dir)
	var across := 1 << (levels - 1)
	var x := mini(int(at.x * across), across - 1)
	return key(int(at.z), levels - 1, x, mini(int(at.y * across), across - 1))


# The datum the water stands at around a direction, in metres: a lake's level, otherwise the sea's.
func water_level(dir: Vector3) -> float:
	return water.level(dir) if water != null else 0.0


func pads() -> Array[Dictionary]:
	return _pads


# Replaces every pad; the ground is written again, a little each frame, wherever the old or
# the new ones reach.
func set_pads(pads: Array[Dictionary]) -> void:
	var before := _pads
	_pads = pads
	_pads_changes += 1
	for tile: Tile in _tiles.values():
		if _pads_touch(before, tile) or _pads_touch(pads, tile):
			_queue_rewrite(tile)


# Call right after every patch has named its tile through best(): forgets tiles none of them
# named, oldest first, once more than the cap are held. The base level stays.
func trim() -> void:
	if _tiles.size() <= KEPT_TILES:
		return
	var frame := Engine.get_process_frames()
	var idle: Array = []
	for tile: Tile in _tiles.values():
		if tile.level > 0 and tile.used != frame:
			idle.append(tile)
	idle.sort_custom(func(a: Tile, b: Tile) -> bool: return a.used < b.used)
	for tile: Tile in idle.slice(0, _tiles.size() - KEPT_TILES):
		_tiles.erase(tile.key)


func _adopt_layout(listing: Dictionary) -> bool:
	var heights: Variant = listing.get("height")
	var colours: Variant = listing.get("colour")
	if not heights is Dictionary or not colours is Dictionary:
		return false
	tile_size = int(listing.get("tile_size", 0))
	border = int(listing.get("border", 0))
	levels = int(listing.get("levels", 0))
	side = tile_size + 2 * border + 1
	_height_extension = str(heights.get("extension", ""))
	_colour_extension = str(colours.get("extension", ""))
	_lowest_metres = float(heights.get("min_metres", 0.0))
	_span_metres = float(heights.get("max_metres", 0.0)) - _lowest_metres
	_reference_metres = float(heights.get("reference_metres", 0.0))
	return (tile_size >= 8 and tile_size <= 1024 and border >= 1 and border <= 8
		and levels >= 1 and levels <= 8 and _span_metres > 0.0 and _reference_metres > 0.0
		and _height_extension == "png" and _colour_extension in ["webp", "jpg", "png"])


func _adopt_entry(name: String, entry: Variant) -> bool:
	var parts := name.split("/")
	if parts.size() != 4 or not entry is Array or entry.size() != 4:
		return false
	var face := int(parts[0])
	var level := int(parts[1])
	var x := int(parts[2])
	var y := int(parts[3])
	if face < 0 or face >= Cube.FACE_COUNT or level < 0 or level >= levels:
		return false
	if x < 0 or y < 0 or x >= 1 << level or y >= 1 << level:
		return false
	if not _is_sha(entry[0]) or not _is_sha(entry[1]):
		return false
	_entries[key(face, level, x, y)] = [entry[0], entry[1], float(entry[2]), float(entry[3])]
	return true


func _is_sha(value: Variant) -> bool:
	return value is String and value.length() == SHA_LENGTH and value.is_valid_hex_number()


func _fetch_if_missing(tile_key: int) -> void:
	if _flying.size() >= IN_FLIGHT_LIMIT or _tiles.has(tile_key) or _flying.has(tile_key):
		return
	if not _entries.has(tile_key) or _retry_at.get(tile_key, 0) > Time.get_ticks_msec():
		return
	_flying[tile_key] = true
	var entry: Array = _entries[tile_key]
	if is_local():
		receive(tile_key, _local(entry[0], _height_extension), _local(entry[1], _colour_extension))
		return
	var extensions := [_height_extension, _colour_extension]
	Download.new().run(get_node(PACKS), entry, extensions, self, tile_key)


# Turns arrived files into a tile, then queues its pads and its publication.
func _decode(tile_key: int, height_bytes: PackedByteArray, colour_bytes: PackedByteArray) -> void:
	var tile := _decoded(tile_key, height_bytes, colour_bytes)
	if tile == null:
		_flying.erase(tile_key)
		_retry_at[tile_key] = Time.get_ticks_msec() + RETRY_MSEC
		return
	tile.pads_seen = _pads_changes
	_work.push_front(_finish.bind(tile))
	if _pads_touch(_pads, tile):
		_queue_rewrite(tile, true)


func _finish(tile: Tile) -> void:
	_flying.erase(tile.key)
	if tile.pads_seen != _pads_changes:
		_write_pads_now(tile)
	_publish(tile)


# Queues the writing of every pad into a fresh copy of a tile's ground, then the swap to it.
func _queue_rewrite(tile: Tile, is_urgent := false) -> void:
	var fresh := tile.source.duplicate()
	var tasks: Array[Callable] = []
	for pad in _pads_on(tile):
		tasks.append(_stamp.bind(tile, pad, fresh, 0))
	tasks.append(_adopt.bind(tile, fresh, _pads_changes))
	_rewrites += 1
	if is_urgent:
		tasks.append_array(_work)
		_work = tasks
	else:
		_work.append_array(tasks)


# Writes a few rows of one pad, then queues the rest ahead of everything else.
func _stamp(tile: Tile, pad: Dictionary, heights: PackedByteArray, from_row: int) -> void:
	var last_row := Pads.window(pad, tile, self).end.y
	var first := maxi(from_row, Pads.window(pad, tile, self).position.y)
	Pads.apply(pad, tile, self, tile.source, heights, Vector2i(first, first + STAMP_ROWS))
	if first + STAMP_ROWS < last_row:
		_work.push_front(_stamp.bind(tile, pad, heights, first + STAMP_ROWS))


func _adopt(tile: Tile, heights: PackedByteArray, pads_seen: int) -> void:
	_rewrites -= 1
	tile.heights = heights
	tile.pads_seen = pads_seen
	_upload(tile)
	changed.emit()


# Writes every pad into a tile at once; for tiles loaded straight from disk.
func _write_pads_now(tile: Tile) -> void:
	var touching := _pads_on(tile)
	tile.pads_seen = _pads_changes
	tile.heights = tile.source if touching.is_empty() else tile.source.duplicate()
	for pad in touching:
		Pads.apply(pad, tile, self, tile.source, tile.heights, Vector2i(0, side))
	_upload(tile)


func _local(sha: String, extension: String) -> PackedByteArray:
	var path := "%s/%s.%s" % [ProjectSettings.globalize_path(LOCAL_BLOBS), sha, extension]
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


func _decoded(tile_key: int, height_bytes: PackedByteArray, colour_bytes: PackedByteArray) -> Tile:
	var heights := _image(height_bytes, _height_extension)
	var colours := _image(colour_bytes, _colour_extension)
	if heights == null or colours == null:
		return null
	var tile := Tile.new()
	tile.key = tile_key
	tile.face = tile_key >> 28
	tile.level = tile_key >> 24 & 15
	tile.x = tile_key & 4095
	tile.y = tile_key >> 12 & 4095
	tile.source = heights.get_data()
	tile.heights = tile.source
	tile.height_texture = ImageTexture.create_from_image(heights)
	tile.colour_texture = ImageTexture.create_from_image(colours)
	tile.used = Engine.get_process_frames()
	return tile


# A square RGB image of exactly one tile, or null for anything else.
func _image(bytes: PackedByteArray, extension: String) -> Image:
	if bytes.is_empty():
		return null
	var image := Image.new()
	var result := FAILED
	match extension:
		"png":
			result = image.load_png_from_buffer(bytes)
		"webp":
			result = image.load_webp_from_buffer(bytes)
		"jpg":
			result = image.load_jpg_from_buffer(bytes)
	if result != OK or image.get_width() != side or image.get_height() != side:
		return null
	image.convert(Image.FORMAT_RGB8)
	return image


func _publish(tile: Tile) -> void:
	_tiles[tile.key] = tile
	changed.emit()


func _upload(tile: Tile) -> void:
	var image := Image.create_from_data(side, side, false, Image.FORMAT_RGB8, tile.heights)
	tile.height_texture.update(image)


func _pads_on(tile: Tile) -> Array[Dictionary]:
	return _pads.filter(_reaches.bind(tile))


func _pads_touch(pads: Array[Dictionary], tile: Tile) -> bool:
	return pads.any(_reaches.bind(tile))


func _reaches(pad: Dictionary, tile: Tile) -> bool:
	return Pads.window(pad, tile, self).has_area()


# Ground height at a face position given as Vector3(u, v, face); untouched leaves pads out.
func height_on(at: Vector3, untouched := false) -> float:
	var tile := _finest(at)
	if tile == null:
		return 0.0
	var spot := _spot(tile, at)
	return _smooth(tile.source if untouched else tile.heights, spot.x, spot.y) * gain + bias


func _finest(at: Vector3) -> Tile:
	var face := int(at.z)
	for level in range(levels - 1, -1, -1):
		var across := 1 << level
		var x := mini(int(at.x * across), across - 1)
		var y := mini(int(at.y * across), across - 1)
		var tile: Tile = _tiles.get(key(face, level, x, y))
		if tile != null:
			return tile
	return null


# Column and row of a face position inside a tile's image, as fractions of samples.
func _spot(tile: Tile, at: Vector3) -> Vector2:
	var across := float(tile_size << tile.level)
	return Vector2(at.x, at.y) * across - Vector2(tile.x, tile.y) * tile_size + Vector2.ONE * border


# The height through the samples around a spot as a Catmull-Rom surface, in height steps.
func _smooth(bytes: PackedByteArray, column: float, row: float) -> float:
	var x := clampi(int(column), 1, side - 3)
	var y := clampi(int(row), 1, side - 3)
	var across := _spline(column - x)
	var down := _spline(row - y)
	var sum := 0.0
	for i in 4:
		var at := ((y + i - 1) * side + x - 1) * HEIGHT_BYTES
		for j in 4:
			sum += down[i] * across[j] * bytes.decode_u16(at + j * HEIGHT_BYTES)
	return sum


func _spline(t: float) -> Vector4:
	return Vector4(((2.0 - t) * t - 1.0) * t, (3.0 * t - 5.0) * t * t + 2.0,
		((4.0 - 3.0 * t) * t + 1.0) * t, (t - 1.0) * t * t) * 0.5
