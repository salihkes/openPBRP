# Virtual reality in the browser: the session, the player's rig and the interface on a panel.
extends Node3D

signal availability_changed(available: bool)
signal entered
signal exited
signal failed(message: String)
signal player_pointed(id: int)

const Session := preload("res://src/xr/session.gd")
const Simulator := preload("res://src/xr/simulator.gd")
const Rig := preload("res://src/xr/rig.gd")
const Hand := preload("res://src/xr/hand.gd")
const Locomotion := preload("res://src/xr/locomotion.gd")
const InterfacePanel := preload("res://src/xr/panel.gd")
const Keyboard := preload("res://src/xr/keyboard.gd")
const Pointer := preload("res://src/xr/pointer.gd")
const SIMULATE_ARGUMENT := "--vr-sim"
const NOT_READY := "Virtual reality starts once you are in the world."
const SEATED_LIFT := 0.45
const STANDING_EYES := 1.6
const QUALITY := "quality"
const SETTINGS := ["vr_snap_turn", "vr_seated"]
const MODEL_PACK := "xr"
const MODELS := "res://content/xr/%s.glb"
const NOBODY := 0
const AFTER_THE_PLAYER := 20

## The fake headset while simulating, otherwise null.
var simulator: Node
## The headset's parts: the play space with its head and hands, the two screens and the laser.
var rig: XROrigin3D = Rig.new()
var panel: Node3D = InterfacePanel.new()
var keyboard: Node3D = Keyboard.new()
var pointer: Node3D = Pointer.new()

var _session := Session.new()
var _locomotion: RefCounted
var _player: Node3D
var _camera_rig: Node3D
var _players: Node3D
var _interface: Control
var _active := false
var _was_first_person := false
var _was_picking := false


# The rig stays in the tree, hidden: its camera logs errors outside it once a headset reports.
func _init() -> void:
	process_priority = AFTER_THE_PLAYER
	rig.visible = false
	add_child(rig)
	rig.add_child(panel)
	rig.add_child(keyboard)
	rig.right.add_child(pointer)
	pointer.setup(rig.right, rig.camera, [keyboard, panel] as Array[Node3D])
	pointer.clicked.connect(rig.right.buzz)
	pointer.world_pointed.connect(_on_world_pointed)
	panel.text_focused.connect(_on_text_focused)
	_session.availability_changed.connect(_on_availability_changed)
	_session.started.connect(_begin)
	_session.ended.connect(_end)
	_session.failed.connect(failed.emit)
	_session.recentred.connect(_on_recentred)


# The engine turns processing on as the node becomes ready, so it is turned off here, not earlier.
func _ready() -> void:
	set_process(false)
	set_process_input(false)
	rig.camera.clear_current(false)


# Freed or taken out of the tree with the headset still on, it is taken off first.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_EXIT_TREE:
		leave()


# interface is the root of the game's 2D interface; it moves onto the panel while in VR.
func setup(player: Node3D, camera_rig: Node3D, players: Node3D, interface: Control) -> void:
	_player = player
	_camera_rig = camera_rig
	_players = players
	_interface = interface
	_locomotion = Locomotion.new(rig, player)
	player.teleported.connect(_on_teleported)
	Settings.changed.connect(_on_setting_changed)
	if SIMULATE_ARGUMENT in OS.get_cmdline_user_args():
		simulate(true)
		enter.call_deferred()


func is_available() -> bool:
	return simulator != null or _session.available


# Must be called straight from a button press: browsers start a session for nothing less.
func enter() -> void:
	if _active:
		return
	if _player == null:
		failed.emit(NOT_READY)
	elif simulator != null:
		simulator.start()
		_begin()
	else:
		_session.start()


func leave() -> void:
	if simulator == null:
		_session.stop()
	elif _active:
		_end()


# Swaps the browser's headset for one driven by the keyboard and mouse.
func simulate(enabled: bool) -> void:
	if enabled == (simulator != null):
		return
	leave()
	var was_available := is_available()
	if enabled:
		simulator = Simulator.new(rig)
		simulator.recentred.connect(_on_recentred)
		add_child(simulator)
	else:
		simulator.queue_free()
		simulator = null
	if is_available() != was_available:
		availability_changed.emit(is_available())


