# The other players and the session: sounds from where they happen, none from beyond earshot.
extends "res://tests/sound/harness.gd"

const FLOOR := 1
const ME := 1
const NEAR := 7
const FAR := 8
const REPORT := 0.1

var _game: Node
var _players: Node3D
var _sounds: Node
var _east := Vector3.RIGHT


func run() -> void:
	_game = root.get_node("Game")
	_game.me = {"id": ME}
	var planet: Node3D = load("res://tests/character/planet_stub.gd").new()
	root.add_child(planet)
	_players = load("res://src/character/players.gd").new()
	root.add_child(_players)
	_players.setup(planet)
	add_ear(SPOT + Vector3.BACK * 4.0)
	_sounds = add_sounds()
	_sounds.set_process(true)
	_sounds.setup(null, _players, null)
	await press_a_key()
	_game.player_joined.emit(_player(NEAR, SPOT + _east * 5.0))
	_game.player_joined.emit(_player(FAR, SPOT.rotated(Vector3.UP, 150.0 / RADIUS)))
	advance(_sounds, 2.0)
	await _hears_a_walk_nearby()
	await _hears_a_jump_and_a_landing()
	await _hears_nothing_from_afar()
	_survives_nonsense()
	_hears_speech()
	_hears_the_session()


func _player(id: int, at: Vector3) -> Dictionary:
	return {"id": id, "name": "Player%d" % id, "look": {}, "p": at, "yaw": 0.0, "s": FLOOR}


# Reports a player at each height above the ground in turn, a tenth of a second apart.
func _report(id: int, from: Vector3, stride: Vector3, heights: Array, states: Array) -> void:
	for i in heights.size():
		var at: Vector3 = (from + stride * i).normalized() * (RADIUS + heights[i])
		_game.players_moved.emit([[id, at.x, at.y, at.z, 0.0, states[i]]])
		await create_timer(REPORT).timeout


func _hears_a_walk_nearby() -> void:
	heard.clear()
	var steps := range(30)
	await _report(NEAR, SPOT + _east * 5.0, _east * 0.4, steps.map(func(_i): return 0.0),
		steps.map(func(_i): return FLOOR))
	var hops := events().count("hop")
	checks.ok(hops >= 2 and hops <= 4, "three seconds of another player's walk are %d hops" % hops)
	var busy := used_voices(_sounds, "AudioStreamPlayer3D")
	var ball: Node3D = _players.node_for(NEAR)
	checks.ok(busy.size() == 1 and busy[0].position.distance_to(ball.position) < 2.0,
		"heard from where the player is")


func _hears_a_jump_and_a_landing() -> void:
	heard.clear()
	var from: Vector3 = _players.node_for(NEAR).position
	await _report(NEAR, from, Vector3.ZERO, [0.0, 0.0], [FLOOR, FLOOR])
	_game.players_moved.emit([[NEAR, from.x, from.y, from.z * (1.0 + 0.5 / RADIUS), 0.0, 0]])
	_sounds.advance(0.1)
	checks.ok(heard.is_empty(), "another player's jump waits until their ball is drawn jumping")
	var heights := [1.0, 1.3, 1.0, 0.4, 0.0, 0.0]
	await _report(NEAR, from, Vector3.ZERO, heights, [0, 0, 0, 0, FLOOR, FLOOR])
	checks.same(events(), ["jump", "land"], "then the jump and the landing")


func _hears_nothing_from_afar() -> void:
	heard.clear()
	var from: Vector3 = _players.node_for(FAR).position
	var heights := [0.0, 0.0, 0.8, 1.2, 0.8, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var states := [FLOOR, FLOOR, 0, 0, 0, FLOOR, FLOOR, FLOOR, FLOOR, FLOOR, FLOOR, FLOOR]
	await _report(FAR, from, _east * 0.4, heights, states)
	checks.ok(heard.is_empty(), "a player 150 m away walks and jumps unheard")


func _survives_nonsense() -> void:
	for rows: Variant in ["nonsense", [[NEAR]], [[NEAR, NAN, 0.0, 0.0, 0.0, 0]], [null, 5],
			[[NEAR, 0.0, 0.0, 0.0, 0.0, 0]]]:
		_game.players_moved.emit(rows)
	_game.notice_received.emit(null, 7)
	_game.look_changed.emit(null, null)
	advance(_sounds, 0.5)
	checks.ok(events().is_empty(), "nonsense from the network makes no sound: %s" % [events()])
	_game.chat_received.emit("x", null, 5)
	checks.same(events(), ["chat_receive"], "a message from nobody known is only a far message")
	advance(_sounds, 0.5)


func _hears_speech() -> void:
	heard.clear()
	_game.chat_received.emit(NEAR, "Player7", "hello")
	_game.chat_received.emit(FAR, "Player8", "hello")
	_game.chat_received.emit(ME, "Me", "hello")
	checks.same(events(), ["speech_bubble", "chat_receive", "chat_send"],
		"a bubble nearby, a tick from afar and the player's own message")


func _hears_the_session() -> void:
	heard.clear()
	_game.player_joined.emit(_player(9, SPOT))
	_game.player_left.emit(9)
	_game.look_changed.emit(NEAR, {})
	_game.look_changed.emit(ME, {})
	advance(_sounds, 1.0)
	checks.same(events(), ["player_join", "player_leave", "look_change"],
		"joining, leaving and the player's own change of look")
	heard.clear()
	_game.notice_received.emit("Welcome", "info")
	advance(_sounds, 1.0)
	_game.notice_received.emit("Slow down", "warn")
	advance(_sounds, 1.0)
	_game.notice_received.emit("Goodbye", "kick")
	_game.ended.emit("Goodbye")
	advance(_sounds, 1.0)
	checks.same(events(), ["notice", "ui_error", "connection_lost"],
		"a notice, a refusal and the lost connection")
