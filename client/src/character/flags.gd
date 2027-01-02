# Fetches the server's flag list and flag images once each, and tells which layout an image has.
extends RefCounted

const Catalog := preload("res://src/character/catalog.gd")
const Services := preload("res://src/core/services.gd")
const LIST_PATH := "/api/flags"
const IMAGE_PATH := "/assets/flags/%s.png?v=%s"
const VERSION_LENGTH := 12
const SHA_LENGTH := 64
const HEX_DIGITS := "0123456789abcdef"
const MAX_FLAGS := 4096
const MAX_LABEL_LENGTH := 64
const MAX_BYTES := 4 << 20
const MAX_SOURCE_SIDE := 4096
const MAX_SIDE := 1024
const KEPT_TEXTURES := 48
const RETRY_MSEC := 15000
const PNG_HEADER_BYTES := 24
const PNG_WIDTH_AT := 16
const PNG_HEIGHT_AT := 20
const HTTP_OK := 200
const PNG_SIGNATURE := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
const LAYOUT_ATLAS := 0
const LAYOUT_PLAIN := 1
const LAYOUT_META := "flag_layout"
const MARGIN_TOP := 0.27
const MARGIN_BOTTOM := 0.72
const GUTTER := Vector2(0.46, 0.54)
const PANEL_ROWS := Vector2(0.34, 0.66)
const PANEL_ROW_TURNS := 5.0
const SAMPLES := 24
const SAME_COLOUR := 0.04

static var _list := []
static var _by_id := {}
static var _asked_at := -RETRY_MSEC
static var _listed := false
static var _listing := false
static var _kept := {}
static var _alive := {}
static var _fetching := {}


# Every flag the server offers: [{id, label, sha256}].
static func list() -> Array:
	while _listing:
		await Engine.get_main_loop().process_frame
	if _listed or Time.get_ticks_msec() - _asked_at < RETRY_MSEC:
		return _list
	_listing = true
	_asked_at = Time.get_ticks_msec()
	var reply: Dictionary = await Services.net().api(LIST_PATH)
	_listing = false
	if reply["code"] == HTTP_OK and reply["data"].get("flags") is Array:
		_adopt_list(reply["data"]["flags"])
	return _list


# Asks the server again on the next call, for when its flags may have changed.
static func forget_list() -> void:
	_listed = false


# Starts over with an empty list, for another server's flags.
static func change_server() -> void:
	_adopt_list([])
	_listed = false
	_asked_at = -RETRY_MSEC


# The flag's texture, or null when the server has no such flag or it cannot be trusted.
static func texture(id: String) -> Texture2D:
	await list()
	if not _by_id.has(id):
		forget_list()
		await list()
	if not _by_id.has(id):
		return null
	while _fetching.has(id):
		await Engine.get_main_loop().process_frame
	var known := _remembered(id)
	if known != null:
		return known
	_fetching[id] = true
	var made := await _fetch(_by_id[id])
	_fetching.erase(id)
	if made != null:
		_remember(id, made)
	return made


# The well-formed rows of a flag list as the server sends it: [{id, label, sha256}].
static func entries(rows: Array) -> Array:
	var kept := []
	for row: Variant in rows.slice(0, MAX_FLAGS):
		if row is Dictionary and _is_entry(row):
			kept.append({"id": row["id"], "label": row["label"], "sha256": row["sha256"]})
	return kept


# LAYOUT_ATLAS or LAYOUT_PLAIN for a texture made here; the atlas for any other.
static func layout_of(flag: Texture2D) -> int:
	return flag.get_meta(LAYOUT_META, LAYOUT_ATLAS) if flag != null else LAYOUT_ATLAS


# A flag texture from an image, marked with the layout the image is found to have.
static func texture_from(image: Image) -> Texture2D:
	var layout := detect_layout(image)
	var side := maxi(image.get_width(), image.get_height())
	if side > MAX_SIDE:
		var scale := float(MAX_SIDE) / side
		image.resize(
			maxi(1, roundi(image.get_width() * scale)),
			maxi(1, roundi(image.get_height() * scale)),
			Image.INTERPOLATE_LANCZOS
		)
	image.generate_mipmaps()
	var made := ImageTexture.create_from_image(image)
	made.set_meta(LAYOUT_META, layout)
	return made


# The two-panel atlas is square, and outside its panels (the bands above and below them and
# the gutter between) it is one flat colour or clear, unlike the panels. All else is plain.
static func detect_layout(image: Image) -> int:
	if image.get_width() != image.get_height() or image.get_width() < SAMPLES:
		return LAYOUT_PLAIN
	var margin := image.get_pixel(0, 0)
	for at: Vector2 in _margin_points():
		if not _same(_pixel(image, at), margin):
			return LAYOUT_PLAIN
	return LAYOUT_ATLAS if _panels_differ(image, margin) else LAYOUT_PLAIN


