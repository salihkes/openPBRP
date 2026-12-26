# What every interface test shares: a prepared game, a screen to try, and key and mouse events.
extends SceneTree

const Fixtures := preload("res://tests/ui/fixtures.gd")
const Checks := preload("res://tests/support/checks.gd")

var checks := Checks.new()
var net: Node
var packs: Node
var game: Node
# A test sets this to the checks it makes, so one that stops early cannot pass by silence.
var fewest_checks := 1


func _initialize() -> void:
	net = Fixtures.prepare(self)
	packs = root.get_node("Packs")
	game = root.get_node("Game")
	Fixtures.enter_world(self)
	await process_frame
	await run()
	checks.finish(self, get_script().resource_path.get_file(), fewest_checks)


# Each test file overrides this with its checks.
func run() -> void:
	pass


# Puts a screen on a layer of its own, as the game does, or inside the viewport given.
func open(path: String, inside: Node = null) -> Control:
	if inside == null:
		inside = CanvasLayer.new()
		root.add_child(inside)
	var screen: Control = load(path).new()
	inside.add_child(screen)
	return screen


# A viewport of the given size holding one screen, as the VR panel and small phones have.
func open_in_viewport(path: String, size: Vector2i) -> Control:
	var view := SubViewport.new()
	view.size = size
	root.add_child(view)
	return open(path, view)


func close(screen: Control) -> void:
	screen.get_parent().queue_free()
	await settle()


func settle(frames := 3) -> void:
	await Fixtures.settle(self, frames)


# The control with this node name somewhere under the given one.
func part(under: Node, node_name: String) -> Control:
	return under.find_child(node_name, true, false)


# Presses the button with this node name, as a click on it would.
func press(under: Node, node_name: String) -> void:
	part(under, node_name).pressed.emit()


func type(under: Node, node_name: String, text: String) -> void:
	part(under, node_name).text = text


func press_key(keycode: Key, viewport: Viewport = root) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		viewport.push_input(event)


func move_mouse(to: Vector2, viewport: Viewport = root, dragged := Vector2.ZERO) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	event.global_position = to
	event.relative = dragged
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if dragged != Vector2.ZERO else 0
	viewport.push_input(event)


func mouse_button(at: Vector2, pressed: bool, viewport: Viewport = root) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.global_position = at
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	viewport.push_input(event)


func click(at: Vector2, viewport: Viewport = root) -> void:
	move_mouse(at, viewport)
	mouse_button(at, true, viewport)
	mouse_button(at, false, viewport)


func drag(from: Vector2, by: Vector2, viewport: Viewport) -> void:
	move_mouse(from, viewport)
	mouse_button(from, true, viewport)
	move_mouse(from + by, viewport, by)
	mouse_button(from + by, false, viewport)


func center_of(control: Control) -> Vector2:
	return control.get_global_transform() * (control.size * 0.5)


# The look the interface last asked the game to wear.
func last_worn() -> Dictionary:
	for i in range(net.sent.size() - 1, -1, -1):
		if net.sent[i][0] == "look":
			return net.sent[i][1]["look"]
	return {}
