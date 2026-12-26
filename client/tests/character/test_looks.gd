# Looks, flags and speech: broken input falls back to defaults, layouts are told apart.
extends "res://tests/character/harness.gd"

const JsonFile := preload("res://src/core/json_file.gd")
const CONTRACT := "res://../protocol/messages.json"
const RED := Color(0.8, 0.1, 0.1)
const PLAIN_BANDS := [Color.BLACK, Color(0.87, 0.0, 0.0), Color(1.0, 0.81, 0.0)]
const SQUARE := Vector2i(256, 256)
const BROKEN_LOOK := {"flag": 5, "shape": null, "mood": [], "items": "hat"}
const BLINK_ART := "eyes_blink.png"
const NAME_TAGS := "show_name_tags"
const USUAL_LOOK := {"flag": "uk", "shape": "auto", "mood": "neutral", "items": []}
const DEFAULT_ART := "res://content/countryball/flag_default.png"
const HAT := "res://content/gentleman/hat.tscn"
const SUPPLIED := [HAT, "res://content/neckwear/scarf.tscn", FLAGS + "italy.png",
	FLAGS + "israel.png"]

var _catalog: Script
var _flags: Script
var _bubble: Script
var _hops := 0


func needs() -> Array:
	return SUPPLIED


func run() -> void:
	at_least = 62
	_catalog = part("catalog")
	_flags = part("flags")
	_bubble = part("speech_bubble")
	_cleans_looks()
	_keeps_good_looks()
	_agrees_with_the_contract()
	_tells_layouts_apart()
	_marks_textures()
	_refuses_bad_flag_data()
	_keeps_speech_plain()
	var ball: Node3D = part("countryball").new()
	root.add_child(ball)
	_survives_broken_looks(ball)
	await _wears_items(ball)
	await _hides_in_first_person(ball)
	_can_hide_name_tags(ball)
	await _outlives_its_requests(ball)
	_blinks()
	_hops_along()
	_squashes()


func _cleans_looks() -> void:
	var usual: Dictionary = _catalog.default_look()
	check.same(usual, USUAL_LOOK, "default look")
	var odd := {"flag": "UK!", "shape": "sphere", "mood": "furious", "items": [1, null, "unknown"]}
	for broken: Variant in [{}, BROKEN_LOOK, odd, {"flag": "a".repeat(40), "extra": true}]:
		check.same(_catalog.clean_look(broken), usual, "a broken look becomes the default")
	var saved: Dictionary = _catalog.clean_look({"items": ["no_longer_made", "scarf"]})
	check.same(saved["items"], ["scarf"], "an item that is gone drops out of a saved look")


func _keeps_good_looks() -> void:
	var items := ["gentleman_hat", "fez", "gentleman_monocle", "gentleman_hat"]
	var both: Dictionary = _catalog.clean_look(
		{"flag": "italy", "shape": "cube", "mood": "sad", "items": items}
	)
	check.same(both["items"], ["gentleman_hat", "gentleman_monocle"], "one item to a slot")
	check.ok(both["flag"] == "italy" and both["shape"] == "cube" and both["mood"] == "sad",
			"good values are kept")
	check.same(_catalog.resolve_shape("auto", "israel"), "tesseract", "auto picks the flag's shape")
	check.same(_catalog.resolve_shape("auto", "kazakhstan_old"), "rectangle_horizontal",
			"also for variants of a flag")
	check.same(_catalog.resolve_shape("auto", "france"), "ball", "auto is a ball for other flags")
	check.same(_catalog.resolve_shape("triangle", "israel"), "triangle", "a chosen shape wins")
	check.same(_catalog.item_scene("gentleman_hat"), HAT,
			"items have scenes")
	check.same(_catalog.item_scene("no_such_item"), "", "unknown items have none")


func _agrees_with_the_contract() -> void:
	var items: Dictionary = JsonFile.read(CONTRACT)["types"]["look"]["object"]["items"]
	check.same(_catalog.MAX_ITEMS, int(items["max"]), "as many items as the contract allows")


func _tells_layouts_apart() -> void:
	var atlas: int = _flags.LAYOUT_ATLAS
	var plain: int = _flags.LAYOUT_PLAIN
	var default_art: Texture2D = load(DEFAULT_ART)
	var striped := banded(SQUARE, [RED, Color.WHITE, RED])
	var emblem := banded(SQUARE, [Color.WHITE])
	emblem.fill_rect(Rect2i(96, 96, 64, 64), RED)
	check.same(_flags.detect_layout(flag_image("italy")), atlas, "italy.png is the two-panel atlas")
	check.same(_flags.detect_layout(flag_image("israel")), atlas, "israel.png is the atlas")
	check.same(_flags.detect_layout(default_art.get_image()), atlas, "the default art is the atlas")
	check.same(_flags.detect_layout(banded(Vector2i(1024, 1024), PLAIN_BANDS)), plain,
			"a square three-band flag is plain")
	check.same(_flags.detect_layout(banded(Vector2i(300, 200), [RED, Color.WHITE])), plain,
			"a wide image is plain")
	check.same(_flags.detect_layout(striped), plain, "a square red-white-red flag is plain")
	check.same(_flags.detect_layout(emblem), plain, "a square flag with a middle emblem is plain")
	check.same(_flags.detect_layout(banded(SQUARE, [RED])), plain, "one flat colour is plain")


