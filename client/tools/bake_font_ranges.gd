# Rewrites the exact ranges in assets/fonts/scripts.json from what each font pack's fonts draw.
extends SceneTree

const JsonFile := preload("res://src/core/json_file.gd")
const TABLE := "res://assets/fonts/scripts.json"
const FONT_PATH := "res://content/%s/%s"
const BUNDLED := "res://assets/fonts/arimo.ttf"
const HEX := "%04X"
const INDENT := "  "


func _init() -> void:
	var table := JsonFile.read(TABLE)
	var drawn := {}
	for pack: Dictionary in table["packs"]:
		drawn[pack["id"]] = _drawn_by(pack)
	var taken := _characters(load(BUNDLED))
	for entry: Dictionary in table["scripts"]:
		entry["ranges"] = _claimed(entry["blocks"], drawn[entry["pack"]], taken)
		print("%-16s %d ranges" % [entry["pack"], entry["ranges"].size()])
	var text := JSON.stringify(table, INDENT, false) + "\n"
	FileAccess.open(TABLE, FileAccess.WRITE).store_string(text)
	quit(0)


func _characters(font: Font) -> Dictionary:
	var characters := {}
	for character in font.get_supported_chars():
		characters[character.unicode_at(0)] = true
	return characters


func _drawn_by(pack: Dictionary) -> Dictionary:
	var drawn := {}
	for file: String in pack["fonts"]:
		drawn.merge(_characters(load(FONT_PATH % [pack["id"], file])))
	return drawn


# The characters of these blocks the fonts draw and nothing earlier has taken, as hex ranges.
func _claimed(blocks: Array, drawn: Dictionary, taken: Dictionary) -> Array:
	var ranges := []
	for block: String in blocks:
		ranges.append_array(_spans(_take(_codes(block), drawn, taken)))
	return ranges


# The codes among these that the fonts draw and nothing has taken yet, now marked as taken.
func _take(codes: Array, drawn: Dictionary, taken: Dictionary) -> Array:
	var mine := []
	for code: int in codes:
		if drawn.has(code) and not taken.has(code):
			taken[code] = true
			mine.append(code)
	return mine


func _codes(span: String) -> Array:
	var ends := span.split("-")
	return range(ends[0].hex_to_int(), ends[-1].hex_to_int() + 1)


# Rising character codes as "first-last" spans, a lone code as itself.
func _spans(codes: Array) -> Array:
	var spans := []
	var first := -1
	for i in codes.size():
		if first == -1:
			first = codes[i]
		if i + 1 < codes.size() and codes[i + 1] == codes[i] + 1:
			continue
		spans.append(HEX % first if first == codes[i] else "%s-%s" % [HEX % first, HEX % codes[i]])
		first = -1
	return spans
