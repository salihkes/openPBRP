# The sounds of building: parts made and removed for everyone, selecting and tools for the builder.
extends RefCounted

const Store := preload("res://plugins/build/store.gd")
const PLACE := "build_place"
const DELETE := "build_delete"
const SELECT := "build_select"
const TOOL := "build_tool"
# Changes of one kind that follow each other within this long are one run.
const RUN_MSEC := 300

# The game's sound module, or null where there is none.
var sounds: Node

var _clock: Callable
var _last_change := {}


# clock gives milliseconds; tests pass their own.
func _init(game_sounds: Node, store: Store, clock := Time.get_ticks_msec) -> void:
	sounds = game_sounds
	_clock = clock
	store.made.connect(_on_change.bind(PLACE))
	store.unmade.connect(_on_change.bind(DELETE))


# Plays an event the same in both ears, or at a place when at is a Vector3.
func play(event: String, at: Variant = null) -> void:
	if is_instance_valid(sounds):
		sounds.play(event, at)


# A large change reaches players as many small ones; only the first of a run is heard.
func _on_change(at: Variant, event: String) -> void:
	var now: int = _clock.call()
	var is_in_run: bool = now - _last_change.get(event, -RUN_MSEC) < RUN_MSEC
	_last_change[event] = now
	if not is_in_run:
		play(event, at)
