# Fetches a font for each script the bundled font cannot draw, the first time text needs it.
extends RefCounted

const JsonFile := preload("res://src/core/json_file.gd")
const Services := preload("res://src/core/services.gd")
const TABLE := "res://assets/fonts/scripts.json"
const FONT_PATH := "res://content/%s/%s"
const UPRIGHT := "res://assets/fonts/arimo.ttf"
# Another game's scene, which shows names and speech alone, is not given the italic.
const BUNDLED := [UPRIGHT, "res://assets/fonts/arimo_italic.ttf"]
const THEME_FONT := "gui/theme/custom_font"
const FETCHING := 1
const ATTACHED := 2
const WAITING_LIMIT := 32

# The player's language: a font made for it is tried first and fetched for its own sake.
static var language := OS.get_locale_language()

static var _packs := []
static var _entries := []
static var _starts := PackedInt32Array()
static var _ends := PackedInt32Array()
static var _owners := PackedInt32Array()
static var _states := {}
static var _fonts := {}
static var _waiting := []
static var _attaching := false
static var _stale := false
static var _bundled: Array[Font] = []


# Starts fetching the fonts this text needs and returns at once; text already on screen
# re-draws by itself when they arrive.
static func cover(text: String) -> void:
	var put_off := false
	for index: int in _entries_needed(text):
		if _is_awaited(_entries[index]):
			put_off = true
		else:
			_fetch(_entries[index]["pack"])
	if put_off and not _waiting.has(text):
		_waiting.append(text)
		if _waiting.size() > WAITING_LIMIT:
			_waiting.pop_front()


# The bundled font for a scene whose theme is not this game's, where nothing else holds it;
# null at home, where the theme draws with it already.
static func brought_font() -> Font:
	if _is_at_home() or not ResourceLoader.exists(UPRIGHT, "FontFile"):
		return null
	return _bundled_fonts()[0]


# Takes every fetched font away again, as at the start of a visit.
static func forget() -> void:
	_states.clear()
	_fonts.clear()
	_waiting.clear()
	await _attach()


static func _read_table() -> void:
	var table := JsonFile.read(TABLE)
	_packs = table["packs"]
	_entries = table["scripts"]
	var spans := []
	for index in _entries.size():
		for span: String in _entries[index]["ranges"]:
			var ends := span.split("-")
			spans.append([ends[0].hex_to_int(), ends[-1].hex_to_int(), index])
	spans.sort()
	for span: Array in spans:
		_starts.append(span[0])
		_ends.append(span[1])
		_owners.append(span[2])


# The table entry that draws this character, or -1 when the bundled font does or nothing can.
static func _entry_of(code: int) -> int:
	if _starts.is_empty():
		_read_table()
	if code < _starts[0]:
		return -1
	var at := _starts.bsearch(code + 1) - 1
	return _owners[at] if code <= _ends[at] else -1


# The entries, in the table's order, that hold a character of the text no font here draws yet.
static func _entries_needed(text: String) -> Array:
	var needed := {}
	for i in text.length():
		var code := text.unicode_at(i)
		var index := _entry_of(code)
		if index != -1 and not needed.has(index) and not _is_drawn(code, _entries[index]):
			needed[index] = true
	var order := needed.keys()
	order.sort()
	return order


static func _is_drawn(code: int, entry: Dictionary) -> bool:
	if _states.get(entry["pack"]) == ATTACHED:
		return true
	for pack: String in _neighbours(entry):
		if _has_glyph(pack, code):
			return true
	return false


static func _has_glyph(pack: String, code: int) -> bool:
	for font: FontFile in _fonts.get(pack, []):
		if font.has_char(code):
			return true
	return false


# True while a font that may draw this entry's characters too is on its way.
static func _is_awaited(entry: Dictionary) -> bool:
	for pack: String in _neighbours(entry):
		if _states.get(pack) == FETCHING:
			return true
	return false


# The packs that draw some of this entry's characters too. A pack made for the player's own
# language has none: its font is fetched whatever else could stand in for it.
static func _neighbours(entry: Dictionary) -> Array:
	if language in _pack(entry["pack"]).get("languages", []):
		return []
	return entry.get("after", [])


static func _fetch(pack: String) -> void:
	if _states.has(pack):
		return
	_states[pack] = FETCHING
	var fonts := await _loaded(pack)
	if fonts.is_empty():
		_states.erase(pack)
	else:
		_states[pack] = ATTACHED
		_fonts[pack] = fonts
		_attach()
	var waiting := _waiting
	_waiting = []
	for text: String in waiting:
		cover(text)


static func _loaded(pack: String) -> Array:
	var fonts := []
	if not await Services.packs().need([pack]):
		return fonts
	for file: String in _pack(pack)["fonts"]:
		var path := FONT_PATH % [pack, file]
		var font: Resource = load(path) if ResourceLoader.exists(path, "FontFile") else null
		if not font is FontFile:
			return []
		fonts.append(font)
	return fonts


static func _pack(id: String) -> Dictionary:
	for pack: Dictionary in _packs:
		if pack["id"] == id:
			return pack
	return {}


# Hands every font here to the game's own fonts as fallbacks, one of them a frame.
static func _attach() -> void:
	_stale = true
	if _attaching:
		return
	_attaching = true
	while _stale:
		_stale = false
		for base in _own_fonts():
			base.fallbacks = _fallbacks()
			await Engine.get_main_loop().process_frame
			_measure_buttons()
	_attaching = false


# This engine build crashes when the font of a button changes twice with no layout between,
# which is every hidden button's case; measuring a button counts as its layout.
static func _measure_buttons() -> void:
	for button: Button in Engine.get_main_loop().root.find_children("*", "Button", true, false):
		button.get_minimum_size()


# The fonts fetched so far: those made for the player's language first, the rest in the
# table's order.
static func _fallbacks() -> Array[Font]:
	var own: Array[Font] = []
	var others: Array[Font] = []
	for pack: Dictionary in _packs:
		var list := own if language in pack.get("languages", []) else others
		list.append_array(_fonts.get(pack["id"], []))
	return own + others


# True where the project's theme is drawn with the bundled font: in this game itself.
static func _is_at_home() -> bool:
	return ProjectSettings.get_setting(THEME_FONT, "") == UPRIGHT


# Held from the first call on, so that every later load of the files finds these same fonts.
static func _bundled_fonts() -> Array[Font]:
	if not _bundled.is_empty():
		return _bundled
	for path: String in BUNDLED:
		if ResourceLoader.exists(path, "FontFile"):
			_bundled.append(load(path))
	return _bundled


# The fonts all the game's text is drawn with: the bundled files, which the interface's theme
# builds on, and the engine's own fallback font, which 3D labels use.
static func _own_fonts() -> Array[Font]:
	var fonts: Array[Font] = []
	fonts.append_array(_bundled_fonts())
	# In another game's scene the theme and the engine's font are that game's to keep.
	if not _is_at_home():
		return fonts
	var theme := ThemeDB.get_project_theme()
	for font in [ThemeDB.fallback_font, theme.default_font if theme != null else null]:
		if font != null and not fonts.has(font):
			fonts.append(font)
	return fonts
