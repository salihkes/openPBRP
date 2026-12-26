# Shared plumbing for the sound tests: a sound node that notes what it plays, and a listener.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const SOUNDS := "res://src/sound/sounds.gd"
const SOUND_PACK := "res://src/sound/sound_pack.gd"
const STEP := 1.0 / 60.0
const RADIUS := 637.494
const SPOT := Vector3.BACK * RADIUS

var checks := Checks.new()
# What the sound node played, in order: [event, file].
var heard := []


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	await root.get_node("Packs").prepare()
	var title := (get_script() as Script).resource_path.get_file()
	if not _has_sounds():
		checks.skip(self, title, "any sound file")
		return
	await run()
	checks.finish(self, title)


func _has_sounds() -> bool:
	var pack: RefCounted = load(SOUND_PACK).new()
	return pack.load_table() and not pack.names().is_empty()


func run() -> void:
	pass


# A sound node stepped by the test instead of by the frame.
func add_sounds() -> Node:
	var sounds: Node = load(SOUNDS).new()
	root.add_child(sounds)
	sounds.set_process(false)
	sounds.played.connect(func(event: String, file: String): heard.append([event, file]))
	return sounds


# The first key press, which is what lets a browser start sound.
func press_a_key() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	await process_frame


func add_ear(at: Vector3) -> Camera3D:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.global_position = at
	camera.make_current()
	return camera


func advance(sounds: Node, seconds: float) -> void:
	for i in roundi(seconds / STEP):
		sounds.advance(STEP)


func events() -> Array:
	return heard.map(func(entry: Array): return entry[0])


func files() -> Array:
	return heard.map(func(entry: Array): return entry[1])


func voices(sounds: Node, type: String) -> Array:
	return sounds.find_children("*", type, true, false)


# The voices of one type that have played something.
func used_voices(sounds: Node, type: String) -> Array:
	return voices(sounds, type).filter(func(voice: Node): return voice.stream != null)
