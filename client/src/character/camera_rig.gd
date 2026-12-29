# The player's camera: circles the ball upright on the round ground, or looks out of its eyes.
extends Node3D

signal first_person_changed(active: bool)

const Ground := preload("res://src/character/ground.gd")
const SurfaceFrame := preload("res://src/planet/surface_frame.gd")
const TouchControls := preload("res://src/character/touch_controls.gd")
const LOOK_SPEED := 0.005
const STICK_SPEED := 2.6
const STICK_DEADZONE := 0.25
const STEEPEST := 1.5
const NEAREST := 1.0
const FARTHEST := 14.0
const STARTING_DISTANCE := 3.2
const ZOOM_STEP := 1.15
const ZOOM_RATE := 12.0
const PIVOT_HEIGHT := 0.95
const EYE_HEIGHT := 0.62
const STARTING_PITCH := -0.22
const WALL_GAP := 0.25
const GROUND_GAP := 0.3
const CLOSEST := 0.4
const SIGHT_STEPS := 6
const NEAR_PLANE := 0.08
const FAR_PLANE := 6000.0
const PINCH_FINGERS := 2
const FIRST_PAD := 0
const AFTER_PLAYER := 10
const SLACK := 0.001
const TINY := 1e-6

var camera := Camera3D.new()
var first_person := false: set = set_first_person

var _player: Node3D
var _ground: RefCounted
var _look := Vector3.FORWARD
var _up := Vector3.UP
var _pitch := STARTING_PITCH
var _distance := STARTING_DISTANCE
var _shown_distance := STARTING_DISTANCE
var _dragging := false
var _captured := false
var _wants_capture := false
var _lock_seen := false
var _touches := {}


func _init() -> void:
	camera.near = NEAR_PLANE
	camera.far = FAR_PLANE
	add_child(camera)
	process_priority = AFTER_PLAYER


# Starts following player on planet and becomes the view.
func setup(player: Node3D, planet: Node3D) -> void:
	_player = player
	_ground = Ground.new(planet)
	player.teleported.connect(_face_with_player)
	_face_with_player()
	camera.make_current()


# The way the camera looks along the ground: radians clockwise from north.
func view_yaw() -> float:
	return SurfaceFrame.true_heading(_up, _look)


# Stops or resumes following and steering, for when another camera takes over.
func set_active(active: bool) -> void:
	set_process(active)
	set_process_unhandled_input(active)
	if not active:
		_dragging = false
		_touches.clear()
		_release_mouse()


func set_first_person(active: bool) -> void:
	if active == first_person:
		return
	first_person = active
	_wants_capture = active
	if active:
		_capture_mouse()
	elif not _dragging:
		_release_mouse()
	if _player != null:
		_player.body.first_person = active
	first_person_changed.emit(active)


# Turns the view by a drag measured in screen pixels.
func look_by(pixels: Vector2) -> void:
	var turn: Vector2 = pixels * LOOK_SPEED * Settings.value("mouse_sensitivity")
	_look = _look.rotated(_up, -turn.x)
	_pitch = clampf(_pitch - turn.y, -STEEPEST, STEEPEST)


# Above 1 moves the camera closer; past the nearest it becomes first person.
func zoom_by(factor: float) -> void:
	if first_person:
		if factor < 1.0:
			_distance = NEAREST
			set_first_person(false)
		return
	if factor > 1.0 and _distance <= NEAREST + SLACK:
		set_first_person(true)
		return
	_distance = clampf(_distance / factor, NEAREST, FARTHEST)


func holds_mouse() -> bool:
	return _captured


# One step of following the player; _process calls it every frame.
func advance(delta: float) -> void:
	if _player == null:
		return
	var up := SurfaceFrame.up(Vector3.ZERO, _player.global_position)
	_look = SurfaceFrame.carry(_look, _up, up)
	_up = up
	_look_with_stick(delta)
	_keep_mouse()
	_player.set_view_forward(_look)
	_shown_distance = lerpf(_shown_distance, _distance, 1.0 - exp(-ZOOM_RATE * delta))
	camera.global_transform = _view()


func _process(delta: float) -> void:
	advance(delta)


func _unhandled_input(event: InputEvent) -> void:
	if _player == null or _player.is_typing():
		return
	if event.is_action_pressed("toggle_first_person"):
		set_first_person(not first_person)
	elif event is InputEventMouseButton:
		_on_mouse_button(event)
	elif event is InputEventMouseMotion and (_dragging or _captured):
		look_by(event.relative)
	elif event is InputEventMagnifyGesture:
		zoom_by(event.factor)
	elif event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_touch_drag(event)
	elif event.is_action_pressed("ui_cancel"):
		_wants_capture = false