# One frame of the headset, after the player's own; _process calls it every frame in VR.
func advance(delta: float) -> void:
	rig.left.refresh()
	rig.right.refresh()
	_locomotion.carry(delta)
	if rig.settle():
		panel.summon(rig.camera.transform)
	pointer.step(delta)
	if not _active:
		return
	_locomotion.steer(delta, pointer.uses_stick)
	if rig.left.pressed(Hand.UPPER):
		_toggle_panel()
	if simulator != null:
		simulator.typing = panel.typing_field() != null


func _process(delta: float) -> void:
	advance(delta)


# A real keyboard types into the panel, where the interface now lives.
func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		panel.viewport.push_input(event)
		get_viewport().set_input_as_handled()


func _begin() -> void:
	_active = true
	rig.visible = true
	rig.start(_player.global_position, _player.view_forward())
	_apply_settings()
	rig.camera.make_current()
	_show_in_headset(simulator == null)
	Settings.override(QUALITY, Settings.QUALITY_LOW)
	_camera_rig.set_active(false)
	_was_first_person = _player.body.first_person
	_player.body.first_person = true
	_player.set_in_vr(true)
	panel.host(_interface)
	panel.summon(rig.camera.transform)
	set_process(true)
	set_process_input(true)
	_show_models()
	entered.emit()


func _end() -> void:
	_active = false
	set_process(false)
	set_process_input(false)
	pointer.rest()
	keyboard.close()
	panel.give_back()
	_show_in_headset(false)
	rig.visible = false
	rig.camera.clear_current(false)
	if simulator != null:
		simulator.stop()
	_hand_back()
	Settings.clear_override(QUALITY)
	exited.emit()


# The world may be coming down around a headset that is still on.
func _hand_back() -> void:
	if is_instance_valid(_player):
		_locomotion.stop()
		_player.set_in_vr(false)
		_player.body.first_person = _was_first_person
	if is_instance_valid(_camera_rig):
		_camera_rig.camera.make_current()
		_camera_rig.set_active(true)


# Picking objects with the mouse cannot work in two eyes at once; it is put back afterwards.
func _show_in_headset(shown: bool) -> void:
	var window := get_viewport()
	if shown == window.use_xr:
		return
	if shown:
		_was_picking = window.physics_object_picking
		window.physics_object_picking = false
	else:
		window.physics_object_picking = _was_picking
	window.use_xr = shown


func _apply_settings() -> void:
	_locomotion.snap_turn = Settings.value("vr_snap_turn")
	var floorless := simulator == null and not _session.has_floor()
	rig.lift = STANDING_EYES if floorless else 0.0
	if Settings.value("vr_seated"):
		rig.lift += SEATED_LIFT


func _toggle_panel() -> void:
	rig.left.buzz()
	if panel.visible:
		keyboard.close()
		panel.set_shown(false)
		return
	panel.summon(rig.camera.transform)
	panel.set_shown(true)


# The real controllers' shapes arrive as a download; plain stand-ins show until they do.
func _show_models() -> void:
	if not await Packs.need([MODEL_PACK]):
		return
	for hand: XRController3D in [rig.left, rig.right]:
		var path: String = MODELS % hand.side
		if ResourceLoader.exists(path):
			hand.show_model(load(path))


func _on_availability_changed(_available: bool) -> void:
	if simulator == null:
		availability_changed.emit(is_available())


func _on_setting_changed(key: String) -> void:
	if _active and key in SETTINGS:
		_apply_settings()


func _on_recentred() -> void:
	if _active:
		rig.unsettle()


func _on_teleported() -> void:
	if _active:
		rig.start(_player.global_position, _player.view_forward())


func _on_text_focused(field: LineEdit) -> void:
	keyboard.open(field, rig.camera.transform)


func _on_world_pointed(origin: Vector3, direction: Vector3) -> void:
	var id: int = _players.pick(origin, direction)
	if id == NOBODY:
		return
	rig.right.buzz()
	player_pointed.emit(id)