func _marks_textures() -> void:
	var default_art: Texture2D = load(DEFAULT_ART)
	var plain: Texture2D = _flags.texture_from(banded(Vector2i(1024, 1024), PLAIN_BANDS))
	var atlas: Texture2D = _flags.texture_from(flag_image("italy"))
	var huge: Texture2D = _flags.texture_from(banded(Vector2i(3000, 1500), [RED, Color.WHITE]))
	check.same(_flags.layout_of(plain), _flags.LAYOUT_PLAIN, "textures remember their layout")
	check.same(_flags.layout_of(atlas), _flags.LAYOUT_ATLAS, "atlas ones too")
	check.same(_flags.layout_of(null), _flags.LAYOUT_ATLAS, "no flag at all shows as the atlas")
	check.same(_flags.layout_of(default_art), _flags.LAYOUT_ATLAS, "the built-in art is an atlas")
	check.same(huge.get_size(), Vector2(1024, 512), "big flags are shrunk to fit")


func _refuses_bad_flag_data() -> void:
	var path := ProjectSettings.globalize_path(FLAGS + "italy.png")
	var real := FileAccess.get_file_as_bytes(path)
	var bomb := real.duplicate()
	bomb.encode_u32(16, 0x30750000)
	check.ok(_flags.is_small_png(real), "a real flag file is accepted")
	check.ok(not _flags.is_small_png(bomb), "a file claiming an enormous size is never unpacked")
	check.ok(not _flags.is_small_png("just text".to_utf8_buffer()), "other data is refused")
	check.ok(not _flags.is_small_png(PackedByteArray()), "nothing is refused")
	var sha := "ab".repeat(32)
	var listed: Array = _flags.entries([
		{"id": "italy", "label": "Italy", "sha256": sha, "extra": "ignored"},
		{"id": "Bad Id", "label": "x", "sha256": sha},
		{"id": "short", "label": "x", "sha256": "abc"},
		{"id": "long", "label": "x".repeat(65), "sha256": sha},
		"row", null, 5,
		{"id": "blank", "label": "", "sha256": sha},
	])
	check.same(listed.size(), 2, "only well-formed flag rows are listed")
	check.same(listed[0].keys(), ["id", "label", "sha256"], "and carry only what the game uses")


func _keeps_speech_plain() -> void:
	var font := ThemeDB.fallback_font
	check.same(_bubble.plain("  hi\nthere\t\u0007 "), "hi there",
			"line breaks and control characters become spaces")
	check.same(_bubble.plain("x".repeat(500)).length(), _bubble.MAX_CHARACTERS,
			"long speech is cut at the limit")
	var long: String = _bubble.plain("many words here ".repeat(40))
	var lines: PackedStringArray = _bubble.wrapped(long, font)
	check.ok(lines.size() == _bubble.MAX_LINES and lines[-1].ends_with("…"), "at most four lines")
	var widest := 0.0
	for line in lines:
		widest = maxf(widest, font.get_string_size(line, 0, -1, _bubble.FONT_SIZE).x)
	check.ok(widest <= _bubble.MAX_TEXT_WIDTH + 16.0, "lines fit the balloon: %.0f px" % widest)
	check.ok(_bubble.wrapped("", font).is_empty(), "nothing said shows nothing")
	var markup := "[b]bold[/b] [i]x[/i]"
	check.same(" ".join(_bubble.wrapped(markup, font)), markup, "markup is shown as typed")


func _survives_broken_looks(ball: Node3D) -> void:
	for broken: Variant in [{}, BROKEN_LOOK, {"shape": "sphere"}]:
		ball.apply_look(broken)
	check.same(ball.look(), _catalog.default_look(), "broken looks leave the default look on")
	ball.set_mood("furious")
	ball.set_label("Name\nwith [b]markup[/b] " + "x".repeat(80))
	var name_shown: String = tag_of(ball).text
	check.ok(name_shown.length() <= ball.MAX_LABEL and not name_shown.contains("\n"),
			"name tags are one short line")
	for shape: String in _catalog.shapes():
		ball.apply_look({"shape": shape, "flag": "israel", "mood": "angry"})
		ball.animate(5.0, true, false, STEP)
		ball.animate(0.0, false, false, STEP)
	check.same(ball.shape_id(), "cube", "every shape can be worn; it ends as the last")
	ball.apply_look({"shape": "auto", "flag": "israel"})
	check.same(ball.shape_id(), "tesseract", "auto follows the flag")