func _on_mouse_button(event: InputEventMouseButton) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	match event.button_index:
		MOUSE_BUTTON_RIGHT:
			_drag(event.pressed)
		MOUSE_BUTTON_LEFT:
			_click(event.pressed)
		MOUSE_BUTTON_WHEEL_UP:
			zoom_by(ZOOM_STEP if event.pressed else 1.0)
		MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / ZOOM_STEP if event.pressed else 1.0)


func _drag(pressed: bool) -> void:
	_dragging = pressed
	if pressed:
		_capture_mouse()
	elif not first_person:
		_release_mouse()


func _click(pressed: bool) -> void:
	if first_person and pressed:
		_wants_capture = true
		_capture_mouse()


func _on_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_touches[event.index] = event.position
	else:
		_touches.erase(event.index)


# One finger on the right of the screen looks around; two fingers pinch to zoom.
func _on_touch_drag(event: InputEventScreenDrag) -> void:
	if not _touches.has(event.index) or _is_claimed(event.index):
		return
	var before: Vector2 = _touches[event.index]
	_touches[event.index] = event.position
	var free := _touches.keys().filter(func(index): return not _is_claimed(index))
	if free.size() >= PINCH_FINGERS:
		var other: Vector2 = _touches[free[0] if free[0] != event.index else free[1]]
		zoom_by(event.position.distance_to(other) / maxf(before.distance_to(other), 1.0))
	elif before.x > get_viewport().get_visible_rect().size.x * 0.5:
		look_by(event.relative)


# Fingers already steering the on-screen controls do not also turn the camera.
func _is_claimed(index: int) -> bool:
	for controls in get_tree().get_nodes_in_group(TouchControls.GROUP):
		if controls.owns_touch(index):
			return true
	return false


func _look_with_stick(delta: float) -> void:
	var stick := Vector2(
		Input.get_joy_axis(FIRST_PAD, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(FIRST_PAD, JOY_AXIS_RIGHT_Y)
	)
	if stick.length() < STICK_DEADZONE or _player.is_typing():
		return
	_look = _look.rotated(_up, -stick.x * STICK_SPEED * delta)
	_pitch = clampf(_pitch - stick.y * STICK_SPEED * delta, -STEEPEST, STEEPEST)


# First person holds the mouse until Escape or typing; a text field always gets it back.
func _keep_mouse() -> void:
	var locked := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _captured and _lock_seen and not locked:
		_captured = false
		_wants_capture = false
	_lock_seen = _captured and (locked or _lock_seen)
	if _player.is_typing():
		_dragging = false
		_release_mouse()
	elif first_person and not _wants_capture and not _dragging:
		_release_mouse()


# Browsers only grant this from inside a key or button press.
func _capture_mouse() -> void:
	if not _captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_captured = true


func _release_mouse() -> void:
	if _captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_captured = false
		_lock_seen = false


func _face_with_player() -> void:
	_up = SurfaceFrame.up(Vector3.ZERO, _player.global_position)
	_look = _player.view_forward()


func _view() -> Transform3D:
	var gaze := (_look * cos(_pitch) + _up * sin(_pitch)).normalized()
	var feet: Vector3 = _player.global_position
	if first_person:
		return _looking(feet + _up * EYE_HEIGHT, gaze)
	var roof: float = _ground.roof(_up, feet.length() + EYE_HEIGHT)
	var pivot := feet + _up * minf(PIVOT_HEIGHT, roof - feet.length() - GROUND_GAP)
	var boom := pivot - gaze * _shown_distance
	var clear: float = _ground.clear_distance(pivot, boom, SIGHT_STEPS, GROUND_GAP)
	if clear < _shown_distance - SLACK:
		var is_in_passage: bool = _ground.is_hollow((pivot - gaze * clear).normalized())
		clear = maxf(clear - WALL_GAP, 0.0 if is_in_passage else CLOSEST)
	var eye := pivot - gaze * minf(clear, _shown_distance)
	return _looking(_in_the_open(eye), gaze)


# The camera's place, moved out of the ground below it and the rock above it.
func _in_the_open(eye: Vector3) -> Vector3:
	var up := eye.normalized()
	var height := eye.length()
	var lowest: float = _ground.terrain(up, height) + GROUND_GAP
	var highest := maxf(lowest, _ground.roof(up, height) - GROUND_GAP)
	return eye if height >= lowest and height <= highest else up * clampf(height, lowest, highest)


# Level with the horizon where the camera stands, not where the player does.
func _looking(eye: Vector3, gaze: Vector3) -> Transform3D:
	var right := gaze.cross(SurfaceFrame.up(Vector3.ZERO, eye))
	if right.length_squared() < TINY:
		right = _look.cross(_up)
	right = right.normalized()
	return Transform3D(Basis(right, right.cross(gaze), -gaze), eye)
