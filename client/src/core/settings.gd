# The player's own choices, kept between visits.
extends Node

signal changed(key: String)

const JsonFile := preload("res://src/core/json_file.gd")
const PATH := "user://settings.json"
const QUALITY_LOW := 0
const QUALITY_MEDIUM := 1
const QUALITY_HIGH := 2
const QUALITY := "quality"
const VOLUME := "master_volume"
const MASTER_BUS := 0
const DEFAULTS := {
	"quality": QUALITY_MEDIUM,
	"master_volume": 0.8,
	"mouse_sensitivity": 1.0,
	"vr_snap_turn": true,
	"vr_seated": false,
	"show_name_tags": true,
	"loading_music": true,
	"players_limited": true,
	"players_distance": 300.0,
	"lamps_near": false,
}
# Settings that follow the quality tier until the player picks a value of their own: what each
# holds at low, medium and high. Distances are in metres.
const PRESETS := {
	"detail_download": [30.0, 30.0, 60.0],
	"room_download": [10.0, 10.0, 30.0],
	"draw_limited": [true, true, false],
	"draw_distance": [40.0, 80.0, 200.0],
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
	if _overrides.has(key):
		return _overrides[key]
	return _values[key] if _values.has(key) else PRESETS[key][value(QUALITY)]


# True when the player has set a value of their own over the quality tier's.
func is_custom(key: String) -> bool:
	return PRESETS.has(key) and _values.has(key)


# Gives up the player's own values for whatever the quality tier can decide.
func follow_quality() -> void:
	for key: String in PRESETS:
		if _values.erase(key):
			changed.emit(key)
	_save()


# Replaces a setting until cleared, without changing what the player saved.
func override(key: String, v: Variant) -> void:
	assert(DEFAULTS.has(key), "unknown setting '%s'" % key)
	_overrides[key] = v
	_announce(key)


func clear_override(key: String) -> void:
	if _overrides.erase(key):
		_announce(key)


func put(key: String, v: Variant) -> void:
	assert(DEFAULTS.has(key) or PRESETS.has(key), "unknown setting '%s'" % key)
	if _values.get(key) == v:
		return
	_values[key] = v
	_save()
	_announce(key)


func _save() -> void:
	FileAccess.open(PATH, FileAccess.WRITE).store_string(JSON.stringify(_values))


# A change of quality also changes every setting that follows it.
func _announce(key: String) -> void:
	changed.emit(key)
	if key != QUALITY:
		return
	for follower: String in PRESETS:
		if not is_custom(follower):
			changed.emit(follower)


func _adopt(saved: Dictionary) -> void:
	for key: String in DEFAULTS.keys() + PRESETS.keys():
		if not saved.has(key):
			continue
		var default: Variant = DEFAULTS[key] if DEFAULTS.has(key) else PRESETS[key][0]
		var restored: Variant = _as_default_type(saved[key], default)
		if restored != null:
			_values[key] = restored


# JSON has one number type, so a saved whole number comes back as a float.
func _as_default_type(saved: Variant, default: Variant) -> Variant:
	if default is int and saved is float:
		return int(saved)
	return saved if typeof(saved) == typeof(default) else null


func _default_quality() -> int:
	return QUALITY_LOW if is_phone() else QUALITY_MEDIUM


func is_phone() -> bool:
	return OS.has_feature("web_android") or OS.has_feature("web_ios")