func _wears_items(ball: Node3D) -> void:
	ball.apply_look({"items": ["gentleman_hat", "gentleman_monocle", "no_such_item"]})
	var monocle: Node3D = ball.worn("gentleman_monocle")
	var hat: Node3D = ball.worn("gentleman_hat")
	check.ok(hat != null and monocle != null and ball.worn("no_such_item") == null,
			"wears known items")
	for i in FIT_FRAMES:
		if monocle.has_node("RimAndChain/InkOutline") and hat.has_node("Hat/InkOutline"):
			break
		await process_frame
	check.ok(monocle.has_node("RimAndChain/InkOutline") and hat.has_node("Hat/InkOutline"),
			"items get their ink outline")
	check.ok(not monocle.has_node("Lens/InkOutline"), "but not the glass")
	check.ok(ball.height() > 1.5 and ball.height() < 1.75,
			"the hat makes the ball taller: %.2f m" % ball.height())
	ball.apply_look({"items": ["ushanka"]})
	check.ok(ball.worn("ushanka") != null and ball.worn("gentleman_hat") == null,
			"changing outfit takes the old one off")


func _hides_in_first_person(ball: Node3D) -> void:
	ball.say("hello")
	ball.first_person = true
	await process_frame
	check.ok(not skin_of(ball).is_visible_in_tree() and not speech_of(ball).visible,
			"first person hides the ball and its own speech")
	check.ok(not tag_of(ball).visible, "and its name")
	ball.first_person = false
	await process_frame
	check.ok(skin_of(ball).is_visible_in_tree() and speech_of(ball).visible
			and tag_of(ball).visible, "third person shows them again")


func _can_hide_name_tags(ball: Node3D) -> void:
	var settings := root.get_node("Settings")
	var usual: bool = settings.value(NAME_TAGS)
	settings.put(NAME_TAGS, false)
	check.ok(not tag_of(ball).visible, "name tags can be switched off")
	settings.put(NAME_TAGS, true)
	check.ok(tag_of(ball).visible, "and on again")
	settings.put(NAME_TAGS, usual)


# A ball freed while its flag and hat are still on their way must not be reached for.
func _outlives_its_requests(ball: Node3D) -> void:
	var short_lived: Node3D = part("countryball").new()
	root.add_child(short_lived)
	short_lived.apply_look({"items": ["gentleman_hat"], "flag": "italy"})
	short_lived.free()
	ball.queue_free()
	for i in 5:
		await process_frame


func _blinks() -> void:
	var ball: Node3D = part("countryball").new()
	root.add_child(ball)
	var blinks := 0
	var shut_frames := 0
	var was_shut := false
	for i in 60 * 30:
		ball.animate(0.0, true, false, STEP)
		var shut := eye_art(ball) == BLINK_ART
		blinks += int(shut and not was_shut)
		shut_frames += int(shut)
		was_shut = shut
	var shut_seconds := shut_frames * STEP / maxi(blinks, 1)
	check.ok(blinks >= 5 and blinks <= 15, "blinks every 2 to 6 seconds: %d in 30 s" % blinks)
	check.near(shut_seconds, 0.15, "each blink lasts about 0.15 s", 0.02)
	ball.free()


func _hops_along() -> void:
	var ball: Node3D = part("countryball").new()
	root.add_child(ball)
	ball.hopped.connect(func(_running): _hops += 1)
	var walking := _hops_in_ten_seconds(ball, 4.0) / 10.0
	var running := _hops_in_ten_seconds(ball, 8.0) / 10.0
	check.ok(walking > 1.1 and walking < 1.45, "hops about 1.27 times a second: %.2f" % walking)
	check.near(running / walking, 2.0, "twice as fast running", 0.15)
	var swing := Vector2(INF, -INF)
	for i in 120:
		ball.animate(4.0, true, false, STEP)
		var height := skin_of(ball).global_position.y
		swing = Vector2(minf(swing.x, height), maxf(swing.y, height))
	check.near((swing.y - swing.x) * 0.5, 0.06, "a hop is 6 cm each way", 0.003)
	ball.free()


func _hops_in_ten_seconds(ball: Node3D, speed: float) -> int:
	var before := _hops
	for i in 60 * 10:
		ball.animate(speed, true, false, STEP)
	return _hops - before


func _stretch(ball: Node3D) -> Vector3:
	return skin_of(ball).global_basis.get_scale() / ball.MODEL_SCALE


func _squashes() -> void:
	var ball: Node3D = part("countryball").new()
	root.add_child(ball)
	ball.animate(8.0, true, false, STEP)
	var running := _stretch(ball)
	check.ok(absf(running.y - 0.8) < 0.001 and absf(running.x - 1.1) < 0.001,
			"squashes while running: %s" % running)
	ball.vertical_speed = -10.0
	ball.animate(0.0, false, false, STEP)
	var falling := _stretch(ball)
	check.ok(falling.x > 1.4 and falling.y < 0.72, "wider and flatter when falling: %s" % falling)
	for i in 120:
		ball.animate(0.0, true, false, STEP)
	check.ok(_stretch(ball).distance_to(Vector3.ONE) < 0.001, "settles back into shape")
	ball.free()
