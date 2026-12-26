# Fonts for other scripts: the table, what is fetched and when, and text re-drawing on arrival.
extends "res://tests/ui/ui_test.gd"

const JsonFile := preload("res://src/core/json_file.gd")
const COVERAGE := "res://src/ui/font_coverage.gd"
const BUBBLE := "res://src/character/speech_bubble.gd"
const TABLE := "res://assets/fonts/scripts.json"
const BUNDLED := "res://assets/fonts/arimo.ttf"
const FONT_PATH := "res://content/%s/%s"
const ARABIC := "مرحبا بالعالم"
const THAI := "สวัสดี"
const TWO_SCRIPTS := "مرحبا नमस्ते"
const SAMPLES := {
	"مرحبا بالعالم": ["font_arabic"],
	"سلام دنیا، حال شما چطور است؟": ["font_arabic"],
	"שלום עולם": [],
	"Привет, мир! Γειά σου Κόσμε": [],
	"Tiếng Việt, Zażółć gęślą jaźń, İstanbul ğüşöç": [],
	"नमस्ते दुनिया": ["font_devanagari"],
	"বাংলা": ["font_bengali"],
	"தமிழ்": ["font_tamil"],
	"สวัสดีชาวโลก": ["font_thai"],
	"ქართული": ["font_georgian"],
	"Հայերեն": ["font_armenian"],
	"አማርኛ": ["font_ethiopic"],
	"안녕하세요 세계": ["font_korean"],
	"ひらがな カタカナ": ["font_japanese"],
	"你好世界": ["font_chinese"],
	"😀 🇵🇱 👍": ["font_emoji"],
	"a ⇒ b, ∀x": ["font_math"],
	"★ ✓ ♥": ["font_symbols"],
	"مرحبا नमस्ते": ["font_arabic", "font_devanagari"],
}
const CHINESE_FIRST := ["noto_sans_sc.otf", "noto_sans_kr.otf"]
const ALLOWED_FILES := ["ttf", "otf", "import", "txt"]
const SETTLE := 12
const FIRST_HAN := 0x4E00
const LAST_HAN := 0x9FFF
# The glyph number the text server gives a character no font draws.
const MISSING_GLYPH := 0xFFFFFF

# The font coverage script, loaded once the autoloads it reads are there.
var _coverage: Variant
var _table := {}
var _chinese: FontFile
var _japanese: FontFile
var _korean: FontFile


func run() -> void:
	fewest_checks = 129
	_coverage = load(COVERAGE)
	_table = JsonFile.read(TABLE)
	_chinese = load(FONT_PATH % ["font_chinese", "noto_sans_sc.otf"])
	_japanese = load(FONT_PATH % ["font_japanese", "noto_sans_jp.otf"])
	_korean = load(FONT_PATH % ["font_korean", "noto_sans_kr.otf"])
	packs.frames = 4
	_coverage.language = "en"
	_keeps_an_exact_table()
	_ships_only_fonts_and_licences()
	await _asks_for_the_right_packs()
	await _asks_once_for_each_script()
	await _shares_fonts_between_neighbours()
	await _orders_by_the_table()
	await _puts_the_players_language_first()
	await _tries_again_after_a_failure()
	await _reaches_every_font()
	await _redraws_when_a_font_arrives()
	await _hears_the_interface()
	await _fresh()


func _fresh() -> void:
	await _coverage.forget()
	await settle(4)
	packs.asked.clear()


# Covers the text and waits for every font it asked for.
func _cover(text: String) -> void:
	_coverage.cover(text)
	await settle(SETTLE)


func _draws(font: Font, text: String) -> bool:
	var line := TextLine.new()
	line.add_string(text, font, 16)
	var server := TextServerManager.get_primary_interface()
	for glyph: Dictionary in server.shaped_text_get_glyphs(line.get_rid()):
		if not (glyph["font_rid"] as RID).is_valid() or glyph["index"] == MISSING_GLYPH:
			return false
	return true


func _fonts_of(pack: Dictionary) -> Array:
	return pack["fonts"].map(func(file): return load(FONT_PATH % [pack["id"], file]))


func _codes(span: String) -> Array:
	var ends := span.split("-")
	return range(ends[0].hex_to_int(), ends[-1].hex_to_int() + 1)


