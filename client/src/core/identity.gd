# The values that belong to one deployment, read from data/identity.json.
extends Node

const JsonFile := preload("res://src/core/json_file.gd")
const PERSONAL := "res://data/identity.json"
const TEMPLATE := "res://data/identity.example.json"

var _values := {}


func _ready() -> void:
	var path := PERSONAL if FileAccess.file_exists(PERSONAL) else TEMPLATE
	_values = JsonFile.read(path)


func value(key: String) -> Variant:
	assert(_values.has(key), "identity has no '%s'" % key)
	return _values[key]


# A value a deployment may leave out, as text; "" when it is missing or not text.
func optional(key: String) -> String:
	var stated: Variant = _values.get(key)
	return stated if stated is String else ""
