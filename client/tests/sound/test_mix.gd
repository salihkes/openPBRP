# What reaches the loudspeakers: every event's level at the mixer, and left and right in 3D.
extends "res://tests/sound/harness.gd"

const REPORT := "res://../output/sound/mix_levels.txt"
const MASTER := 0
const TAIL := 0.25
const CEILING := -3.0
const FLOOR := -45.0

var _sounds: Node
var _capture: AudioEffectCapture
var _lines := []


func run() -> void:
	root.get_node("Settings").override("master_volume", 1.0)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 2.0
	AudioServer.add_bus_effect(MASTER, _capture)
	_sounds = add_sounds()
	_sounds.set_process(true)
	_sounds.setup(null, null, null)
	await press_a_key()
	await _measures_every_event()
	await _pans_to_the_right(Vector3.BACK * RADIUS, "at the equator")
	await _pans_to_the_right(Vector3.DOWN * RADIUS, "at the south pole, upside down")
	await _pans_to_the_right(Vector3.RIGHT * RADIUS, "where up is sideways")
	AudioServer.remove_bus_effect(MASTER, AudioServer.get_bus_effect_count(MASTER) - 1)
	root.get_node("Settings").clear_override("master_volume")


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


# Plays an event and returns the loudest sample heard in each ear, as [left, right].
func _listen(event: String, at: Variant, seconds: float) -> Vector2:
	await _wait(0.1)
	_capture.clear_buffer()
	_sounds.play(event, at)
	await _wait(seconds + TAIL)
	var peaks := Vector2.ZERO
	for frame: Vector2 in _capture.get_buffer(_capture.get_frames_available()):
		peaks = peaks.max(frame.abs())
	return peaks


func _measures_every_event() -> void:
	var pack: RefCounted = load("res://src/sound/sound_pack.gd").new()
	pack.load_table()
	var worst := Vector2(INF, -INF)
	for event: String in pack.names():
		var longest := 0.0
		for stream: AudioStream in pack.event(event)["streams"]:
			longest = maxf(longest, stream.get_length())
		var peaks := await _listen(event, null, longest / pack.event(event)["pitch"].x)
		var peak := linear_to_db(maxf(peaks.x, peaks.y))
		worst = Vector2(minf(worst.x, peak), maxf(worst.y, peak))
		_lines.append("%-16s peak %6.1f dBFS at the master bus, set to %5.1f dB" % [
			event, peak, pack.event(event)["volume_db"]])
	var path := ProjectSettings.globalize_path(REPORT)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileAccess.open(path, FileAccess.WRITE).store_string("\n".join(_lines) + "\n")
	checks.ok(worst.x > FLOOR, "every event is heard at the master bus: %.1f dBFS" % worst.x)
	checks.ok(worst.y < CEILING, "none comes near clipping: loudest %.1f dBFS" % worst.y)


# The listener stands at a point of the round world looking north, or along any tangent at
# a pole; the sound is 6 m to their right.
func _pans_to_the_right(spot: Vector3, where: String) -> void:
	var up := spot.normalized()
	var ahead := Vector3.UP.slide(up)
	if ahead.length() < 0.1:
		ahead = Vector3.BACK.slide(up)
	ahead = ahead.normalized()
	var ear := add_ear(spot)
	ear.look_at(spot + ahead, up)
	var right := ahead.cross(up)
	var peaks := await _listen("water_enter", spot + right * 6.0 + ahead, 0.6)
	checks.ok(peaks.y > peaks.x * 1.5 and peaks.y > 0.01,
		"a splash to the right is in the right ear %s: left %.3f, right %.3f"
		% [where, peaks.x, peaks.y])
	ear.free()
