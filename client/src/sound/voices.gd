# A fixed set of voices: flat ones for sounds without a place, 3D ones for the nearest with one.
extends Node3D

const WorldBus := preload("res://src/sound/world_bus.gd")
const PlanetSpace := preload("res://src/core/planet_space.gd")
# The share of a sound's reach within which it is heard at full volume.
const NEAR_SHARE := 0.15
const NO_FILTER := 20500.0

var _flat := []
var _spatial := []
var _busy_until := {}
var _clock := 0.0
var _world_bus := WorldBus.MASTER


func build(flat_count: int, spatial_count: int) -> void:
	_world_bus = WorldBus.ensure()
	for i in flat_count:
		_flat.append(_add(AudioStreamPlayer.new(), "Flat%d" % i))
	for i in spatial_count:
		var voice: AudioStreamPlayer3D = _add(AudioStreamPlayer3D.new(), "Spatial%d" % i)
		voice.bus = _world_bus
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		voice.attenuation_filter_cutoff_hz = NO_FILTER
		voice.area_mask = 0
		_spatial.append(voice)


func advance(delta: float) -> void:
	_clock += delta


# When every flat voice is busy the one nearest its end gives way.
func play_flat(stream: AudioStream, volume_db: float, pitch: float, world := false) -> void:
	var voice := _idle(_flat)
	if voice == null:
		voice = _first_to_end(_flat)
	voice.bus = _world_bus if world else WorldBus.MASTER
	_start(voice, stream, volume_db, pitch)


# Plays at a place for a listener at ear, both and the reach in this node's own units. False
# when the place is out of reach, or every 3D voice is busy with something nearer.
func play_at(stream: AudioStream, volume_db: float, pitch: float, at: Vector3, reach: float,
		ear: Vector3) -> bool:
	var away := at.distance_to(ear)
	if away > reach:
		return false
	var voice := _idle(_spatial)
	if voice == null:
		voice = _farthest(ear)
		if voice.position.distance_to(ear) <= away:
			return false
	var unit := PlanetSpace.unit(self)
	voice.position = at
	voice.max_distance = reach * unit
	voice.unit_size = reach * NEAR_SHARE * unit
	voice.max_db = volume_db
	_start(voice, stream, volume_db, pitch)
	return true


func _add(voice: Node, voice_name: String) -> Node:
	voice.name = voice_name
	add_child(voice)
	_busy_until[voice] = 0.0
	return voice


func _start(voice: Node, stream: AudioStream, volume_db: float, pitch: float) -> void:
	voice.stream = stream
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	voice.play()
	_busy_until[voice] = _clock + stream.get_length() / pitch


func _idle(voices: Array) -> Node:
	for voice: Node in voices:
		if _busy_until[voice] <= _clock:
			return voice
	return null


func _first_to_end(voices: Array) -> Node:
	var first: Node = voices[0]
	for voice: Node in voices:
		if _busy_until[voice] < _busy_until[first]:
			first = voice
	return first


func _farthest(ear: Vector3) -> Node3D:
	var farthest: Node3D = _spatial[0]
	for voice: Node3D in _spatial:
		if voice.position.distance_squared_to(ear) > farthest.position.distance_squared_to(ear):
			farthest = voice
	return farthest