# Every character the table gives a pack is one its fonts draw and the bundled font does not.
func _keeps_an_exact_table() -> void:
	var fonts := {}
	for pack: Dictionary in _table["packs"]:
		fonts[pack["id"]] = _fonts_of(pack)
	var seen := {}
	var wrong := 0
	for entry: Dictionary in _table["scripts"]:
		for span: String in entry["ranges"]:
			wrong += _wrongly_given(_codes(span), fonts[entry["pack"]], seen)
	checks.same(wrong, 0, "each of the table's characters belongs to one pack that draws it")
	checks.ok(seen.size() > 40000, "the table covers the scripts' characters")


# How many of these characters the fonts do not draw, the bundled font does, or were seen before.
func _wrongly_given(codes: Array, fonts: Array, seen: Dictionary) -> int:
	var bundled: FontFile = load(BUNDLED)
	var wrong := 0
	for code: int in codes:
		var drawn: bool = fonts.any(func(font): return font.has_char(code))
		wrong += int(not drawn or bundled.has_char(code) or seen.has(code))
		seen[code] = true
	return wrong


func _ships_only_fonts_and_licences() -> void:
	for pack: Dictionary in _table["packs"]:
		var folder := "res://content/%s/" % pack["id"]
		var files := Array(DirAccess.get_files_at(folder))
		checks.ok(files.all(func(file): return file.get_extension() in ALLOWED_FILES),
				"%s holds only fonts and their licence" % pack["id"])
		var licence := FileAccess.get_file_as_string(folder + "licence.txt")
		checks.ok(licence.contains("Open Font License"), "%s carries its licence" % pack["id"])
		checks.ok(_fonts_of(pack).all(func(font): return font is FontFile),
				"%s has its fonts" % pack["id"])


func _asks_for_the_right_packs() -> void:
	for text: String in SAMPLES:
		await _fresh()
		await _cover(text)
		checks.same(packs.asked, SAMPLES[text], "the packs '%s' asks for" % text)


func _asks_once_for_each_script() -> void:
	await _fresh()
	_coverage.cover("Hello! Привет, שלום, Γειά, Zażółć gęślą jaźń")
	checks.ok(packs.asked.is_empty(), "text the bundled font draws asks for nothing")
	_coverage.cover(TWO_SCRIPTS)
	checks.same(packs.asked, ["font_arabic", "font_devanagari"], "two scripts ask for both")
	_coverage.cover("كيف حالك؟")
	checks.same(packs.asked.size(), 2, "a pack on its way is not asked for again")
	await settle(SETTLE)
	_coverage.cover(ARABIC)
	checks.same(packs.asked.size(), 2, "a pack that is here is not asked for again")
	checks.ok(_draws(ThemeDB.fallback_font, TWO_SCRIPTS), "both draw once their fonts are here")


# A Han character the first font lacks and the Chinese one has.
func _missing_from(font: FontFile) -> String:
	for code in range(FIRST_HAN, LAST_HAN):
		if _chinese.has_char(code) and not font.has_char(code):
			return String.chr(code)
	return ""


func _shares_fonts_between_neighbours() -> void:
	await _fresh()
	await _cover("こんにちは世界、元気ですか？")
	checks.same(packs.asked, ["font_japanese"], "Japanese text is drawn by the Japanese font alone")
	_coverage.cover("世界")
	checks.same(packs.asked, ["font_japanese"], "characters a font here draws ask for nothing more")
	await _cover(_missing_from(_japanese))
	checks.same(packs.asked, ["font_japanese", "font_chinese"],
			"a character the Japanese font lacks brings the Chinese one")
	await _fresh()
	await _cover("你好，世界！")
	checks.same(packs.asked, ["font_chinese"], "Chinese text and its punctuation need one font")
	await _fresh()
	await _cover("（！？）")
	checks.same(packs.asked, ["font_japanese"], "wide punctuation alone brings the smallest font")
	await _fresh()
	await _cover("안녕하세요、世界！")
	checks.same(packs.asked, ["font_korean"], "Korean text with borrowed characters needs one font")


func _fallback_files() -> Array:
	return ThemeDB.fallback_font.fallbacks.map(func(font): return font.resource_path.get_file())


func _orders_by_the_table() -> void:
	await _fresh()
	await _cover("안녕하세요")
	await _cover(_missing_from(_korean))
	checks.same(_fallback_files(), CHINESE_FIRST,
			"fonts are tried in the table's order, not the order they came in")


