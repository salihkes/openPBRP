# A headset and two controllers faked from the keyboard and mouse, for working with no headset.
extends Node

signal recentred

const Hand := preload("res://src/xr/hand.gd")
const Rig := preload("res://src/xr/rig.gd")
## An XRCamera3D bound to a tracker asks a headset for its lenses; here there is none to ask.
const UNBOUND := &"simulated"
const DEFAULT_POSE := &"default"
const HAND_POSES: Array[StringName] = [DEFAULT_POSE, Hand.AIM_POSE, Hand.GRIP_POSE]
const SIDES := {
	"left": XRPositionalTracker.TRACKER_HAND_LEFT,
	"right": XRPositionalTracker.TRACKER_HAND_RIGHT,
}
const TRACKED := XRPose.XR_TRACKING_CONFIDENCE_HIGH
const STICK_AXES: Array[StringName] = [&"thumbstick_x", &"thumbstick_y"]
## Pulls report how far they are squeezed as well as whether they are.
const PULL_CLICKS := {Hand.TRIGGER_INPUT: &"trigger_click", Hand.GRIP_INPUT: &"grip_click"}
## Each pair of keys pushes one axis: the first toward minus, the second toward plus.
const HEAD_TURN: Array[Key] = [KEY_LEFT, KEY_RIGHT]
const HEAD_NOD: Array[Key] = [KEY_DOWN, KEY_UP]
const HEAD_STEP_ACROSS: Array[Key] = [KEY_J, KEY_L]
const HEAD_STEP_BACK: Array[Key] = [KEY_I, KEY_K]
const LEFT_STICK_ACROSS: Array[Key] = [KEY_A, KEY_D]
const LEFT_STICK_AHEAD: Array[Key] = [KEY_S, KEY_W]
const RIGHT_STICK_ACROSS: Array[Key] = [KEY_Q, KEY_E]
## The keys held for each hand's buttons; the mouse aims the right hand and pulls for it.
const BUTTON_KEYS := {
	"left": {
		Hand.GRIP_INPUT: KEY_SHIFT, Hand.STICK_CLICK_INPUT: KEY_F,
		Hand.LOWER_INPUT: KEY_X, Hand.UPPER_INPUT: KEY_Y,
	},
	"right": {Hand.LOWER_INPUT: KEY_SPACE, Hand.UPPER_INPUT: KEY_C},
}
const MOUSE_PULLS := {
	Hand.TRIGGER_INPUT: MOUSE_BUTTON_LEFT, Hand.GRIP_INPUT: MOUSE_BUTTON_RIGHT,
}
const STANDING_HEAD := Vector3(0.0, 1.62, 0.0)
const HAND_REST := Vector3(0.17, -0.22, -0.32)
const LEFT_LEAN := Vector3(deg_to_rad(-25.0), deg_to_rad(12.0), 0.0)
const LOOK_RATE := 1.5
const STEEPEST := 1.4
const STEP_RATE := 1.0
const WHEEL_SECONDS := 0.15
## The laser crosses the mouse pointer this far out, about where the panel floats.
const AIM_DEPTH := 1.8
const UPRIGHT_LIMIT := 0.99

## Set to pose the head and hands from a script; the keyboard and mouse are then ignored.
var manual := false
## Set while a text field is being typed in, so letters do not also push the sticks.
var typing := false

var _rig: XROrigin3D
var _head: XRPositionalTracker
var _hands := {}
var _at := STANDING_HEAD
var _look := Vector2.ZERO
var _wheel := 0.0
var _wheel_left := 0.0


func _init(rig: XROrigin3D) -> void:
	_rig = rig


# The engine turns processing on as the node becomes ready; it stays off until the headset is on.
func _ready() -> void:
	set_process(_head != null)
	set_process_input(_head != null)


# Puts the fake headset on: the head and hands appear to everything that reads trackers.
func start() -> void:
	_head = XRPositionalTracker.new()
	_head.type = XRServer.TRACKER_HEAD
	_head.name = Rig.HEAD
	XRServer.add_tracker(_head)
	for side: String in SIDES:
		var hand := XRControllerTracker.new()
		hand.type = XRServer.TRACKER_CONTROLLER
		hand.name = side + "_hand"
		hand.hand = SIDES[side]
		XRServer.add_tracker(hand)
		_hands[side] = hand
	_rig.camera.tracker = UNBOUND
	_at = STANDING_HEAD
	_look = Vector2.ZERO
	_pose_from_look()
	set_process(true)
	set_process_input(true)


func stop() -> void:
	set_process(false)
	set_process_input(false)
	if _head == null:
		return
	XRServer.remove_tracker(_head)
	for side: String in _hands:
		XRServer.remove_tracker(_hands[side])
	_head = null
	_hands.clear()
	_rig.camera.tracker = Rig.HEAD


