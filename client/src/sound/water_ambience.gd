# Continuous water loops: gliding wake while swimming and the muffled sea under water.
extends Node

const WorldBus := preload("res://src/sound/world_bus.gd")
const SWIM := "swim"
const UNDERWATER := "underwater"
const SILENT := 0.0005
const FADE_RATE := 4.5
const SWIM_SLOW := 0.4
const SWIM_FAST := 5.5
const UNDERWATER_FULL := 0.35

var _voices := {}
var _gains := {}
var _base_db := {}


func _exit_tree() -> void:
	WorldBus.reset()


func setup(pack: RefCounted) -> void:
	_add_loop(pack, SWIM, WorldBus.ensure())
	_add_loop(pack, UNDERWATER, WorldBus.MASTER)


# depth is metres of water above the listener; <= 0 means open air.
func update(delta: float, unlocked: bool, swimming: bool, speed: float, depth: float) -> void:
	WorldBus.set_underwater(depth, delta)
	var swim_target := smoothstep(SWIM_SLOW, SWIM_FAST, speed) if unlocked and swimming else 0.0
	var swim_pitch := 0.92 + 0.16 * clampf(speed / SWIM_FAST, 0.0, 1.0)
	_layer(SWIM, swim_target, swim_pitch, delta)
	var under_target := smoothstep(0.0, UNDERWATER_FULL, depth) if unlocked and depth > 0.0 else 0.0
	var under_pitch := clampf(1.0 - maxf(depth, 0.0) * 0.02, 0.88, 1.0)
	_layer(UNDERWATER, under_target, under_pitch, delta)


func _add_loop(pack: RefCounted, key: String, bus: StringName) -> void:
	if not pack.has_loop(key):
		return
	var entry: Dictionary = pack.loop(key)
	var voice := AudioStreamPlayer.new()
	voice.name = key.capitalize()
	voice.bus = bus
	voice.stream = entry["stream"]
	voice.volume_db = linear_to_db(SILENT)
	add_child(voice)
	_voices[key] = voice
	_gains[key] = 0.0
	_base_db[key] = entry["volume_db"]


func _layer(key: String, target: float, pitch: float, delta: float) -> void:
	if not _voices.has(key):
		return
	var voice: AudioStreamPlayer = _voices[key]
	var rate := 1.0 - exp(-maxf(delta, 0.0) * FADE_RATE)
	var gain := lerpf(_gains[key], target, rate)
	_gains[key] = gain
	if gain < SILENT:
		if voice.playing:
			voice.stop()
		return
	voice.volume_db = _base_db[key] + linear_to_db(gain)
	voice.pitch_scale = lerpf(voice.pitch_scale, pitch, rate)
	if not voice.playing:
		voice.play()
