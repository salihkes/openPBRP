# The game's sound effects: hears the players, the session and the interface, and plays for them.
extends Node3D

signal played(event: String, file: String)

const SoundPack := preload("res://src/sound/sound_pack.gd")
const EventPlayer := preload("res://src/sound/event_player.gd")
const Voices := preload("res://src/sound/voices.gd")
const Movement := preload("res://src/sound/movement.gd")
const Crowd := preload("res://src/sound/crowd.gd")
const InterfaceEar := preload("res://src/sound/interface_ear.gd")
const WaterAmbience := preload("res://src/sound/water_ambience.gd")
const MoveBuffer := preload("res://src/character/move_buffer.gd")
const Services := preload("res://src/core/services.gd")
const PlanetSpace := preload("res://src/core/planet_space.gd")
const GROUP := "sounds"
const HOP := "hop"
const RUN_HOP := "hop_run"
const BUBBLE := "speech_bubble"
const NOTICE_EVENTS := {"info": "notice", "warn": "ui_error"}
# How much of its volume the weakest landing or splash keeps.
const SOFTEST := 0.35

var _pack: RefCounted
var _events: RefCounted
var _player: Node3D
var _players: Node3D
var _water: Node3D
var _water_audio: Node
var _own := Movement.new()
var _own_at := Vector3.ZERO
var _crowd := Crowd.new()
var _clock := 0.0
var _unlocked := false
var _earshot := 0.0
var _due := []


func _ready() -> void:
	add_to_group(GROUP)
	process_mode = PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	advance(delta)


# A browser lets sound start only once the player has pressed something; until then every
# event is dropped, so nothing piles up to burst out later.
func _input(event: InputEvent) -> void:
	if _is_a_press(event):
		unlock()


# Lets sound start without waiting for a press: for a scene that is playing sound already.
func unlock() -> void:
	_unlocked = true
	set_process_input(false)


# Loads the sound pack and starts listening. Any argument may be null and is then ignored.
func setup(player: Node3D, players: Node3D, interface: Control, water: Node3D = null) -> void:
	_pack = SoundPack.new()
	if not _pack.load_table():
		_pack = null
		return
	_earshot = _pack.earshot()
	var voices: Node = Voices.new()
	add_child(voices)
	voices.build(_pack.voices(SoundPack.FLAT), _pack.voices(SoundPack.PLACED))
	_events = EventPlayer.new(_pack, voices, _ear)
	_events.played.connect(played.emit)
	_listen_to_game()
	_listen_to_player(player)
	_listen_to_players(players)
	_listen_to_interface(interface)
	_listen_to_water(water)


# Plays one of the events named in sounds.json: at a point of the scene when at is a Vector3
# and the event is positional, otherwise the same in both ears.
func play(event: String, at: Variant = null) -> void:
	_request(event, to_local(at) if at is Vector3 else null, 0.0)


# Makes an event play another of its sets from sounds.json, until the game is closed.
func use(event: String, choice: String) -> bool:
	return _pack != null and _pack.choose(event, choice)


# One step of listening and playing; _process calls it every frame.
func advance(delta: float) -> void:
	_clock += delta
	if _pack == null:
		return
	# Sounds are placed and measured in the planet's own metres, as the players are.
	PlanetSpace.keep(self, _players)
	_events.advance(delta)
	_follow_player(delta)
	_play_due()
	_events.end_frame()


# What a browser takes as the player's own doing; a gamepad does not count there.
static func _is_a_press(event: InputEvent) -> bool:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	if event is InputEventScreenTouch:
		return not event.pressed
	if event is InputEventMouseButton:
		return event.pressed and event.button_index <= MOUSE_BUTTON_MIDDLE
	if event is InputEventJoypadButton:
		return event.pressed and not OS.has_feature("web")
	return event is InputEventKey and event.pressed


# at is null or a place in this node's metres.
func _request(event: String, at: Variant, gain_db: float) -> void:
	if _pack != null and _unlocked:
		_events.request(event, at, gain_db)


# Where the listener is: the camera, which in VR is the headset. null before there is one.
func _ear() -> Variant:
	var camera := get_viewport().get_camera_3d()
	return to_local(camera.global_position) if camera != null else null


func _place_of(node: Node3D) -> Vector3:
	return to_local(node.global_position)


static func _gain_db(strength: float) -> float:
	return linear_to_db(lerpf(SOFTEST, 1.0, strength))


func _listen_to_player(player: Node3D) -> void:
	if player == null:
		return
	_player = player
	_own_at = _place_of(player)
	player.body.hopped.connect(_on_own_hop)
	player.teleported.connect(_on_teleported)