func _puts_the_players_language_first() -> void:
	await _fresh()
	_coverage.language = "zh"
	await _cover("안녕하세요、世界！")
	checks.same(packs.asked, ["font_korean", "font_chinese"],
			"a Chinese player's own font is fetched even where another could stand in")
	checks.same(_fallback_files(), CHINESE_FIRST, "and it is tried first")
	await _fresh()
	_coverage.language = "ko"
	await _cover("你好，世界！ 안녕")
	await _cover(_missing_from(_korean))
	checks.same(_fallback_files(), ["noto_sans_kr.otf", "noto_sans_sc.otf"],
			"a Korean player's own font is tried before the others")
	_coverage.language = "en"


func _tries_again_after_a_failure() -> void:
	await _fresh()
	packs.failing = ["font_thai"]
	await _cover(THAI)
	checks.ok(not _draws(ThemeDB.fallback_font, THAI), "a pack that fails changes nothing")
	packs.failing = []
	await _cover(THAI)
	checks.same(packs.asked, ["font_thai", "font_thai"], "a failed pack is asked for again")
	checks.ok(_draws(ThemeDB.fallback_font, THAI), "and draws once it arrives")


func _reaches_every_font() -> void:
	await _fresh()
	await _cover(ARABIC)
	var theme: Theme = load("res://src/ui/ui_theme.gd").make()
	var fonts := {
		"the theme's body font": theme.default_font,
		"the bold button font": theme.get_font("font", "Button"),
		"the heavy italic heading font": theme.get_font("font", "Heading"),
		"the bundled upright file": load(BUNDLED),
		"the bundled italic file": load("res://assets/fonts/arimo_italic.ttf"),
		"the engine's fallback font": ThemeDB.fallback_font,
		"the speech bubble and name tag font": load(BUBBLE).text_font(),
	}
	for name: String in fonts:
		checks.ok(_draws(fonts[name], ARABIC), "%s draws a fetched script" % name)


# How wide the balloon of a speech bubble is.
func _balloon_width(bubble: Node3D) -> float:
	var panel: MeshInstance3D = bubble.find_children("*", "MeshInstance3D", true, false)[0]
	return panel.mesh.size.x


func _redraws_when_a_font_arrives() -> void:
	await _fresh()
	packs.frames = 20
	var label := Label.new()
	label.text = ARABIC
	root.add_child(label)
	var bubble: Node3D = load(BUBBLE).new()
	root.add_child(bubble)
	bubble.say(ARABIC)
	_coverage.cover(ARABIC)
	await settle(4)
	var before := [label.get_minimum_size().x, _balloon_width(bubble)]
	checks.ok(not _draws(label.get_theme_font("font"), ARABIC), "before its font the text is boxes")
	await settle(30)
	checks.ok(_draws(label.get_theme_font("font"), ARABIC), "when the font arrives the text draws")
	checks.ok(label.get_minimum_size().x != before[0], "a label on screen measures itself again")
	var fresh: Node3D = load(BUBBLE).new()
	root.add_child(fresh)
	fresh.say(ARABIC)
	checks.ok(_balloon_width(bubble) != before[1], "a speech bubble already up is laid out again")
	checks.near(_balloon_width(bubble), _balloon_width(fresh), "to fit as a new one would")
	checks.ok(bubble.seconds_left() > 0.0, "and keeps the time it had left")
	for node in [label, bubble, fresh]:
		node.queue_free()
	packs.frames = 4


func _hears_the_interface() -> void:
	await _fresh()
	var hud := open("res://src/ui/hud.gd")
	await settle()
	checks.ok(packs.asked.is_empty(), "the interface's own words need no fetched font")
	game.chat_received.emit(8, "Reichtangle", THAI)
	checks.same(packs.asked, ["font_thai"], "a chat line asks for its script")
	var field: LineEdit = part(hud, "ChatField")
	field.text = "안녕"
	field.text_changed.emit(field.text)
	checks.same(packs.asked, ["font_thai", "font_korean"], "typing in the chat field asks too")
	game.notice_received.emit("ახალი ამბები", "info")
	checks.same(packs.asked.back(), "font_georgian", "a server notice asks for its script")
	game.players[11] = Fixtures.player(11, "Հայ", "uk")
	game.player_joined.emit(game.players[11])
	checks.same(packs.asked.back(), "font_armenian", "a name asks for its script")
	await settle(SETTLE)
	await close(hud)
