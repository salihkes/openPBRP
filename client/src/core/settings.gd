# The player's own choices, kept between visits.
extends Node

signal changed(key: String)

const JsonFile := preload("res://src/core/json_file.gd")
const PATH := "user://settings.json"
const QUALITY_LOW := 0
const QUALITY_MEDIUM := 1
const QUALITY_HIGH := 2
const VOLUME := "master_volume"
const MASTER_BUS := 0
const DEFAULTS := {
	"quality": QUALITY_MEDIUM,
	"master_volume": 0.8,
	"mouse_sensitivity": 1.0,
	"vr_snap_turn": true,
	"vr_seated": false,
	"show_name_tags": true,
}

var _values := DEFAULTS.duplicate()
var _overrides := {}


func _ready() -> void:
	_restore()
	_apply_volume()
	changed.connect(_on_changed)


func _restore() -> void:
	if not FileAccess.file_exists(PATH):
		_values["quality"] = _default_quality()
		return
	_adopt(JsonFile.read(PATH))


func _on_changed(key: String) -> void:
	if key == VOLUME:
		_apply_volume()


func _apply_volume() -> void:
	AudioServer.set_bus_volume_db(MASTER_BUS, linear_to_db(value(VOLUME)))


func value(key: String) -> Variant:
	return _overrides.get(key, _values[key])


# Replaces a setting until cleared, without changing what the player saved.
func override(key: String, v: Variant) -> void:
	assert(DEFAULTS.has(key), "unknown setting '%s'" % key)
	_overrides[key] = v
	changed.emit(key)


func clear_override(key: String) -> void:
	if _overrides.erase(key):
		changed.emit(key)


func put(key: String, v: Variant) -> void:
	assert(DEFAULTS.has(key), "unknown setting '%s'" % key)
	if _values[key] == v:
		return
	_values[key] = v
	FileAccess.open(PATH, FileAccess.WRITE).store_string(JSON.stringify(_values))
	changed.emit(key)


func _adopt(saved: Dictionary) -> void:
	for key in DEFAULTS:
		if not saved.has(key):
			continue
		var restored: Variant = _as_default_type(saved[key], DEFAULTS[key])
		if restored != null:
			_values[key] = restored


# JSON has one number type, so a saved whole number comes back as a float.
func _as_default_type(saved: Variant, default: Variant) -> Variant:
	if default is int and saved is float:
		return int(saved)
	return saved if typeof(saved) == typeof(default) else null


func _default_quality() -> int:
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return QUALITY_LOW
	return QUALITY_MEDIUM
