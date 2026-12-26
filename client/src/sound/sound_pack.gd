# The sound pack's table: which files each named event plays, how loud, how often and how far.
extends RefCounted

const JsonFile := preload("res://src/core/json_file.gd")
const FOLDER := "res://content/sounds/"
const TABLE := FOLDER + "sounds.json"
const EXTENSIONS := ["wav", "ogg"]
const QUIETEST := -40.0
const LOUDEST := 18.0
const PITCHES := Vector2(0.25, 4.0)
const LONGEST_GAP := 60.0
const FARTHEST := 500.0
const MOST_VOICES := 32
const FLAT := "flat"
const PLACED := "positional"
const DEFAULT_VOICES := {FLAT: 8, PLACED: 6}
const INDENT := "  "

var _table := {}
var _events := {}
var _loops := {}
var _streams := {}


# Reads the table and loads the sounds each event uses now. False if there is no table.
func load_table() -> bool:
	var parsed := JsonFile.read(TABLE)
	if not parsed.get("events") is Dictionary:
		return false
	_table = parsed
	_loops.clear()
	var silent := 0
	for name: String in _table["events"]:
		if not _adopt(name):
			silent += 1
	_load_loops()
	if silent > 0:
		push_warning("%d sound events have nothing to play" % silent)
	return true


func table() -> Dictionary:
	return _table


# The table in its file's layout, so that writing it back alters nothing else.
func text() -> String:
	return JSON.stringify(_table, INDENT, false) + "\n"


func names() -> Array:
	return _events.keys()


func has(event: String) -> bool:
	return _events.has(event)


# {volume_db, pitch, gap, positional, distance, group, priority, streams}
func event(name: String) -> Dictionary:
	return _events[name]


func loop_names() -> Array:
	return _loops.keys()


func has_loop(name: String) -> bool:
	return _loops.has(name)


# {volume_db, stream}
func loop(name: String) -> Dictionary:
	return _loops[name]


func voices(kind: String) -> int:
	var wanted: Variant = _table.get("voices", {})
	var count: Variant = wanted.get(kind) if wanted is Dictionary else null
	return clampi(int(_number(count, DEFAULT_VOICES[kind])), 1, MOST_VOICES)


# The farthest any positional event carries.
func earshot() -> float:
	var farthest := 0.0
	for entry: Dictionary in _events.values():
		if entry["positional"]:
			farthest = maxf(farthest, entry["distance"])
	return farthest


# The names of the sets an event can play, and the one it plays now.
func sets(name: String) -> Array:
	return _sets(name).keys()


func chosen(name: String) -> String:
	return str(_raw(name).get("use", ""))


func files(name: String, choice: String) -> Array:
	var listed: Variant = _sets(name).get(choice)
	return listed.filter(_is_sound_path) if listed is Array else []


# Makes an event play another of its sets, here and in every event that borrows from it.
func choose(name: String, choice: String) -> bool:
	if not _sets(name).has(choice):
		return false
	_table["events"][name]["use"] = choice
	for other: String in _table["events"]:
		if other == name or _table["events"][other].get("like") == name:
			_adopt(other)
	return true


# An event may borrow everything it does not say itself from the event it is "like".
func _raw(name: String) -> Dictionary:
	var own: Variant = _table["events"].get(name)
	if not own is Dictionary:
		return {}
	var base: Variant = _table["events"].get(own.get("like"))
	return base.merged(own, true) if base is Dictionary else own


func _sets(name: String) -> Dictionary:
	var listed: Variant = _raw(name).get("sets")
	return listed if listed is Dictionary else {}


# False when none of the event's files are here.
func _adopt(name: String) -> bool:
	var raw := _raw(name)
	var streams := []
	for path: String in files(name, chosen(name)):
		var stream := _stream(path)
		if stream != null:
			streams.append(stream)
	_events.erase(name)
	if streams.is_empty():
		return false
	_events[name] = {
		"volume_db": clampf(_number(raw.get("volume_db"), 0.0), QUIETEST, LOUDEST),
		"pitch": _pitches(raw.get("pitch")),
		"gap": clampf(_number(raw.get("gap"), 0.0), 0.0, LONGEST_GAP),
		"positional": raw.get("positional") == true,
		"distance": clampf(_number(raw.get("distance"), 0.0), 0.0, FARTHEST),
		"group": str(raw.get("group", "")),
		"priority": int(_number(raw.get("priority"), 0.0)),
		"streams": streams,
	}
	return true


func _load_loops() -> void:
	var loops: Variant = _table.get("loops")
	if not loops is Dictionary:
		return
	for name: String in loops:
		var raw: Variant = loops[name]
		if not raw is Dictionary:
			continue
		var path: Variant = raw.get("file")
		if not _is_sound_path(path):
			continue
		var stream := _stream(path)
		if stream == null:
			continue
		_loops[name] = {
			"volume_db": clampf(_number(raw.get("volume_db"), 0.0), QUIETEST, LOUDEST),
			"stream": stream,
		}


func _stream(path: String) -> AudioStream:
	if not _streams.has(path):
		var found := ResourceLoader.exists(FOLDER + path, "AudioStream")
		_streams[path] = load(FOLDER + path) as AudioStream if found else null
	return _streams[path]


static func _is_sound_path(path: Variant) -> bool:
	if not path is String or path.contains("..") or path.contains(":") or path.begins_with("/"):
		return false
	return path.get_extension() in EXTENSIONS


static func _pitches(span: Variant) -> Vector2:
	if not span is Array or span.size() != 2:
		return Vector2.ONE
	var low := clampf(_number(span[0], 1.0), PITCHES.x, PITCHES.y)
	return Vector2(low, clampf(_number(span[1], 1.0), low, PITCHES.y))


static func _number(value: Variant, fallback: float) -> float:
	return value if (value is float or value is int) and is_finite(value) else fallback
