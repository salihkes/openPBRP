# The pointing hand's laser: works the floating screens, carries them, and points into the world.
extends Node3D

signal clicked
signal world_pointed(origin: Vector3, direction: Vector3)

const Hand := preload("res://src/xr/hand.gd")
const IDLE_LENGTH := 2.5
const BEAM_WIDTH := 0.004
const CURSOR_RADIUS := 0.011
const CURSOR_GAP := 0.006
const BEAM_COLOUR := Color(0.65, 0.88, 1.0, 0.55)
const CURSOR_COLOUR := Color(1.0, 1.0, 1.0, 0.95)
const SCROLL_RATE := 9.0
const SCROLL_DEADZONE := 0.25
const CARRY_SPEED := 1.0
const NEAREST_CARRY := 0.35
const FARTHEST_CARRY := 4.0
const CURSOR_NAME := "Cursor"

## True while the hand's stick is scrolling or carrying a screen, so it must not also turn.
var uses_stick := false

var _hand: XRController3D
var _head: Node3D
var _screens: Array[Node3D] = []
var _aimed: Node3D
var _pressed: Node3D
var _carried: Node3D
var _carry_distance := 0.0
var _scrolled := 0.0
var _beam := MeshInstance3D.new()
var _cursor := MeshInstance3D.new()


func _init() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(BEAM_WIDTH, BEAM_WIDTH, 1.0)
	_beam.mesh = box
	_beam.material_override = _paint(BEAM_COLOUR)
	var ball := SphereMesh.new()
	ball.radius = CURSOR_RADIUS
	ball.height = CURSOR_RADIUS * 2.0
	_cursor.mesh = ball
	_cursor.material_override = _paint(CURSOR_COLOUR)
	_cursor.name = CURSOR_NAME
	for part: MeshInstance3D in [_beam, _cursor]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)


# The laser leaves hand, its parent; head is where carried screens turn to face.
func setup(hand: XRController3D, head: Node3D, screens: Array[Node3D]) -> void:
	_hand = hand
	_head = head
	_screens = screens


# Call once a frame after the hand has been refreshed.
func step(delta: float) -> void:
	visible = _hand.get_has_tracking_data()
	uses_stick = false
	if not visible:
		rest()
		return
	var origin := _hand.global_position
	var direction := -_hand.global_basis.z
	if _carried != null:
		_carry(origin, direction, delta)
		return
	var reach := _aim(origin, direction, delta)
	var solid: bool = _aimed != null and _aimed.is_solid()
	_draw(reach if solid else IDLE_LENGTH, solid)
	_work_trigger(origin, direction, solid)
	if _aimed == null:
		return
	if solid:
		_scroll(delta)
	if _hand.pressed(Hand.GRIP):
		_pick_up(reach)


# Lets go of everything, as when the hand is lost or the headset comes off.
func rest() -> void:
	if _aimed != null:
		_aimed.leave()
	_aimed = null
	_pressed = null
	_carried = null


# Finds the nearest screen under the ray and moves its mouse there; returns metres to it.
func _aim(origin: Vector3, direction: Vector3, delta: float) -> float:
	var found: Node3D = null
	var nearest := INF
	for screen in _screens:
		var distance: float = screen.meet(origin, direction) if screen.visible else -1.0
		if distance >= 0.0 and distance < nearest:
			nearest = distance
			found = screen
	if _aimed != null and _aimed != found:
		_aimed.leave()
		_pressed = null
	_aimed = found
	if found != null:
		found.hover(delta)
	return nearest


func _work_trigger(origin: Vector3, direction: Vector3, solid: bool) -> void:
	if _hand.released(Hand.TRIGGER) and _pressed != null:
		_pressed.release()
		_pressed = null
	if not _hand.pressed(Hand.TRIGGER):
		return
	if not solid:
		world_pointed.emit(origin, direction)
		return
	_aimed.press()
	_pressed = _aimed
	clicked.emit()


func _scroll(delta: float) -> void:
	var push: Vector2 = _hand.stick
	if absf(push.y) < SCROLL_DEADZONE or absf(push.y) < absf(push.x):
		_scrolled = 0.0
		return
	uses_stick = true
	_scrolled += absf(push.y) * SCROLL_RATE * delta
	while _scrolled >= 1.0:
		_scrolled -= 1.0
		_aimed.scroll(push.y > 0.0)


func _pick_up(distance: float) -> void:
	_aimed.leave()
	_pressed = null
	_carried = _aimed
	_carry_distance = distance


# Grip holds a screen at the end of the laser; the stick draws it nearer or pushes it away.
func _carry(origin: Vector3, direction: Vector3, delta: float) -> void:
	if not _hand.held(Hand.GRIP) or not _carried.visible:
		_carried = null
		return
	uses_stick = true
	var reach: float = _carry_distance + _hand.stick.y * CARRY_SPEED * delta
	_carry_distance = clampf(reach, NEAREST_CARRY, FARTHEST_CARRY)
	var room: Node3D = _carried.get_parent_node_3d()
	_carried.face(room.to_local(origin + direction * _carry_distance), _head.position)
	_draw(_carry_distance, true)


func _draw(length: float, with_cursor: bool) -> void:
	_beam.scale.z = length
	_beam.position.z = -length * 0.5
	_cursor.visible = with_cursor
	_cursor.position.z = CURSOR_GAP - length


static func _paint(colour: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = colour
	return paint
