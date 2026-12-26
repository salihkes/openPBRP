# The simulated headset worked from the keyboard and mouse; run it with "-- --vr-sim".
extends "res://tests/xr/harness.gd"

const HOLD := 0.4
const SNAP := deg_to_rad(30.0)


func run() -> void:
	at_least = 15
	await settle()
	check.ok(xr.simulator != null, "the --vr-sim argument turns the simulated headset on")
	if xr.simulator == null:
		return
	check.ok(xr.is_available() and root.get_camera_3d() == head(), "and puts it on")
	player.teleport(Vector3.BACK * planet.RADIUS, 0.0)
	await _walks_with_the_keys()
	await _turns_and_looks()
	await _pulls_with_the_mouse()
	await _leaves_the_keys_alone_while_typing()
	xr.leave()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _hold(key: Key, seconds := HOLD) -> void:
	_key(key, true)
	await _wait(seconds)
	_key(key, false)
	await _wait(0.1)


func _key(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)


func _mouse(down: bool) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = down
	Input.parse_input_event(press)
	await _wait(0.1)


func _walks_with_the_keys() -> void:
	await _wait(0.2)
	var start: Vector3 = player.global_position
	await _wait(0.2)
	check.near(player.global_position.distance_to(start), 0.0,
			"with no key down the player stands still", 0.01)
	await _hold(KEY_W)
	var went: Vector3 = player.global_position - start
	check.ok(went.length() > 0.5 and went.normalized().dot(xr.rig.gaze()) > 0.95,
			"W pushes the left stick forward and the player walks where the head looks")
	start = player.global_position
	_key(KEY_SHIFT, true)
	await _hold(KEY_W)
	_key(KEY_SHIFT, false)
	check.ok(player.global_position.distance_to(start) > went.length() * 1.3, "Shift grips to run")
	await _hold(KEY_SPACE, 0.15)
	check.ok(player.global_position.length() - planet.RADIUS > 0.1, "Space is A and jumps")
	await _wait(1.0)


func _turns_and_looks() -> void:
	var up: Vector3 = player.global_position.normalized()
	var gaze: Vector3 = xr.rig.gaze()
	await _hold(KEY_E, 0.1)
	check.near(gaze.signed_angle_to(xr.rig.gaze(), up), -SNAP,
			"E pushes the right stick and snaps the view to the right", 0.01)
	gaze = xr.rig.gaze()
	await _hold(KEY_LEFT)
	check.ok(gaze.signed_angle_to(xr.rig.gaze(), up) > 0.3, "the arrows turn the head itself")
	var at: Vector3 = head().position
	await _hold(KEY_I)
	check.ok(head().position.distance_to(at) > 0.2, "IJKL walk the head about the room")
	await _wait(1.0)
	var under: Vector3 = head().global_position - player.global_position
	check.near(under.slide(up).length(), 0.0, "and the player follows it", 0.1)


func _pulls_with_the_mouse() -> void:
	await _mouse(true)
	check.ok(xr.rig.right.held(Hand.TRIGGER), "the left mouse button pulls the right trigger")
	await _mouse(false)
	check.ok(not xr.rig.right.held(Hand.TRIGGER), "and lets it go")


func _leaves_the_keys_alone_while_typing() -> void:
	interface.chat.grab_focus()
	await _wait(0.1)
	var start: Vector3 = player.global_position
	await _hold(KEY_W)
	check.near(player.global_position.distance_to(start), 0.0,
			"while typing, W does not walk", 0.05)
	check.same(interface.chat.text, "", "a key with no letter in it types nothing")
	var letter := InputEventKey.new()
	letter.keycode = KEY_W
	letter.physical_keycode = KEY_W
	letter.unicode = "w".unicode_at(0)
	letter.pressed = true
	root.push_input(letter)
	check.same(interface.chat.text, "w", "a real keyboard types into the panel")
	interface.chat.release_focus()
