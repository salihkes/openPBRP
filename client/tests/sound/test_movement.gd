# The player's own countryball: recorded states make the right sounds, in order and on the hop.
extends "res://tests/sound/harness.gd"

const FLOOR := 1
const RUNNING := 2
const SWIMMING := 4
const WALK := 4.0
const RUN := 8.0
const JUMP := 8.0
const LOUDER_BY := 3.0
# Each line is [seconds, speed along the ground, state bits, speed away from the ground].
const RECORDING := [
	[0.3, 0.0, FLOOR, 0.0],
	[2.0, WALK, FLOOR, 0.0],
	[1.0, RUN, FLOOR | RUNNING, 0.0],
	[0.6, WALK, 0, JUMP],
	[0.2, 0.0, FLOOR, 0.0],
	[0.5, WALK, FLOOR, 0.0],
	[2.0, WALK, SWIMMING, 0.0],
	[0.5, WALK, FLOOR, 0.0],
]
const EXPECTED := ["hop", "hop", "hop", "hop_run", "hop_run", "jump", "land", "hop",
	"water_enter", "swim", "swim", "swim", "water_exit", "hop"]

var _sounds: Node
var _player: Node3D
var _times := []
var _clock := 0.0


func run() -> void:
	_player = load("res://tests/sound/player_stub.gd").new()
	root.add_child(_player)
	_player.global_position = SPOT
	_sounds = add_sounds()
	_sounds.setup(_player, null, null)
	_sounds.played.connect(func(_event, _file): _times.append(_clock))
	await press_a_key()
	_plays_a_recording()
	_lands_harder_after_a_longer_fall()
	_stays_quiet_through_a_teleport()
	_tells_a_jump_from_an_edge()


func _play(lines: Array) -> void:
	for line: Array in lines:
		for i in roundi(line[0] / STEP):
			_step(line[1], line[2], line[3])


func _step(speed: float, state: int, rise: float) -> void:
	_clock += STEP
	_player.global_position += Vector3.RIGHT * speed * STEP
	_player.state = state
	_player.body.vertical_speed = rise
	_player.body.animate(speed, state & FLOOR != 0, state & SWIMMING != 0, STEP)
	_sounds.advance(STEP)


func _plays_a_recording() -> void:
	_play(RECORDING)
	checks.ok(events() == EXPECTED, "walk, run, jump, land, into and out of water: %s" % [events()])
	var hop: float = TAU / _player.body.BOUNCE_RATE
	var first: float = _times[0] - 0.3
	checks.ok(absf(first - hop * 0.5) <= STEP,
		"the first hop sounds as the ball comes down: %.3f s" % first)
	var walk: float = _times[2] - _times[1]
	var sprint: float = _times[4] - _times[3]
	checks.ok(absf(walk - hop) <= STEP, "walking hops are %.3f s apart, as the animation is" % walk)
	checks.ok(absf(sprint - hop * 0.5) <= STEP, "running hops are twice as fast: %.3f s" % sprint)


func _landing_volume(fall: float) -> float:
	heard.clear()
	_play([[0.5, 0.0, FLOOR, 0.0], [fall, 0.0, 0, -5.0], [0.1, 0.0, FLOOR, 0.0]])
	for voice: AudioStreamPlayer in voices(_sounds, "AudioStreamPlayer"):
		var playing := "" if voice.stream == null else voice.stream.resource_path.get_file()
		if not heard.is_empty() and playing == files()[-1]:
			return voice.volume_db
	return NAN


func _lands_harder_after_a_longer_fall() -> void:
	var short := _landing_volume(0.3)
	checks.same(events(), ["land"], "walking off an edge lands without a jump")
	var long := _landing_volume(1.5)
	checks.ok(long > short + LOUDER_BY,
		"a 1.5 s fall lands louder than a 0.3 s one: %.1f dB against %.1f dB" % [long, short])
	_landing_volume(0.05)
	checks.ok(heard.is_empty(), "a bump of a twentieth of a second makes no landing")


func _stays_quiet_through_a_teleport() -> void:
	heard.clear()
	_play([[0.5, 0.0, 0, -9.0]])
	_player.global_position = SPOT
	_player.teleported.emit()
	_play([[0.5, 0.0, FLOOR, 0.0], [0.6, 0.0, SWIMMING, 0.0], [0.3, 0.0, FLOOR, 0.0]])
	checks.same(events(), ["teleport", "water_enter", "water_exit"],
		"a teleport sounds as one, without the landing it interrupts")


func _tells_a_jump_from_an_edge() -> void:
	heard.clear()
	_play([[0.5, 0.0, FLOOR, 0.0], [0.2, 0.0, 0, 6.0], [0.5, 0.0, SWIMMING, 0.0]])
	checks.same(events(), ["jump", "water_enter"], "a jump into water splashes instead of landing")
	heard.clear()
	_play([[0.6, WALK, FLOOR, 0.0]])
	for i in 12:
		_play([[0.05, WALK, SWIMMING, 0.0], [0.05, WALK, FLOOR, 0.0]])
	var splashes := events().filter(func(event): return event.begins_with("water"))
	checks.ok(splashes.size() <= 1, "paddling along the shoreline does not splash over and over: %s"
		% [splashes])
