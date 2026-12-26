# The camera rig and the touch controls: looking, zooming, first person and steering by thumb.
extends "res://tests/character/harness.gd"

const ZOOM_STEP := 1.15
const TOGGLE := "toggle_first_person"

var _planet: Node3D
var _player: Node3D
var _rig: Node3D
var _touch: Control


func run() -> void:
	at_least = 25
	_planet = add_planet()
	_player = add_player(_planet)
	_rig = part("camera_rig").new()
	root.add_child(_rig)
	_rig.setup(_player, _planet)
	_rig.set_process(false)
	_looks()
	_zooms()
	await _keeps_clear_of_ground_and_walls()
	_gives_the_mouse_back_to_text_fields()
	await _steers_by_touch()
	_hands_control_back()


func _settle(seconds := 1.0) -> void:
	for i in roundi(seconds / STEP):
		_player.advance(STEP)
		_rig.advance(STEP)


func _eye() -> Vector3:
	return _rig.camera.global_position


func _press(action: String) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	root.push_input(press, true)


func _looks() -> void:
	_player.teleport(Vector3.BACK * _planet.radius, 0.0)
	_settle()
	var north := SurfaceFrame.true_north(Vector3.BACK)
	check.near(_rig.view_yaw(), 0.0, "starts looking the way the player faces", 0.001)
	check.ok(_rig.camera.current, "is the view")
	var behind: float = (_eye() - _player.global_position).dot(north)
	check.ok(behind < -2.5, "sits behind the ball: %.2f m" % behind)
	_rig.look_by(Vector2(100.0, 0.0))
	_settle()
	check.near(_rig.view_yaw(), 0.5, "100 pixels turn half a radian right", 0.001)
	_player.set_move_override(Vector2(0.0, 1.0), false, false)
	_settle()
	_player.clear_move_override()
	var off: float = absf(angle_difference(_player.heading(), 0.5))
	check.ok(off < _player.STEADY_ANGLE + 0.01, "the ball turns to walk where the view points")
	_rig.look_by(Vector2(0.0, -10000.0))
	_settle()
	var upright: float = _rig.camera.global_basis.y.dot(_player.global_position.normalized())
	check.ok(upright > 0.05, "cannot look past straight up")
	_rig.look_by(Vector2(0.0, 320.0))


func _zooms() -> void:
	for i in 40:
		_rig.zoom_by(ZOOM_STEP)
	check.ok(_rig.first_person and _player.body.first_person, "zooming right in is first person")
	_settle()
	var eye: float = _eye().distance_to(_player.global_position)
	check.ok(eye < 0.8, "the camera is in the ball's eyes: %.2f m" % eye)
	_rig.zoom_by(1.0 / ZOOM_STEP)
	check.ok(not _rig.first_person and not _player.body.first_person, "zooming out leaves it")
	_press(TOGGLE)
	check.ok(_rig.first_person, "the toggle key enters first person")
	_press(TOGGLE)
	check.ok(not _rig.first_person, "and leaves it")
	for i in 80:
		_rig.zoom_by(1.0 / ZOOM_STEP)
	_settle(2.0)
	var far: float = _eye().distance_to(_player.global_position)
	check.ok(far > 12.0 and far < 15.0, "zooms out to far: %.1f m" % far)


func _keeps_clear_of_ground_and_walls() -> void:
	var up := Vector3.BACK
	var south := -SurfaceFrame.true_north(up)
	_planet.hill_height = 30.0
	_planet.hill_width = 0.03
	_planet.hill_direction = (up * _planet.radius + south * 14.0).normalized()
	_player.teleport(up * _planet.surface_radius(up), 0.0)
	_settle(2.0)
	var clearance: float = _eye().length() - _planet.surface_radius(_eye().normalized())
	check.ok(clearance > 0.25, "never dips under a hill behind the player: %.2f m" % clearance)
	_planet.hill_height = 0.0
	var behind: Vector3 = (up * _planet.radius + south * 3.0).normalized()
	var wall := add_box(_planet, behind, Vector3(8.0, 8.0, 0.4))
	await settle_physics()
	_settle(2.0)
	var back: float = (_eye() - _player.global_position).dot(south)
	check.ok(back < 2.8 and back > 0.3, "stays this side of a wall behind it: %.2f m" % back)
	wall.queue_free()
	await settle_physics()


func _gives_the_mouse_back_to_text_fields() -> void:
	var field := LineEdit.new()
	root.add_child(field)
	_rig.first_person = true
	_rig.advance(STEP)
	check.ok(_rig.holds_mouse(), "first person holds the mouse")
	field.grab_focus()
	_rig.advance(STEP)
	check.ok(not _rig.holds_mouse() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,
			"a text field gets it back")
	var yaw: float = _rig.view_yaw()
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(200.0, 0.0)
	root.push_input(motion, true)
	_press(TOGGLE)
	check.ok(is_equal_approx(_rig.view_yaw(), yaw) and _rig.first_person,
			"typing neither looks nor toggles")
	field.queue_free()
	_rig.first_person = false


func _finger(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	root.push_input(event, true)


func _steers_by_touch() -> void:
	_touch = part("touch_controls").new()
	root.add_child(_touch)
	_touch.setup(_player)
	_touch.visible = true
	await process_frame
	var thumb := Vector2(140.0, _touch.size.y - 200.0)
	check.ok(_touch.covers(thumb) and not _touch.covers(_touch.size * 0.5),
			"knows where its controls are")
	check.ok(not _touch.covers(Vector2(140.0, _touch.size.y - 30.0)),
			"leaves the toolbar strip at the bottom alone")
	_finger(0, thumb, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = thumb + Vector2(0.0, -90.0)
	root.push_input(drag, true)
	check.ok(_touch.owns_touch(0) and not _touch.owns_touch(1), "the stick keeps its finger")
	_player.teleport(Vector3.BACK * _planet.radius, 0.0)
	var before: Vector3 = _player.global_position
	_settle()
	var north := SurfaceFrame.true_north(Vector3.BACK)
	var walked: float = (_player.global_position - before).dot(north)
	check.ok(walked > 3.0, "pushing the stick up walks forward: %.2f m" % walked)


func _hands_control_back() -> void:
	_finger(1, _touch.button_centre("jump"), true)
	_player.advance(STEP)
	check.same(_player.state_bits() & 1, 0, "the jump button jumps: on the floor")
	_finger(2, _touch.button_centre("dive"), true)
	check.ok(Input.is_action_pressed("dive"), "the dive button dives")
	for index in 3:
		_finger(index, Vector2.ZERO, false)
	_settle(2.0)
	var rested: Vector3 = _player.global_position
	_settle()
	var drifted: float = rested.distance_to(_player.global_position)
	check.ok(not Input.is_action_pressed("dive"), "letting go of dive stops diving")
	check.ok(drifted < 0.01, "letting go of the stick hands control back")
	_touch.queue_free()
