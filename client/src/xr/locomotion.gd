# Moves the player from the controllers: walking where the head looks, turning, jumping, diving.
extends RefCounted

const Hand := preload("res://src/xr/hand.gd")
const Countryball := preload("res://src/character/countryball.gd")
const SNAP_ANGLE := deg_to_rad(30.0)
const SNAP_ON := 0.55
const SNAP_OFF := 0.12
const SMOOTH_TURN := 1.75
const FOLLOW_GAIN := 4.0
const FOLLOW_SLACK := 0.03
const COAST := 0.3
const DIVE := &"dive"

var snap_turn := true

var _rig: XROrigin3D
var _player: Node3D
var _snap_armed := true
var _sprinting := false
var _coasting := 0.0
var _diving := false


func _init(rig: XROrigin3D, player: Node3D) -> void:
	_rig = rig
	_player = player


# Brings the play space along with wherever the player has got to.
func carry(delta: float) -> void:
	_coasting = COAST if _rig.left.stick != Vector2.ZERO else maxf(_coasting - delta, 0.0)
	_rig.follow(_player.global_position, _coasting > 0.0)


# Turns the view and tells the player where to walk. A stick that is busy elsewhere is left alone.
func steer(delta: float, turn_stick_busy: bool) -> void:
	_turn(delta, turn_stick_busy)
	_player.set_view_forward(_rig.gaze())
	var left: XRController3D = _rig.left
	var jump: bool = left.held(Hand.LOWER) or _rig.right.held(Hand.LOWER)
	_player.set_move_override(_walk(left.stick), _is_running(left), jump)
	_dive(_rig.right.held(Hand.UPPER))


# Hands the player back to the keyboard.
func stop() -> void:
	_player.clear_move_override()
	_dive(false)
	_sprinting = false
	_coasting = 0.0
	_snap_armed = true


func _turn(delta: float, busy: bool) -> void:
	var push: float = 0.0 if busy else _rig.right.stick.x
	if not snap_turn:
		if push != 0.0:
			_rig.turn(-push * SMOOTH_TURN * delta)
		return
	if absf(push) < SNAP_OFF:
		_snap_armed = not busy
	elif _snap_armed and absf(push) > SNAP_ON:
		_snap_armed = false
		_rig.turn(-signf(push) * SNAP_ANGLE)


# The stick walks; with the stick at rest the player walks to stay under a head that moved.
func _walk(stick: Vector2) -> Vector2:
	if stick != Vector2.ZERO:
		return stick
	var lead: Vector3 = _rig.head_lead()
	var away := lead.length()
	if away < FOLLOW_SLACK:
		return Vector2.ZERO
	var ahead: Vector3 = _rig.gaze()
	var across := ahead.cross(_rig.global_basis.y)
	var pace := minf(away * FOLLOW_GAIN / Countryball.WALK_SPEED, 1.0) / away
	return Vector2(lead.dot(across), lead.dot(ahead)) * pace


# A click of the stick runs until the stick is let go; grip or trigger runs while held.
func _is_running(left: XRController3D) -> bool:
	if left.stick == Vector2.ZERO:
		_sprinting = false
		return false
	_sprinting = _sprinting or left.pressed(Hand.STICK)
	return _sprinting or left.held(Hand.GRIP) or left.held(Hand.TRIGGER)


func _dive(down: bool) -> void:
	if down == _diving or not InputMap.has_action(DIVE):
		return
	_diving = down
	if down:
		Input.action_press(DIVE)
	else:
		Input.action_release(DIVE)
