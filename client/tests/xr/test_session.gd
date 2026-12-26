# Putting the headset on and taking it off: what it takes over and what it gives back.
extends "res://tests/xr/harness.gd"

const KeyListener := preload("res://tests/xr/key_listener.gd")
const QUALITY := "quality"
const FORWARD := Vector2(0.0, 1.0)
const WALK := &"move_forward"
const DIVE := &"dive"
const HEAD_HEIGHT := 1.6
const SPARE_KEY := KEY_F9

var _entered := [0]
var _exited := [0]
var _failures := []
var _availability := []


func run() -> void:
	at_least = 56
	xr.entered.connect(func(): _entered[0] += 1)
	xr.exited.connect(func(): _exited[0] += 1)
	xr.failed.connect(func(message): _failures.append(message))
	xr.availability_changed.connect(func(available): _availability.append(available))
	await _refuses_without_a_headset()
	_takes_keys_only_in_the_headset()
	await _enters_and_leaves_cleanly()
	_drives_the_player()
	await _leaves_from_a_button_on_the_panel()
	await _survives_being_freed()


func _refuses_without_a_headset() -> void:
	check.ok(not xr.is_available(), "no headset means VR is not on offer")
	xr.enter()
	check.ok(_failures.size() == 1 and _entered[0] == 0, "entering then fails in plain words")
	xr.simulate(true)
	check.ok(xr.is_available(), "a simulated headset puts it on offer")
	check.same(_availability, [true], "and says so")
	await settle()
	check.ok(not xr.simulator.is_processing(), "the simulated headset idles until it is put on")


func _press_spare_key() -> void:
	var press := InputEventKey.new()
	press.keycode = SPARE_KEY
	press.physical_keycode = SPARE_KEY
	press.pressed = true
	root.push_input(press)


func _takes_keys_only_in_the_headset() -> void:
	var listener: Node = KeyListener.new()
	root.add_child(listener)
	_press_spare_key()
	check.same(listener.heard, 1, "out of VR a key press is left for the game to hear")
	enter_simulated()
	_press_spare_key()
	check.same(listener.heard, 1, "in VR it goes to the panel instead")
	xr.leave()
	player.set_process(true)
	_press_spare_key()
	check.same(listener.heard, 2, "and after leaving the game hears keys again")
	listener.free()


func _nodes() -> int:
	return root.find_children("*", "", true, false).size()


func _walks_from_the_keyboard() -> bool:
	var start: Vector3 = player.global_position
	Input.action_press(WALK)
	for i in 30:
		player.advance(STEP)
	Input.action_release(WALK)
	for i in 30:
		player.advance(STEP)
	return player.global_position.distance_to(start) > 0.5


func _is_in_vr() -> bool:
	return player.state_bits() & game.IN_VR != 0


func _enters_and_leaves_cleanly() -> void:
	var nodes := [0, 0]
	var orphans := [0.0, 0.0]
	xr.simulator.manual = true
	for visit in 2:
		await _visits()
		nodes[visit] = _nodes()
		orphans[visit] = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	check.same(nodes[1], nodes[0], "a second visit leaves no nodes behind")
	check.same(orphans[1], orphans[0], "in the tree or out of it")


func _visits() -> void:
	var saved: int = settings.value(QUALITY)
	var visits := [_entered[0], _exited[0]]
	xr.enter()
	await settle()
	check.same(_entered[0], visits[0] + 1, "entered is signalled")
	check.same(settings.value(QUALITY), settings.QUALITY_LOW, "quality drops to low in the headset")
	check.same(root.get_camera_3d(), head(), "the headset's camera is the view")
	check.ok(not camera_rig.is_processing(), "the flat camera stops steering")
	check.ok(player.body.first_person and _is_in_vr(), "the player is in first person and in VR")
	check.ok(XRServer.get_tracker(&"left_hand") != null, "the controllers are tracked")
	xr.leave()
	await settle()
	check.same(_exited[0], visits[1] + 1, "exited is signalled")
	_is_given_back(saved)