static func _margin_points() -> Array:
	var points := []
	for i in SAMPLES:
		var along := (i + 0.5) / SAMPLES
		points.append(Vector2(along, MARGIN_TOP * along))
		points.append(Vector2(along, lerpf(MARGIN_BOTTOM, 1.0, along)))
		points.append(Vector2(lerpf(GUTTER.x, GUTTER.y, along), along))
		points.append(Vector2(lerpf(GUTTER.y, GUTTER.x, along), along))
	return points


static func _panels_differ(image: Image, margin: Color) -> bool:
	for at: Vector2 in _panel_points():
		if not _same(_pixel(image, at), margin):
			return true
	return false


static func _panel_points() -> Array:
	var points := []
	for i in SAMPLES:
		var along := (i + 0.5) / SAMPLES
		var row := lerpf(PANEL_ROWS.x, PANEL_ROWS.y, fposmod(along * PANEL_ROW_TURNS, 1.0))
		points.append(Vector2(along * GUTTER.x, row))
		points.append(Vector2(lerpf(GUTTER.y, 1.0, along), row))
	return points


static func _pixel(image: Image, at: Vector2) -> Color:
	var x := mini(int(at.x * image.get_width()), image.get_width() - 1)
	var y := mini(int(at.y * image.get_height()), image.get_height() - 1)
	return image.get_pixel(x, y)


static func _same(a: Color, b: Color) -> bool:
	if a.a < SAME_COLOUR and b.a < SAME_COLOUR:
		return true
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) + absf(a.a - b.a) < SAME_COLOUR


static func _adopt_list(rows: Array) -> void:
	_list = entries(rows)
	_by_id = {}
	for entry: Dictionary in _list:
		_by_id[entry["id"]] = entry
	_listed = true


static func _is_entry(row: Dictionary) -> bool:
	var label: Variant = row.get("label")
	if not Catalog.is_key(row.get("id")) or not label is String:
		return false
	return label.length() <= MAX_LABEL_LENGTH and _is_sha(row.get("sha256"))


static func _is_sha(value: Variant) -> bool:
	if not value is String or value.length() != SHA_LENGTH:
		return false
	return Catalog.is_spelled_with(value, HEX_DIGITS)


static func _fetch(entry: Dictionary) -> Texture2D:
	var sha: String = entry["sha256"]
	var path := IMAGE_PATH % [entry["id"], sha.left(VERSION_LENGTH)]
	var bytes: PackedByteArray = await Services.packs().verified(path, sha)
	if not is_small_png(bytes):
		return null
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK or image.is_empty():
		return null
	image.convert(Image.FORMAT_RGBA8)
	return texture_from(image)


# Reads the size from the file's header, so an image too large to hold is never unpacked.
static func is_small_png(bytes: PackedByteArray) -> bool:
	if bytes.size() < PNG_HEADER_BYTES or bytes.size() > MAX_BYTES:
		return false
	for i in PNG_SIGNATURE.size():
		if bytes[i] != PNG_SIGNATURE[i]:
			return false
	var width := _big_endian(bytes, PNG_WIDTH_AT)
	var height := _big_endian(bytes, PNG_HEIGHT_AT)
	return width in range(1, MAX_SOURCE_SIDE + 1) and height in range(1, MAX_SOURCE_SIDE + 1)


static func _big_endian(bytes: PackedByteArray, at: int) -> int:
	return bytes[at] << 24 | bytes[at + 1] << 16 | bytes[at + 2] << 8 | bytes[at + 3]


static func _remembered(id: String) -> Texture2D:
	var sha: String = _by_id[id]["sha256"]
	var held: Texture2D = _kept.get(sha)
	if held == null and _alive.has(sha):
		held = (_alive[sha] as WeakRef).get_ref()
	if held != null:
		_remember(id, held)
	return held


# The newest few are held here; older ones live on only while a ball still wears them.
static func _remember(id: String, flag: Texture2D) -> void:
	var sha: String = _by_id[id]["sha256"]
	_kept.erase(sha)
	_kept[sha] = flag
	_alive[sha] = weakref(flag)
	if _kept.size() > KEPT_TEXTURES:
		_kept.erase(_kept.keys()[0])
	for other: String in _alive.keys():
		if (_alive[other] as WeakRef).get_ref() == null:
			_alive.erase(other)