func _listen_to_players(players: Node3D) -> void:
	if players == null:
		return
	_players = players
	PlanetSpace.keep(self, players)
	players.child_entered_tree.connect(_on_other_added)
	for ball: Node in players.get_children():
		_on_other_added(ball)
	var game := Services.game()
	game.players_moved.connect(_on_players_moved)
	game.player_left.connect(_crowd.forget)
	game.ended.connect(_crowd.clear.unbind(1))


func _listen_to_game() -> void:
	var game := Services.game()
	game.chat_received.connect(_on_chat)
	game.player_joined.connect(play.bind("player_join").unbind(1))
	game.player_left.connect(play.bind("player_leave").unbind(1))
	game.look_changed.connect(_on_look_changed)
	game.notice_received.connect(_on_notice)
	game.ended.connect(play.bind("connection_lost").unbind(1))


func _listen_to_interface(interface: Control) -> void:
	if interface == null:
		return
	var ear := InterfaceEar.new()
	add_child(ear)
	ear.heard.connect(play)
	ear.watch(interface)


func _listen_to_water(water: Node3D) -> void:
	_water = water
	if _player == null and _water == null:
		return
	if _pack.loop_names().is_empty():
		return
	_water_audio = WaterAmbience.new()
	add_child(_water_audio)
	_water_audio.setup(_pack)


func _follow_player(delta: float) -> void:
	if delta <= 0.0:
		return
	var swimming := false
	var speed := 0.0
	if is_instance_valid(_player):
		var at := _place_of(_player)
		var travel := at - _own_at
		var pace := travel.slide(at.normalized()).length() / delta
		var state: int = _player.state_bits()
		swimming = state & Services.SWIMMING != 0
		speed = travel.length() / delta
		_own_at = at
		for event: Array in _own.step(state, _player.body.vertical_speed, pace, delta):
			_request(event[0], null, _gain_db(event[1]))
	if _water_audio != null:
		_water_audio.update(delta, _unlocked, swimming, speed, _submersion())


func _submersion() -> float:
	if not is_instance_valid(_water):
		return 0.0
	var ear: Variant = _ear()
	if ear == null:
		return 0.0
	return maxf(_water.submersion(ear), 0.0)


# The others are drawn a moment behind their reports, so their sounds wait as long.
func _on_players_moved(rows: Variant) -> void:
	var ear: Variant = _ear()
	if ear == null:
		return
	for moment: Array in _crowd.follow(rows, ear, _earshot, _clock):
		_due.append([_clock + MoveBuffer.DELAY, moment])


func _play_due() -> void:
	while not _due.is_empty() and _due[0][0] <= _clock:
		var moment: Array = _due.pop_front()[1]
		var ball := _ball_of(moment[0])
		if ball != null:
			_request(moment[1], _place_of(ball), _gain_db(moment[2]))


func _is_me(id: Variant) -> bool:
	return id is int and id == Services.game().me.get("id")


func _ball_of(id: Variant) -> Node3D:
	if not is_instance_valid(_players) or not id is int:
		return null
	return _players.node_for(id)


func _on_other_added(ball: Node) -> void:
	if ball.has_signal("hopped") and not ball.hopped.is_connected(_on_other_hop):
		ball.hopped.connect(_on_other_hop.bind(ball))


func _on_own_hop(running: bool) -> void:
	play(_hop_event(running))


func _on_other_hop(running: bool, ball: Node3D) -> void:
	play(_hop_event(running), ball.global_position)


static func _hop_event(running: bool) -> String:
	return RUN_HOP if running else HOP


func _on_teleported() -> void:
	_own.reset()
	_own_at = _place_of(_player)
	play("teleport")


# Someone speaking nearby is heard where their bubble pops up; anyone farther as a soft tick.
func _on_chat(id: Variant, _speaker: Variant, _text: Variant) -> void:
	if _is_me(id):
		play("chat_send")
	elif not _hear_nearby(BUBBLE, _ball_of(id)):
		play("chat_receive")


func _hear_nearby(event: String, ball: Node3D) -> bool:
	var ear: Variant = _ear()
	if ball == null or ear == null or not _pack.has(event):
		return false
	if _place_of(ball).distance_to(ear) > _pack.event(event)["distance"]:
		return false
	play(event, ball.global_position)
	return true


func _on_look_changed(id: Variant, _look: Variant) -> void:
	if _is_me(id):
		play("look_change")


func _on_notice(_text: Variant, kind: Variant) -> void:
	if kind is String and NOTICE_EVENTS.has(kind):
		play(NOTICE_EVENTS[kind])
