# Reads the galaxy pack's JSON defensively: a wrong type becomes a safe default.
extends RefCounted

const JsonFile := preload("res://src/core/json_file.gd")

const MAX_FILE_BYTES := 4 * 1024 * 1024
const MAX_TEXT := 96


# The object a pack file holds; empty, with an error logged, when it is unusable.
static func dictionary(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE_BYTES:
		push_error("galaxy data unreadable: " + path)
		return {}
	var parsed := JsonFile.read(path)
	if parsed.is_empty():
		push_error("galaxy data malformed: " + path)
	return parsed


static func has_number(source: Dictionary, key: String) -> bool:
	return _is_number(source.get(key))


static func number(source: Dictionary, key: String, fallback: float = 0.0) -> float:
	return float(source[key]) if has_number(source, key) else fallback


static func text(source: Dictionary, key: String, fallback: String = "") -> String:
	var value: Variant = source.get(key)
	return (value as String).left(MAX_TEXT) if value is String else fallback


static func flag(source: Dictionary, key: String) -> bool:
	return source.get(key) is bool and source[key]


static func section(source: Dictionary, key: String) -> Dictionary:
	var value: Variant = source.get(key)
	return value if value is Dictionary else {}


# The Dictionary entries of an array field; anything else is dropped.
static func rows(source: Dictionary, key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var value: Variant = source.get(key)
	if not value is Array:
		return out
	for row: Variant in value:
		if row is Dictionary:
			out.append(row)
	return out


# A fixed-length array of finite numbers, or zeros.
static func numbers(source: Variant, count: int) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(count)
	if not source is Array or source.size() != count:
		return out
	for i in count:
		if _is_number(source[i]):
			out[i] = source[i]
	return out


static func color(source: Dictionary, key: String, fallback: Color) -> Color:
	var code := text(source, key)
	return Color.html(code) if Color.html_is_valid(code) else fallback


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)