# Poses are given in the play space: metres from its floor's middle, -Z ahead.
func set_head(pose: Transform3D) -> void:
	_head.set_pose(Rig.HEAD_POSE, pose, Vector3.ZERO, Vector3.ZERO, TRACKED)
	_rig.camera.transform = pose


func set_hand(side: String, pose: Transform3D) -> void:
	for name in HAND_POSES:
		_hands[side].set_pose(name, pose, Vector3.ZERO, Vector3.ZERO, TRACKED)


# Points a hand from where it is at a place in the world.
func aim_hand(side: String, at: Vector3) -> void:
	var from: Vector3 = _hands[side].get_pose(DEFAULT_POSE).transform.origin
	var toward := _rig.to_local(at) - from
	var above := Vector3.UP if absf(toward.normalized().y) < UPRIGHT_LIMIT else Vector3.BACK
	set_hand(side, Transform3D(Basis.looking_at(toward, above), from))


func set_stick(side: String, push: Vector2) -> void:
	var hand: XRControllerTracker = _hands[side]
	hand.set_input(Hand.STICK_INPUT, push)
	hand.set_input(STICK_AXES[0], push.x)
	hand.set_input(STICK_AXES[1], push.y)


# button is one of the hand's input names: trigger, grip, stick click, lower or upper.
func set_button(side: String, button: StringName, down: bool) -> void:
	var hand: XRControllerTracker = _hands[side]
	if PULL_CLICKS.has(button):
		hand.set_input(button, 1.0 if down else 0.0)
		hand.set_input(PULL_CLICKS[button], down)
	else:
		hand.set_input(button, down)


# The headset's space is reset, as when its wearer recentres; later poses are in the new space.
func recentre() -> void:
	recentred.emit()


func _input(event: InputEvent) -> void:
	var wheel := event as InputEventMouseButton
	if manual or wheel == null or not wheel.pressed:
		return
	if wheel.button_index == MOUSE_BUTTON_WHEEL_UP or wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_wheel = 1.0 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
		_wheel_left = WHEEL_SECONDS


func _process(delta: float) -> void:
	if manual:
		return
	_wheel_left = maxf(_wheel_left - delta, 0.0)
	if not typing:
		_move_head(delta)
	_pose_from_look()
	_aim_with_mouse()
	_read_buttons()


func _move_head(delta: float) -> void:
	_look.x -= _axis(HEAD_TURN) * LOOK_RATE * delta
	_look.y = clampf(_look.y + _axis(HEAD_NOD) * LOOK_RATE * delta, -STEEPEST, STEEPEST)
	var walk := Vector3(_axis(HEAD_STEP_ACROSS), 0.0, _axis(HEAD_STEP_BACK))
	_at += Basis(Vector3.UP, _look.x) * walk * STEP_RATE * delta


func _pose_from_look() -> void:
	var head := Transform3D(Basis.from_euler(Vector3(_look.y, _look.x, 0.0)), _at)
	set_head(head)
	var body := Transform3D(Basis(Vector3.UP, _look.x), _at)
	set_hand("left", body * Transform3D(Basis.from_euler(LEFT_LEAN), HAND_REST * Vector3(-1, 1, 1)))
	set_hand("right", body * Transform3D(Basis.IDENTITY, HAND_REST))


func _aim_with_mouse() -> void:
	var camera: Camera3D = _rig.camera
	if not camera.is_inside_tree() or not camera.current:
		return
	var mouse := camera.get_viewport().get_mouse_position()
	aim_hand("right", camera.project_position(mouse, AIM_DEPTH))


func _read_buttons() -> void:
	var keys := not typing
	var walk := Vector2(_axis(LEFT_STICK_ACROSS), _axis(LEFT_STICK_AHEAD))
	set_stick("left", walk if keys else Vector2.ZERO)
	var scroll := _wheel if _wheel_left > 0.0 else 0.0
	set_stick("right", Vector2(_axis(RIGHT_STICK_ACROSS) if keys else 0.0, scroll))
	for side: String in BUTTON_KEYS:
		_read_keys(side, BUTTON_KEYS[side], keys)
	for pull: StringName in MOUSE_PULLS:
		set_button("right", pull, Input.is_mouse_button_pressed(MOUSE_PULLS[pull]))


func _read_keys(side: String, keys: Dictionary, listening: bool) -> void:
	for button: StringName in keys:
		set_button(side, button, listening and Input.is_physical_key_pressed(keys[button]))


static func _axis(keys: Array[Key]) -> float:
	var pushed := float(Input.is_physical_key_pressed(keys[1]))
	return pushed - float(Input.is_physical_key_pressed(keys[0]))