func _is_given_back(saved: int) -> void:
	check.same(settings.value(QUALITY), saved, "quality returns to what was saved")
	check.same(root.get_camera_3d(), camera_rig.camera, "the flat camera is the view again")
	check.ok(camera_rig.is_processing(), "and steers again")
	check.ok(not player.body.first_person and not _is_in_vr(),
			"the player is out of first person and out of VR")
	check.ok(_walks_from_the_keyboard(), "and back on the keyboard")
	check.ok(not root.use_xr, "the window is not drawn for a headset")
	check.ok(XRServer.get_trackers(XRServer.TRACKER_ANY).is_empty(), "no trackers are left")
	check.ok(not xr.rig.is_visible_in_tree(), "the headset's hands and screens are hidden")


func _altitude() -> float:
	return player.global_position.length() - planet.RADIUS


func _is_running() -> bool:
	return player.state_bits() & game.RUNNING != 0


func _drives_the_player() -> void:
	var sim := enter_simulated()
	place(Vector3.BACK, 0.0)
	sim.set_head(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0.0, HEAD_HEIGHT, 0.0)))
	step(10)
	_walks_and_runs(sim)
	for hand: String in ["right", "left"]:
		sim.set_button(hand, Hand.LOWER_INPUT, true)
		step(6)
		check.ok(_altitude() > 0.2, "the lower button of the %s hand jumps" % hand)
		sim.set_button(hand, Hand.LOWER_INPUT, false)
		step(90)
	sim.set_button("right", Hand.UPPER_INPUT, true)
	step()
	check.ok(Input.is_action_pressed(DIVE), "B holds the dive action")
	sim.set_button("right", Hand.UPPER_INPUT, false)
	step()
	check.ok(not Input.is_action_pressed(DIVE), "and lets it go")
	xr.leave()


func _walks_and_runs(sim: Node) -> void:
	var start: Vector3 = player.global_position
	sim.set_stick("left", FORWARD)
	step(60)
	var went: Vector3 = (player.global_position - start).normalized()
	check.ok(went.dot(Vector3.RIGHT) > 0.99, "the stick walks where the head looks, here east")
	check.ok(not _is_running(), "at a walk")
	tap("left", Hand.STICK_CLICK_INPUT)
	step(9)
	check.ok(_is_running(), "a click of the stick runs")
	sim.set_stick("left", Vector2.ZERO)
	step(30)
	sim.set_stick("left", FORWARD)
	step(10)
	check.ok(not _is_running(), "until the stick is let go")
	sim.set_button("left", Hand.GRIP_INPUT, true)
	step(10)
	check.ok(_is_running(), "and the grip runs while held")
	sim.set_button("left", Hand.GRIP_INPUT, false)
	sim.set_stick("left", Vector2.ZERO)
	step(30)


func _leaves_from_a_button_on_the_panel() -> void:
	var home := interface.get_parent()
	var exits: int = _exited[0]
	interface.button.pressed.connect(xr.leave)
	var sim := enter_simulated()
	place(Vector3.BACK, 0.0)
	await settle()
	sim.set_stick("left", FORWARD)
	click(xr.panel, interface.button)
	interface.button.pressed.disconnect(xr.leave)
	check.same(_exited[0], exits + 1, "a button on the panel can take the headset off")
	check.same(interface.get_parent(), home, "which gives the interface back")
	for i in 60:
		player.advance(STEP)
	var rest: Vector3 = player.global_position
	for i in 30:
		player.advance(STEP)
	check.near(player.global_position.distance_to(rest), 0.0,
			"and leaves the player standing, off the stick", 1e-3)


func _survives_being_freed() -> void:
	var home := interface.get_parent()
	var saved: int = settings.value(QUALITY)
	xr.enter()
	await settle()
	xr.free()
	check.same(interface.get_parent(), home,
			"freeing the headset mid-visit gives the interface back")
	check.same(settings.value(QUALITY), saved, "and the quality setting")
	check.ok(XRServer.get_trackers(XRServer.TRACKER_ANY).is_empty(), "and leaves no trackers")
	check.same(root.get_camera_3d(), camera_rig.camera, "with the flat camera as the view")
