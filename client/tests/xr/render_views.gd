# Renders what the simulated headset sees into output/xr, to be looked at.
extends "res://tests/xr/harness.gd"

const WindowWake := preload("res://tests/support/window.gd")
const SurfaceFrame := preload("res://src/planet/surface_frame.gd")
const Ground := preload("res://tests/xr/stand_in_ground.gd")
const OUTPUT := "res://../output/xr/"
const HEAD_HEIGHT := 1.6
const LEFT_HAND := Transform3D(Basis(Vector3.RIGHT, -0.3), Vector3(-0.2, -0.3, -0.45))
const RIGHT_HAND := Transform3D(Basis.IDENTITY, Vector3(0.2, -0.3, -0.45))
const LOOKS := [{"flag": "uk", "mood": "happy"}, {"shape": "cube"}, {"mood": "angry"}]
const FIRST_GUEST := 10
const FRAMES := 12

var _sim: Node
var _sun := DirectionalLight3D.new()


func run() -> void:
	begin()
	await stand(Vector3.BACK, 0.0)
	await _show_the_panel()
	await _show_the_keyboard()
	await _show_the_stand_ins()
	await stand(Vector3.UP, 0.0)
	look(-0.1)
	await save("pole")
	xr.leave()
	await save("after_leaving")


# Dresses the stand-in world and puts the faked headset on, with the engine running frames.
func begin() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	WindowWake.stay_awake(self)
	Ground.add_to(root, planet.RADIUS)
	root.add_child(_sun)
	xr.simulate(true)
	xr.simulator.manual = true
	xr.enter()
	_sim = xr.simulator


# Stands the player somewhere with company ahead and the sun over a shoulder.
func stand(up: Vector3, yaw: float) -> void:
	player.teleport(up * planet.surface_radius(up), yaw)
	var feet: Vector3 = player.global_position
	var ahead: Vector3 = SurfaceFrame.true_forward(up, yaw)
	var across := ahead.cross(up)
	_sun.look_at_from_position(feet + up * 6.0 + across * 4.0 - ahead * 3.0, feet, up)
	for i in LOOKS.size():
		var at := feet + ahead * (5.0 + i) + across * (i - 1) * 2.2
		_invite(FIRST_GUEST + i, LOOKS[i], at.normalized() * planet.RADIUS, yaw + PI)
	look(0.0)
	await _wait()


func look(pitch: float) -> void:
	var pose := Transform3D(Basis(Vector3.RIGHT, pitch), Vector3(0.0, HEAD_HEIGHT, 0.0))
	_sim.set_head(pose)
	_sim.set_hand("left", pose * LEFT_HAND)
	_sim.set_hand("right", pose * RIGHT_HAND)


# Saves what the window shows.
func save(title: String) -> void:
	await _wait()
	await RenderingServer.frame_post_draw
	_write(root.get_texture().get_image(), title)


# Saves a floating screen's own picture, at its full size.
func save_screen(screen: Node3D, title: String) -> void:
	await _wait()
	await RenderingServer.frame_post_draw
	_write(screen.viewport.get_texture().get_image(), title)


func aim(screen: Node3D, control: Control) -> void:
	_sim.aim_hand("right", screen.point_of(control.get_global_rect().get_center()))
	await _wait(4)


func pull(down: bool) -> void:
	_sim.set_button("right", Hand.TRIGGER_INPUT, down)
	await _wait(3)


# Presses keys of the floating keyboard one after another, by what is written on them.
func strike(captions: Array) -> void:
	for caption: String in captions:
		await aim(xr.keyboard, key_marked(xr.keyboard, caption))
		await pull(true)
		await pull(false)


func _write(picture: Image, title: String) -> void:
	var file := ProjectSettings.globalize_path(OUTPUT + title + ".png")
	check.same(picture.save_png(file), OK, "saving " + title)


func _wait(frames := FRAMES) -> void:
	for i in frames:
		await process_frame


func _invite(id: int, guest_look: Dictionary, at: Vector3, yaw: float) -> void:
	game.player_left.emit(id)
	game.player_joined.emit({"id": id, "name": "Guest%d" % (id - FIRST_GUEST), "role": "player",
			"look": guest_look, "p": at, "yaw": yaw, "s": 1})


func _show_the_panel() -> void:
	var up: Vector3 = player.global_position.normalized()
	await aim(xr.panel, interface.button)
	await save("panel_laser_on_button")
	await pull(true)
	await save("panel_button_pressed")
	await pull(false)
	_sim.aim_hand("right", players.node_for(FIRST_GUEST + 1).global_position + up * 0.5)
	await save("laser_on_a_player")


func _show_the_keyboard() -> void:
	var shift := key_word(TURKISH, Layouts.SHIFT)
	await aim(xr.panel, interface.chat)
	await pull(true)
	await pull(false)
	look(-0.45)
	await strike([key_word(ENGLISH, Layouts.SHIFT), "H", "e", "l", "l"])
	await aim(xr.keyboard, key_marked(xr.keyboard, "o"))
	await save("keyboard_english")
	await save_screen(xr.keyboard, "screen_keyboard_english")
	await save_screen(xr.panel, "screen_panel")
	await pull(true)
	await save("keyboard_key_pressed")
	await pull(false)
	await strike([key_word(ENGLISH, Layouts.ENTER), layout_offer(TURKISH), "ı", "ş", "ı", "ğ"])
	await aim(xr.keyboard, key_marked(xr.keyboard, "ü"))
	await save("keyboard_turkish")
	await save_screen(xr.keyboard, "screen_keyboard_turkish")
	await strike([shift])
	await save("keyboard_turkish_capitals")
	await strike([shift, key_word(TURKISH, Layouts.SYMBOLS)])
	await save("keyboard_symbols")
	await strike([key_word(TURKISH, Layouts.LETTERS), layout_offer(ENGLISH)])
	await strike([key_word(ENGLISH, Layouts.HIDE)])
	look(0.0)


func _show_the_stand_ins() -> void:
	look(-0.5)
	await save("controllers_modelled")
	_show_models(false)
	await save("controllers_stand_ins")
	_show_models(true)
	look(0.0)


func _show_models(shown: bool) -> void:
	for hand: XRController3D in [xr.rig.left, xr.rig.right]:
		hand.grip.get_node(Hand.MODEL_NAME).visible = shown
		hand.get_node(Hand.STAND_IN_NAME).visible = not shown
