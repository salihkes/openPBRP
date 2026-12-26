# What the runs against a real server share: signing in, entering the world, and real input.
extends RefCounted

const Check := preload("res://tests/support/checks.gd")
const Parts := preload("res://plugins/build/parts.gd")
const InputGuard := preload("res://tests/build/input_guard.gd")
const WORLD := "res://src/world/world.gd"
const CONTROLS := "res://src/core/controls.gd"
const THEME := "res://src/ui/ui_theme.gd"
const OUT := "res://../output/build/"
const PASSWORD := "correct horse battery staple"
const PLUGIN := "build"
const READY_FRAMES := 1200
const SETTLING_FRAMES := 3
const DRAG_STEPS := 8
# Changes of one kind closer together than this sound once; runs wait it out between them.
const SOUND_RUN_SECONDS := 0.4
# The project's own flag images, which no run may add to, remove from or alter.
const REAL_FLAGS := "res://../server/assets/flags"

var tree: SceneTree
var world: Node
var plugin: Node
var check := Check.new()

var _guard := InputGuard.new()
var _flags_at_start := real_flags()


func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree


# The value of --name=value among the arguments after "--", or fallback.
static func argument(name: String, fallback := "") -> String:
	for entry in OS.get_cmdline_user_args():
		if entry.begins_with("--%s=" % name):
			return entry.trim_prefix("--%s=" % name)
	return fallback


# The run presses its own keys and buttons; the real mouse passes through its window, and
# keys typed while the window has the keyboard are dropped.
func stay_out_of_the_way() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	tree.root.add_child(_guard)


# Signs in as name, enters the world and waits for the plugin to have read the parts.
func enter(name: String) -> bool:
	stay_out_of_the_way()
	await tree.process_frame
	load(CONTROLS).install()
	tree.root.theme = load(THEME).make()
	if not await _sign_in(name):
		return false
	world = load(WORLD).new()
	tree.root.add_child(world)
	if not await world.start():
		print("RUN refused: ", world.refusal)
		return false
	for i in READY_FRAMES:
		await tree.process_frame
		plugin = world.find_child(PLUGIN, true, false)
		if plugin != null and plugin.sync.store.revision >= 0:
			return true
	print("RUN the plugin never started")
	return false


# Prints the run's result and quits; a run with fewer checks than at_least fails.
func finish(title: String, at_least: int) -> void:
	print("RUN kept %d real key and pointer events away" % _guard.dropped)
	check.ok(not _flags_at_start.is_empty() and real_flags() == _flags_at_start,
			"the project's flags folder is as it was: %s" % [_flags_at_start])
	check.finish(tree, title, at_least)


# The name and size of every file in the project's flags folder.
static func real_flags() -> Dictionary:
	var sizes := {}
	for name in DirAccess.get_files_at(REAL_FLAGS):
		sizes[name] = FileAccess.get_file_as_bytes(REAL_FLAGS.path_join(name)).size()
	return sizes


func frames(count: int) -> void:
	for i in count:
		await tree.process_frame


func pause() -> void:
	await tree.create_timer(SOUND_RUN_SECONDS).timeout


# Saves what the game shows. A window the desktop has covered is not drawn on its own, so the
# frame is drawn by hand first.
func capture(label: String) -> void:
	await frames(SETTLING_FRAMES)
	RenderingServer.force_draw()
	tree.root.get_texture().get_image().save_png(OUT + label + ".png")
	print("RUN captured ", label)


func key(code: Key, shift := false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.device = InputGuard.OWN_DEVICE
		event.physical_keycode = code
		event.keycode = code
		event.shift_pressed = shift
		event.pressed = pressed
		Input.parse_input_event(event)
		await tree.process_frame


func mouse_button(at: Vector2, pressed: bool, shift := false) -> void:
	var event := InputEventMouseButton.new()
	event.device = InputGuard.OWN_DEVICE
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	event.global_position = at
	event.shift_pressed = shift
	Input.parse_input_event(event)
	await tree.process_frame


func mouse_move(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.device = InputGuard.OWN_DEVICE
	event.position = at
	event.global_position = at
	Input.parse_input_event(event)
	await tree.process_frame


func click(at: Vector2, shift := false) -> void:
	await mouse_move(at)
	await mouse_button(at, true, shift)
	await mouse_button(at, false, shift)
	await frames(SETTLING_FRAMES)


# Clicks the middle of a control of the interface.
func press(control: Control) -> void:
	await click(control.get_global_rect().get_center())


# Presses at one point, moves in steps to another and lets go.
func drag(from: Vector2, to: Vector2, shift := false, steps := DRAG_STEPS) -> void:
	await mouse_move(from)
	await mouse_button(from, true, shift)
	for i in range(1, steps + 1):
		await mouse_move(from.lerp(to, float(i) / steps))
	await mouse_button(to, false, shift)
	await frames(SETTLING_FRAMES)


# Types text into a field as a player would: focus it, write, and leave it.
func type_into(field: LineEdit, text: String) -> void:
	field.grab_focus()
	field.text = text
	field.release_focus()
	await settle()


# Waits until every change asked for has been answered.
func settle() -> void:
	await frames(SETTLING_FRAMES)
	while plugin.editor != null and plugin.editor.changes.is_busy():
		await tree.process_frame
	await frames(SETTLING_FRAMES)


func screen_point(at: Vector3) -> Vector2:
	return tree.root.get_camera_3d().unproject_position(at)


# What two clients compare of a part: its shape and finish as named, its place as sent.
static func described(part: Dictionary) -> Array:
	return [part["shape"], part["material"], Parts.placement(part), Parts.finish(part)]


# The button with this text under a control, or null.
static func button(under: Control, text: String) -> Button:
	for found in under.find_children("*", "Button", true, false):
		if found.text == text:
			return found
	return null


# The button with this tooltip under a control, or null.
static func button_tipped(under: Control, tip: String) -> BaseButton:
	for found in under.find_children("*", "BaseButton", true, false):
		if found.tooltip_text == tip:
			return found
	return null


func _sign_in(name: String) -> bool:
	var net := tree.root.get_node("/root/Net")
	var packs := tree.root.get_node("/root/Packs")
	var reply: Dictionary = await net.api("/api/login", {"name": name, "password": PASSWORD})
	if reply["code"] != 200 or not await packs.prepare() or not await packs.need(packs.required()):
		print("RUN could not sign in: ", reply["code"])
		return false
	return true
