# Hears the interface from outside: buttons pressed, windows and the map shown or hidden.
extends Node

signal heard(event: String)

const CLICK := "ui_click"
const SWITCH := "ui_tab"
# A control with one of these signals is a window, and one with all of MAP_SIGNS is the map.
const WINDOW_SIGNS := ["close_requested", "mood_chosen"]
const MAP_SIGNS := ["closed", "is_open"]
const WINDOW_EVENTS := ["window_close", "window_open"]
const MAP_EVENTS := ["map_close", "map_open"]

var _interface: Control
var _shown := {}


func watch(interface: Control) -> void:
	_interface = interface
	get_tree().node_added.connect(_on_node_added)
	for control: Control in interface.find_children("*", "Control", true, false):
		_adopt(control)


func _on_node_added(node: Node) -> void:
	if node is Control and is_instance_valid(_interface) and _interface.is_ancestor_of(node):
		_adopt(node)


func _adopt(control: Control) -> void:
	_hear_presses(control)
	_hear_showing(control)


func _hear_presses(control: Control) -> void:
	if control is BaseButton:
		if not control.pressed.is_connected(_on_pressed):
			control.pressed.connect(_on_pressed.bind(control))
	elif control is TabBar or control is TabContainer:
		if not control.tab_changed.is_connected(_on_tab_changed):
			control.tab_changed.connect(_on_tab_changed)


func _hear_showing(control: Control) -> void:
	var events := _open_and_close_events(control)
	if events.is_empty():
		return
	_shown[control] = control.is_visible_in_tree()
	if not control.visibility_changed.is_connected(_on_visibility_changed):
		control.visibility_changed.connect(_on_visibility_changed.bind(control, events))
		control.tree_exiting.connect(_forget.bind(control))


func _forget(control: Control) -> void:
	_shown.erase(control)


func _open_and_close_events(control: Control) -> Array:
	if MAP_SIGNS.all(func(sign): return control.has_signal(sign) or control.has_method(sign)):
		return MAP_EVENTS
	if WINDOW_SIGNS.any(control.has_signal):
		return WINDOW_EVENTS
	return []


# A button that stays down is a choice among several; any other is a plain press.
func _on_pressed(button: BaseButton) -> void:
	heard.emit(SWITCH if button.toggle_mode else CLICK)


func _on_tab_changed(_tab: int) -> void:
	heard.emit(SWITCH)


func _on_visibility_changed(control: Control, events: Array) -> void:
	if not _shown.has(control):
		return
	var shown := control.is_visible_in_tree()
	if shown == _shown[control]:
		return
	_shown[control] = shown
	heard.emit(events[int(shown)])
