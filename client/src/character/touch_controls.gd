# On-screen stick and buttons for touch screens, steering the player as a gamepad would.
extends Control

const Services := preload("res://src/core/services.gd")
const GROUP := Services.SCREEN_CONTROLS
const STICK_RADIUS := 90.0
const KNOB_RADIUS := 34.0
const STICK_DEADZONE := 0.14
const STICK_ZONE := Vector2(0.42, 0.45)
const BUTTON_RADIUS := 44.0
const BUTTON_GAP := 14.0
const EDGE := 28.0
const LABEL_SIZE := 18
const LABEL_DROP := 0.35
const STICK_POINTS := 48
const BUTTON_POINTS := 32
const LINE_WIDTH := 3.0
const RING := Color(1.0, 1.0, 1.0, 0.3)
const KNOB := Color(1.0, 1.0, 1.0, 0.45)
const BUTTON := Color(0.0, 0.0, 0.0, 0.3)
const BUTTON_HELD := Color(1.0, 1.0, 1.0, 0.4)
const LABEL := Color(1.0, 1.0, 1.0, 0.9)
const NO_FINGER := -1
const JUMP := "jump"
const RUN := "run"
const DIVE := "dive"
const LABELS := {JUMP: "Jump", RUN: "Run", DIVE: "Dive"}

## Pixels kept clear at the bottom of the screen for the toolbar.
@export var bottom_inset := 110.0

var _player: Node3D
var _stick_finger := NO_FINGER
var _stick_centre := Vector2.ZERO
var _stick := Vector2.ZERO
var _held := {}
var _diving := false


func _ready() -> void:
	add_to_group(GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = DisplayServer.is_touchscreen_available()
	resized.connect(queue_redraw)
	visibility_changed.connect(_let_go)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_let_go()


func setup(player: Node3D) -> void:
	_player = player


# True while that finger is on the stick or a button, so nothing else should follow it.
func owns_touch(index: int) -> bool:
	return index == _stick_finger or _held.values().has(index)


# True where a touch would land on a button or start the stick, so it is not a tap on the world.
func covers(at: Vector2) -> bool:
	if not is_visible_in_tree():
		return false
	for action: String in LABELS:
		if at.distance_to(button_centre(action)) <= BUTTON_RADIUS:
			return true
	return _starts_stick(at)


# Touches the interface took never arrive here, so its toolbar and panels keep working.
func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _player == null:
		return
	var claimed := false
	if event is InputEventScreenTouch:
		claimed = _press(event.index, event.position) if event.pressed else _release(event.index)
	elif event is InputEventScreenDrag and event.index == _stick_finger:
		_stick = ((event.position - _stick_centre) / STICK_RADIUS).limit_length(1.0)
		claimed = true
	if claimed:
		_steer()
		get_viewport().set_input_as_handled()


func _draw() -> void:
	var centre := _stick_centre if _stick_finger != NO_FINGER else _stick_home()
	draw_arc(centre, STICK_RADIUS, 0.0, TAU, STICK_POINTS, RING, LINE_WIDTH, true)
	draw_circle(centre + _stick * STICK_RADIUS, KNOB_RADIUS, KNOB)
	var font := ThemeDB.fallback_font
	for action: String in LABELS:
		var at := button_centre(action)
		var text: String = LABELS[action]
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x
		var corner := at + Vector2(-wide * 0.5, LABEL_SIZE * LABEL_DROP)
		draw_circle(at, BUTTON_RADIUS, BUTTON_HELD if _held.has(action) else BUTTON)
		draw_arc(at, BUTTON_RADIUS, 0.0, TAU, BUTTON_POINTS, RING, LINE_WIDTH, true)
		draw_string(font, corner, text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, LABEL)


func _press(index: int, at: Vector2) -> bool:
	for action: String in LABELS:
		if at.distance_to(button_centre(action)) <= BUTTON_RADIUS and not _held.has(action):
			_held[action] = index
			return true
	if _stick_finger != NO_FINGER or not _starts_stick(at):
		return false
	_stick_finger = index
	_stick_centre = at
	_stick = Vector2.ZERO
	return true


# The stick answers in the lower left of the screen, above the toolbar.
func _starts_stick(at: Vector2) -> bool:
	var low := at.y > size.y * STICK_ZONE.y and at.y < size.y - bottom_inset
	return low and at.x < size.x * STICK_ZONE.x


func _release(index: int) -> bool:
	if index == _stick_finger:
		_stick_finger = NO_FINGER
		_stick = Vector2.ZERO
		return true
	var action: Variant = _held.find_key(index)
	_held.erase(action)
	return action != null


func _steer() -> void:
	var move := Vector2(_stick.x, -_stick.y) if _stick.length() > STICK_DEADZONE else Vector2.ZERO
	if _stick_finger == NO_FINGER and _held.is_empty():
		_player.clear_move_override()
	else:
		_player.set_move_override(move, _held.has(RUN), _held.has(JUMP))
	_dive(_held.has(DIVE))
	queue_redraw()


func _dive(held: bool) -> void:
	if held == _diving:
		return
	_diving = held
	if held:
		Input.action_press(DIVE)
	else:
		Input.action_release(DIVE)


func _let_go() -> void:
	if _stick_finger == NO_FINGER and _held.is_empty():
		return
	_stick_finger = NO_FINGER
	_stick = Vector2.ZERO
	_held.clear()
	if _player != null:
		_steer()


func _stick_home() -> Vector2:
	return Vector2(EDGE + STICK_RADIUS, size.y - bottom_inset - STICK_RADIUS)


# Where a button is drawn, in this control's own pixels.
func button_centre(action: String) -> Vector2:
	var corner := Vector2(size.x - EDGE - BUTTON_RADIUS, size.y - bottom_inset - BUTTON_RADIUS)
	var stride := BUTTON_RADIUS * 2.0 + BUTTON_GAP
	match action:
		RUN:
			return corner - Vector2(0.0, stride)
		DIVE:
			return corner - Vector2(stride, 0.0)
	return corner
