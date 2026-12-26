# The sound table: every event has files that exist and load, and every value is in range.
extends "res://tests/sound/harness.gd"

const SoundPack := preload("res://src/sound/sound_pack.gd")
const KEYS := ["about", "like", "volume_db", "pitch", "gap", "positional", "distance", "group",
	"priority", "use", "sets"]
const LOOP_KEYS := ["about", "volume_db", "file"]
const LONGEST := 1.2
const SHORTEST_LOOP := 1.0
const PITCHES := Vector2(0.5, 2.0)
const LONGEST_GAP := 5.0
const FARTHEST := 100.0
const MOST_VOICES := 16

var _table := {}


func run() -> void:
	var pack: RefCounted = SoundPack.new()
	checks.ok(pack.load_table(), "the game loads the table")
	_table = pack.table()
	checks.ok(pack.text() == FileAccess.get_file_as_string(SoundPack.TABLE),
		"is laid out as the game writes it")
	_checks_sources()
	for name: String in _table["events"]:
		_checks_event(name, _table["events"][name])
	_checks_loops(pack)
	_plays_every_event(pack)
	_ships_nothing_unused()


func _checks_sources() -> void:
	for folder: String in _table["sources"]:
		var source: Dictionary = _table["sources"][folder]
		checks.ok(DirAccess.dir_exists_absolute(SoundPack.FOLDER + folder),
			"source %s has a folder" % folder)
		checks.ok(source.get("title", "") != "" and source.get("licence", "") != "",
			"source %s names itself and its licence" % folder)
		if source.has("licence_file"):
			checks.ok(FileAccess.file_exists(SoundPack.FOLDER + source["licence_file"]),
				"source %s ships its licence file" % folder)


func _checks_event(name: String, own: Dictionary) -> void:
	var problems := own.keys().filter(func(key: String): return not key in KEYS)
	var entry := own
	if own.has("like"):
		var base: Variant = _table["events"].get(own["like"])
		if not base is Dictionary or base.has("like"):
			problems.append("is like an event that is missing or itself borrows")
			base = {}
		entry = base.merged(own, true)
	problems.append_array(_value_problems(entry))
	problems.append_array(_file_problems(entry))
	checks.same(problems, [], "%s is in order" % name)


func _value_problems(entry: Dictionary) -> Array:
	var problems := []
	var volume: float = entry.get("volume_db", 0.0)
	if volume < SoundPack.QUIETEST or volume > SoundPack.LOUDEST:
		problems.append("volume_db %s" % volume)
	var pitch: Array = entry.get("pitch", [1.0, 1.0])
	if pitch.size() != 2 or pitch[0] > pitch[1] or pitch[0] < PITCHES.x or pitch[1] > PITCHES.y:
		problems.append("pitch %s" % [pitch])
	var gap: float = entry.get("gap", 0.0)
	if gap < 0.0 or gap > LONGEST_GAP:
		problems.append("gap %s" % gap)
	var distance: float = entry.get("distance", 0.0)
	if entry.get("positional", false) != (distance > 0.0) or distance > FARTHEST:
		problems.append("distance %s" % distance)
	if not entry.get("sets", {}).has(entry.get("use")):
		problems.append("uses a set it does not have")
	return problems


func _file_problems(entry: Dictionary) -> Array:
	var problems := []
	for choice: String in entry.get("sets", {}):
		if entry["sets"][choice].is_empty():
			problems.append("set %s is empty" % choice)
	for path: String in _listed(entry):
		var why := _file_problem(path)
		if why != "":
			problems.append("%s %s" % [path, why])
	return problems


# Every file an event lists, across all its sets.
func _listed(entry: Dictionary) -> Array:
	var paths := []
	for files: Array in entry.get("sets", {}).values():
		paths.append_array(files)
	return paths


# One-shots are held whole in memory, mono, short and never looped.
func _file_problem(path: String) -> String:
	if not _table["sources"].has(path.get_slice("/", 0)):
		return "has no source"
	if not ResourceLoader.exists(SoundPack.FOLDER + path, "AudioStream"):
		return "is missing"
	var stream: AudioStream = load(SoundPack.FOLDER + path)
	if stream == null:
		return "does not load"
	if stream.get_length() <= 0.0 or stream.get_length() > LONGEST:
		return "lasts %.2f s" % stream.get_length()
	if stream is AudioStreamWAV:
		var looped: bool = stream.loop_mode != AudioStreamWAV.LOOP_DISABLED
		return "loops or is stereo" if looped or stream.stereo else ""
	return "loops" if stream.loop else ""


func _plays_every_event(pack: RefCounted) -> void:
	var names: Array = _table["events"].keys()
	checks.same(names.filter(func(name): return not pack.has(name)), [],
		"every event has something to play")
	var silent := []
	for name: String in names:
		silent.append_array(_silent_sets(pack, name))
	checks.same(silent, [], "every set of every event can be played")
	checks.ok(pack.earshot() > 0.0 and pack.earshot() <= FARTHEST,
		"earshot is %.0f m" % pack.earshot())
	var count: int = pack.voices(SoundPack.FLAT) + pack.voices(SoundPack.PLACED)
	checks.ok(count <= MOST_VOICES, "the voices are few: %d" % count)


func _silent_sets(pack: RefCounted, name: String) -> Array:
	var silent := []
	for choice: String in pack.sets(name):
		if not pack.choose(name, choice) or not pack.has(name):
			silent.append("%s: %s" % [name, choice])
	return silent


func _checks_loops(pack: RefCounted) -> void:
	for name: String in _table.get("loops", {}):
		var raw: Dictionary = _table["loops"][name]
		var problems := raw.keys().filter(func(key: String): return not key in LOOP_KEYS)
		var volume: float = raw.get("volume_db", 0.0)
		if volume < SoundPack.QUIETEST or volume > SoundPack.LOUDEST:
			problems.append("volume_db %s" % volume)
		var why := _loop_problem(str(raw.get("file", "")))
		if why != "":
			problems.append(why)
		checks.same(problems, [], "loop %s is in order" % name)
		checks.ok(pack.has_loop(name), "loop %s loads" % name)


func _loop_problem(path: String) -> String:
	if not _table["sources"].has(path.get_slice("/", 0)):
		return "has no source"
	if not ResourceLoader.exists(SoundPack.FOLDER + path, "AudioStream"):
		return "is missing"
	var stream: AudioStream = load(SoundPack.FOLDER + path)
	if stream == null:
		return "does not load"
	if stream.get_length() < SHORTEST_LOOP:
		return "lasts %.2f s" % stream.get_length()
	if stream is AudioStreamWAV:
		var looped: bool = stream.loop_mode != AudioStreamWAV.LOOP_DISABLED
		return "is not looped or is stereo" if not looped or stream.stereo else ""
	return "is not looped" if not stream.loop else ""


func _ships_nothing_unused() -> void:
	var used := []
	for entry: Dictionary in _table["events"].values():
		used.append_array(_listed(entry))
	for entry: Dictionary in _table.get("loops", {}).values():
		used.append(str(entry.get("file", "")))
	var shipped := []
	for folder in DirAccess.get_directories_at(SoundPack.FOLDER):
		shipped.append_array(_sounds_in(folder))
	checks.same(shipped.filter(func(path): return not path in used), [],
		"every sound file is used by some set")


func _sounds_in(folder: String) -> Array:
	var paths := []
	for file in DirAccess.get_files_at(SoundPack.FOLDER + folder):
		if file.get_extension() in SoundPack.EXTENSIONS:
			paths.append("%s/%s" % [folder, file])
	return paths
