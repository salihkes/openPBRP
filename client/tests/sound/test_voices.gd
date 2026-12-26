# A crowd: a hundred players hopping at once use only the few 3D voices, the nearest first.
extends "res://tests/sound/harness.gd"

const CROWD := 100
const SPACING := 2.5
const WITHIN_EARSHOT := 9

var _sounds: Node
var _crowd: Node3D


func run() -> void:
	_crowd = load("res://tests/sound/crowd_stub.gd").new()
	root.add_child(_crowd)
	add_ear(SPOT)
	_sounds = add_sounds()
	_sounds.setup(null, _crowd, null)
	await press_a_key()
	for i in CROWD:
		_crowd.add_ball(i, SPOT + Vector3.RIGHT * SPACING * (i + 1))
	_hears_the_nearest()
	_hears_nobody_far_away()
	_keeps_a_far_voice_for_a_far_sound()


func _hop(ids: Array) -> void:
	heard.clear()
	advance(_sounds, 1.0)
	for id: int in ids:
		_crowd.node_for(id).hopped.emit(false)
	_sounds.advance(STEP)


func _busy_distances() -> Array:
	var distances := []
	for voice: AudioStreamPlayer3D in used_voices(_sounds, "AudioStreamPlayer3D"):
		distances.append(snappedf(voice.position.distance_to(SPOT), 0.1))
	distances.sort()
	return distances


func _hears_the_nearest() -> void:
	var order := range(CROWD)
	seed(11)
	order.shuffle()
	_hop(order)
	var spatial := voices(_sounds, "AudioStreamPlayer3D").size()
	var flat := voices(_sounds, "AudioStreamPlayer").size()
	checks.same([spatial, flat], [6, 8], "a hundred hops at once leave the 3D and flat voices few")
	var nearest := range(1, 7).map(func(i): return snappedf(i * SPACING, 0.1))
	checks.ok(_busy_distances() == nearest,
		"the six voices play the six nearest: %s m" % [_busy_distances()])
	checks.ok(heard.size() <= WITHIN_EARSHOT,
		"only the players within 24 m were ever started: %d" % heard.size())


func _hears_nobody_far_away() -> void:
	_hop(range(10, CROWD))
	checks.ok(heard.is_empty(), "players beyond earshot start nothing")


# A nearer sound may take a busy voice from a farther one, never the other way round.
func _keeps_a_far_voice_for_a_far_sound() -> void:
	_hop(range(0, 6))
	_crowd.node_for(7).hopped.emit(false)
	checks.ok(heard.size() == 6 and not _busy_distances().has(8 * SPACING),
		"with every voice busy nearby, a farther hop is left out")
