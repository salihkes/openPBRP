# Plays the pack's events through the voices: least gaps, one per group a frame, varied files.
extends RefCounted

signal played(event: String, file: String)

# Sounds of one event from places this far apart do not hold each other back.
const PLACE_CELL := 2.0
const MOST_PLACES := 512

var _pack: RefCounted
var _voices: Node
var _ear: Callable
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _last_start := {}
var _last_file := {}
var _held := {}


# ear gives the listener's place, or null while there is no listener.
func _init(pack: RefCounted, voices: Node, ear: Callable) -> void:
	_pack = pack
	_voices = voices
	_ear = ear


func advance(delta: float) -> void:
	_clock += delta
	_voices.advance(delta)


# Events that share a group wait for the end of the frame, where the weightiest alone plays:
# a window closing is heard instead of the click that closed it.
func request(event: String, at: Variant, gain_db: float) -> void:
	if not _pack.has(event):
		return
	var group: String = _pack.event(event)["group"]
	if group == "":
		_start(event, at, gain_db)
	elif not _held.has(group) or _outweighs(event, _held[group][0]):
		_held[group] = [event, at, gain_db]


func end_frame() -> void:
	_play_held()
	if _last_start.size() > MOST_PLACES:
		_last_start.clear()


func _outweighs(event: String, other: String) -> bool:
	return _pack.event(event)["priority"] >= _pack.event(other)["priority"]


func _play_held() -> void:
	for held: Array in _held.values():
		_start(held[0], held[1], held[2])
	_held.clear()


func _start(event: String, at: Variant, gain_db: float) -> void:
	var entry: Dictionary = _pack.event(event)
	var placed: bool = at is Vector3 and entry["positional"]
	var key := event + (str(Vector3i((at / PLACE_CELL).round())) if placed else "")
	if _clock - _last_start.get(key, -INF) < entry["gap"]:
		return
	var stream := _next_stream(event, entry["streams"])
	var pitch := _rng.randf_range(entry["pitch"].x, entry["pitch"].y)
	var volume: float = entry["volume_db"] + gain_db
	if not placed:
		_voices.play_flat(stream, volume, pitch, entry["positional"])
	elif not _play_at(stream, volume, pitch, at, entry["distance"]):
		return
	_last_start[key] = _clock
	played.emit(event, stream.resource_path.get_file())


func _play_at(stream: AudioStream, volume: float, pitch: float, at: Vector3,
		reach: float) -> bool:
	var ear: Variant = _ear.call()
	return ear != null and _voices.play_at(stream, volume, pitch, at, reach, ear)


# Never the same file twice running, when the event has several.
func _next_stream(event: String, streams: Array) -> AudioStream:
	var index := _rng.randi_range(0, streams.size() - 1)
	if streams.size() > 1 and index == _last_file.get(event):
		index = (index + _rng.randi_range(1, streams.size() - 1)) % streams.size()
	_last_file[event] = index
	return streams[index]
