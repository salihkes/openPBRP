# Continuous water ambience and underwater muffling: swim loop, underwater bed and World bus.
extends "res://tests/sound/harness.gd"

const WorldBus := preload("res://src/sound/world_bus.gd")
const FLOOR := 1
const SWIMMING := 4
const SWIM_SPEED := 4.0

var _player: Node3D
var _water: Node3D
var _sounds: Node
var _ear: Camera3D


class WaterStub extends Node3D:
	var depth := 0.0

	func submersion(_position: Vector3) -> float:
		return depth


func run() -> void:
	_player = load("res://tests/sound/player_stub.gd").new()
	root.add_child(_player)
	_player.global_position = SPOT
	_water = WaterStub.new()
	root.add_child(_water)
	_ear = add_ear(SPOT + Vector3.UP * 2.0)
	_sounds = add_sounds()
	_sounds.setup(_player, null, null, _water)
	await press_a_key()
	_swims_with_continuous_loop()
	_muffles_under_water()
	_routes_world_and_ui_buses()
	WorldBus.reset()


func _loop_voice(title: String) -> AudioStreamPlayer:
	return _sounds.find_child(title, true, false) as AudioStreamPlayer


func _step_player(speed: float, state: int, seconds: float) -> void:
	for i in roundi(seconds / STEP):
		_player.global_position += Vector3.RIGHT * speed * STEP
		_player.state = state
		_sounds.advance(STEP)


func _swims_with_continuous_loop() -> void:
	var swim := _loop_voice("Swim")
	checks.ok(swim != null, "a continuous swim loop voice exists")
	_step_player(0.0, FLOOR, 0.5)
	checks.ok(not swim.playing, "swim loop is quiet on land")
	_step_player(SWIM_SPEED, SWIMMING, 0.6)
	checks.ok(swim.playing, "swim loop plays while moving in water")
	checks.ok(swim.bus == WorldBus.BUS, "swim loop plays on the World bus")
	_step_player(0.0, SWIMMING, 2.0)
	checks.ok(not swim.playing, "swim loop fades out when floating still")


func _muffles_under_water() -> void:
	var under := _loop_voice("Underwater")
	checks.ok(under != null, "an underwater loop voice exists")
	var bus := AudioServer.get_bus_index(WorldBus.BUS)
	checks.ok(bus >= 0, "the World bus exists")
	_water.depth = 0.0
	_step_player(0.0, SWIMMING, 0.5)
	checks.ok(not under.playing, "underwater loop is quiet above the surface")
	checks.ok(not AudioServer.is_bus_effect_enabled(bus, 0),
		"World low-pass filter is disabled above water")
	_water.depth = 1.0
	_step_player(0.0, SWIMMING, 0.6)
	checks.ok(under.playing, "underwater loop plays beneath the surface")
	checks.ok(AudioServer.is_bus_effect_enabled(bus, 0),
		"World low-pass filter engages under water")
	var filter := AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter
	checks.ok(filter.cutoff_hz < 1200.0,
		"World cutoff drops under water: %.0f Hz" % filter.cutoff_hz)
	_water.depth = 0.0
	_step_player(0.0, SWIMMING, 2.0)
	checks.ok(not AudioServer.is_bus_effect_enabled(bus, 0),
		"World low-pass filter turns off again above water")
	checks.ok(not under.playing, "underwater loop fades out above water")


func _routes_world_and_ui_buses() -> void:
	_sounds.play("hop")
	_sounds.advance(STEP)
	var flat := voices(_sounds, "AudioStreamPlayer").filter(
		func(v: AudioStreamPlayer): return v.name.begins_with("Flat") and v.stream != null)
	checks.ok(not flat.is_empty() and flat[0].bus == WorldBus.BUS,
		"player movement sounds route to the World bus")
	_sounds.play("ui_click")
	_sounds.advance(STEP)
	var ui := voices(_sounds, "AudioStreamPlayer").filter(
		func(v: AudioStreamPlayer):
			return v.name.begins_with("Flat") and v.bus == WorldBus.MASTER and v.stream != null)
	checks.ok(not ui.is_empty(), "UI sounds stay on Master")
