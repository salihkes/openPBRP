# The building tools on screen: the Build button, the dock, the options window and its notices.
extends Control

signal build_pressed
signal tool_pressed(index: int)
signal action_pressed(action: String)

const UiTheme := preload("res://src/ui/ui_theme.gd")
const UiWindow := preload("res://src/ui/window.gd")
const Widgets := preload("res://plugins/build/ui/widgets.gd")
const BUTTON := 48.0
const ICON := 28.0
const EDGE := 16.0
const GAP := 6
const COLUMNS := 2
const PADDING := 8
const WINDOW_WIDTH := 310.0
const TITLE_SIZE := 20
const SAY_SECONDS := 5.0
const TOOLBAR := "Toolbar"
const TOOLBAR_ROOM := 96.0
const BUILD_TIP := "Build mode"
const ACTIONS := [
	["undo", "Undo (Shift+Z)"],
	["redo", "Redo (Shift+Y)"],
	["clone", "Clone (Shift+C)"],
	["delete", "Delete (Shift+X)"],
	["group", "Group (Shift+G)"],
	["ungroup", "Ungroup (Shift+U)"],
]

# The button that turns build mode on and off.
var build_button: Button
# The window of the tool in hand's options.
var options: UiWindow

var _hud: Control
var _dock: PanelContainer
var _tools: Array[Button] = []
var _actions := {}
var _status: PanelContainer
var _rectangle: Panel
var _said := 0.0


# tools is a list of [icon name, tooltip] in the order the dock shows them.
func setup(hud: Control, tools: Array) -> void:
	_hud = hud
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_rectangle = Panel.new()
	_rectangle.mouse_filter = MOUSE_FILTER_IGNORE
	_rectangle.add_theme_stylebox_override(
		"panel", UiTheme.box(Color(UiTheme.SELECTION, 0.2), UiTheme.HINT, 2, 1, 0)
	)
	_rectangle.hide()
	add_child(_rectangle)
	build_button = _button("build", BUILD_TIP, build_pressed.emit)
	add_child(build_button)
	_build_dock(tools)
	_build_options()
	_build_status()
	resized.connect(_layout)
	_hud.resized.connect(_layout)
	options.resized.connect(_layout)
	_layout()


# True while the dock of tools shows, which is while build mode is on.
func shows_tools() -> bool:
	return _dock.visible


func set_build_offered(offered: bool) -> void:
	build_button.visible = offered


func set_mode(active: bool) -> void:
	_mark(build_button, active)
	_dock.visible = active
	options.visible = active and options.body.get_child_count() > 0
	_status.hide()
	_rectangle.hide()
	_layout()


# Marks a tool's button and shows its options.
func set_tool(index: int, title: String, panel: Control) -> void:
	for i in _tools.size():
		_mark(_tools[i], i == index)
	for old in options.body.get_children():
		options.body.remove_child(old)
	options.title.text = title
	options.body.add_child(panel)
	options.visible = _dock.visible
	_layout()


func set_action_enabled(action: String, enabled: bool) -> void:
	_actions[action].disabled = not enabled
	_actions[action].get_node("Icon").modulate.a = 1.0 if enabled else 0.4


# Tells the builder something for a few seconds.
func say(text: String) -> void:
	(_status.get_child(0) as Label).text = text
	_status.visible = text != ""
	_said = 0.0
	_layout()


func show_rectangle(area: Rect2) -> void:
	_rectangle.position = area.position
	_rectangle.size = area.size
	_rectangle.show()


func hide_rectangle() -> void:
	_rectangle.hide()


func _process(delta: float) -> void:
	_said += delta
	if _status.visible and _said > SAY_SECONDS:
		_status.hide()


func _build_dock(tools: Array) -> void:
	_dock = PanelContainer.new()
	_dock.add_theme_stylebox_override(
		"panel", UiTheme.box(Color(UiTheme.DEEP, 0.92), Color("009cd4"), 18, 2, PADDING)
	)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", GAP * 2)
	_dock.add_child(column)
	var tool_grid := _grid()
	column.add_child(tool_grid)
	for i in tools.size():
		_tools.append(_button(tools[i][0], tools[i][1], tool_pressed.emit.bind(i)))
		tool_grid.add_child(_tools[i])
	var action_grid := _grid()
	column.add_child(action_grid)
	for action: Array in ACTIONS:
		_actions[action[0]] = _button(action[0], action[1], action_pressed.emit.bind(action[0]))
		action_grid.add_child(_actions[action[0]])
	_dock.hide()
	add_child(_dock)


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	return grid


# Dock buttons carry an icon and no text; their names are in their tooltips.
func _button(icon: String, tip: String, action: Callable) -> Button:
	var button := Widgets.icon_button(icon, tip, BUTTON, ICON)
	button.pressed.connect(action)
	var ring := Panel.new()
	ring.name = "Ring"
	ring.mouse_filter = MOUSE_FILTER_IGNORE
	ring.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CLEAR, UiTheme.GOLD, 17, 3, 0))
	ring.hide()
	button.add_child(ring)
	ring.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return button


# The button in use wears the theme's gold: a ring around it and a gold icon.
func _mark(button: Button, active: bool) -> void:
	button.get_node("Ring").visible = active
	var tint := UiTheme.GOLD if active else Color.WHITE
	button.get_node("Icon").material.set_shader_parameter("tint", tint)


func _build_options() -> void:
	options = UiWindow.new("", WINDOW_WIDTH, TITLE_SIZE)
	options.close_requested.connect(options.hide)
	options.hide()
	add_child(options)


func _build_status() -> void:
	_status = PanelContainer.new()
	_status.theme_type_variation = "InsetPanel"
	_status.mouse_filter = MOUSE_FILTER_IGNORE
	var line := UiTheme.wrapped("", 15, "StatusLabel")
	line.custom_minimum_size.x = WINDOW_WIDTH - 40.0
	_status.add_child(line)
	_status.hide()
	add_child(_status)


func _toolbar_top() -> float:
	var toolbar := _hud.get_node_or_null(TOOLBAR)
	if toolbar != null and toolbar.has_method("top"):
		return toolbar.top()
	return size.y - TOOLBAR_ROOM


# Everything stands at the right edge above the toolbar: the Build button lowest, the dock
# over it, and the options window and the status line to their left.
func _layout() -> void:
	var floor_y := _toolbar_top() - EDGE
	_dock.reset_size()
	var column := maxf(_dock.size.x, BUTTON)
	build_button.size = Vector2(BUTTON, BUTTON)
	build_button.position = Vector2(size.x - EDGE - (column + BUTTON) * 0.5, floor_y - BUTTON)
	_dock.position = Vector2(size.x - EDGE - column, build_button.position.y - GAP - _dock.size.y)
	var left_of := size.x - EDGE - column - GAP * 2
	options.fit(Vector2(left_of - EDGE, floor_y - EDGE))
	var top := clampf(_dock.position.y, EDGE, maxf(EDGE, floor_y - options.size.y))
	options.position = Vector2(left_of - options.size.x, top)
	_status.reset_size()
	_status.position = Vector2(left_of - _status.size.x, floor_y - _status.size.y)
