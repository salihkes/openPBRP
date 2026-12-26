# Holds a map screen in an off-screen panel for a test, to drive it and read what it shows.
extends RefCounted

const GalaxyMap := preload("res://src/galaxy/galaxy_map.gd")
const Overlay := preload("res://src/galaxy/map_overlay.gd")
const Lens := preload("res://src/galaxy/map_lens.gd")
const Model := preload("res://src/galaxy/map_model.gd")

const OUTPUT_DIR := "res://../output/galaxy/"
const SETTLE_FRAMES_MOST := 600
const REDRAW_FRAMES := 3
const DRAG_STEPS := 8
const PINCH_STEPS := 6
# Finer than the overlay's reach around each marker, so a sweep misses none.
const SWEEP_STEP := 12

var map: GalaxyMap
var panel: SubViewport
var clock := 0.0
var _tree: SceneTree
var _model: Model


func _init(tree: SceneTree, size: Vector2i, at_clock: float) -> void:
	_tree = tree
	clock = at_clock
	panel = SubViewport.new()
	panel.size = size
	panel.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(panel)
	map = GalaxyMap.new()
	map.clock_source = func() -> float: return clock
	panel.add_child(map)


func overlay() -> Overlay:
	for node in map.find_children("*", "Control", true, false):
		if node is Overlay:
			return node
	return null


# The middle of the map's picture, in the panel's pixels.
func centre() -> Vector2:
	return overlay().get_global_rect().get_center()


func info() -> String:
	return (map.find_child(GalaxyMap.INFO_NAME, true, false) as Label).text


func side() -> Control:
	return map.find_children("*", "PanelContainer", true, false)[0]


func compress_toggle() -> CheckButton:
	return map.find_children("*", "CheckButton", true, false)[0]


# Presses the button with the given text; false if there is none.
func press(text: String) -> bool:
	for button: Button in map.find_children("*", "Button", true, false):
		if button.text == text:
			button.pressed.emit()
			return true
	return false


# Selects the list entry with the given name, as a click on it does; false if there is none.
func choose(entry: String) -> bool:
	var list: ItemList = map.find_children("*", "ItemList", true, false)[0]
	for index in list.item_count:
		if list.get_item_text(index).strip_edges() == entry:
			list.select(index)
			list.item_selected.emit(index)
			return true
	return false


# Waits until the view has stopped flying and turning, and the picture has been redrawn.
func settle() -> void:
	var frames := 0
	while _is_moving() and frames < SETTLE_FRAMES_MOST:
		await _tree.process_frame
		frames += 1
	await wait_frames(REDRAW_FRAMES)


# A step of no time moves nothing and tells whether the view is still on its way.
func _is_moving() -> bool:
	return map.view.span != map.view.goal_span or map.view.step(0.0)


func wait_frames(count: int) -> void:
	for i in count:
		await _tree.process_frame


# The keys of everything marked in the picture, found by sweeping the pointer across it.
func marked() -> Dictionary:
	var keys := {}
	var layer := overlay()
	for y in range(0, int(layer.size.y), SWEEP_STEP):
		for x in range(0, int(layer.size.x), SWEEP_STEP):
			keys[layer.pick(Vector2(x, y))] = true
	keys.erase("")
	return keys


# The pixel of the picture a star should fall on, worked out apart from the map.
func spot(key: String) -> Vector2:
	if _model == null:
		_model = Model.new()
		_model.build()
	var view := map.view
	var lens := Lens.new()
	lens.aim(view.centre(), view.units_per_metre(), view.pose(), view.span, view.galactic_weight())
	lens.fit(overlay().size)
	return lens.project(lens.place(_model, key))


# Saves the panel's picture under output/galaxy/; true when there is no renderer to draw
# one, or when it was saved.
func save(file_name: String) -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	await _drawn_frame()
	var path := ProjectSettings.globalize_path(OUTPUT_DIR).path_join(file_name)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	return panel.get_texture().get_image().save_png(path) == OK


func click(at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	_mouse(at, button, true)
	_mouse(at, button, false)


func drag(from: Vector2, to: Vector2) -> void:
	_mouse(from, MOUSE_BUTTON_LEFT, true)
	for step in DRAG_STEPS:
		var motion := InputEventMouseMotion.new()
		motion.position = from.lerp(to, (step + 1.0) / DRAG_STEPS)
		motion.global_position = motion.position
		motion.relative = (to - from) / DRAG_STEPS
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		panel.push_input(motion)
		await _tree.process_frame
	_mouse(to, MOUSE_BUTTON_LEFT, false)


# Two fingers on a horizontal line, the gap between them changing.
func pinch(middle: Vector2, from_gap: float, to_gap: float) -> void:
	var still := middle - Vector2(from_gap * 0.5, 0.0)
	_touch(0, still, true)
	_touch(1, still + Vector2(from_gap, 0.0), true)
	for step in PINCH_STEPS:
		var moved := InputEventScreenDrag.new()
		moved.index = 1
		moved.position = still + Vector2(lerpf(from_gap, to_gap, (step + 1.0) / PINCH_STEPS), 0.0)
		moved.relative = Vector2((to_gap - from_gap) / PINCH_STEPS, 0.0)
		panel.push_input(moved)
		await _tree.process_frame
	_touch(1, still + Vector2(to_gap, 0.0), false)
	_touch(0, still, false)


func press_action(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	panel.push_input(event)


func _mouse(at: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = button
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed and button == MOUSE_BUTTON_LEFT else 0
	panel.push_input(event)


func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	panel.push_input(event)


# A covered window is not drawn on its own, so then the frame is drawn by hand; twice,
# so that the map's own picture reaches the panel around it.
func _drawn_frame() -> void:
	if DisplayServer.window_can_draw():
		await RenderingServer.frame_post_draw
		return
	await _tree.process_frame
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
