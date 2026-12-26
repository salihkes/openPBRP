# The game's interface on a floating screen, for as long as the headset is on.
extends "res://src/xr/surface.gd"

signal text_focused(field: LineEdit)

const PIXELS := Vector2i(960, 600)
const METRES := Vector2(1.4, 0.875)
const DISTANCE := 1.8
const DROP := 0.1

var _interface: Control
var _home: Node
var _home_index := 0
var _hushed: Array[LineEdit] = []


func _init() -> void:
	super(PIXELS, METRES)
	viewport.gui_focus_changed.connect(_on_focus_changed)


# Moves the interface onto the screen, remembering where it came from.
func host(interface: Control) -> void:
	_interface = interface
	_home = interface.get_parent()
	_home_index = interface.get_index()
	_home.remove_child(interface)
	viewport.add_child(interface)
	for field: LineEdit in interface.find_children("*", "LineEdit", true, false):
		_hush(field)
	set_shown(true)


# Puts the interface back exactly where it was.
func give_back() -> void:
	set_shown(false)
	for field in _hushed:
		if is_instance_valid(field):
			field.virtual_keyboard_enabled = true
	_hushed.clear()
	if not is_instance_valid(_interface) or not is_instance_valid(_home):
		return
	viewport.gui_release_focus()
	viewport.remove_child(_interface)
	_home.add_child(_interface)
	_home.move_child(_interface, mini(_home_index, _home.get_child_count() - 1))
	_interface = null
	_home = null


func summon(head: Transform3D) -> void:
	stand_before(head, DISTANCE, DROP)


# The text field being typed in, or null.
func typing_field() -> LineEdit:
	return viewport.gui_get_focus_owner() as LineEdit


func _on_focus_changed(control: Control) -> void:
	if not control is LineEdit:
		return
	_hush(control)
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
	text_focused.emit(control)


# The browser's own keyboard would cover the headset's view; the floating one is used instead.
func _hush(field: LineEdit) -> void:
	if field.virtual_keyboard_enabled:
		field.virtual_keyboard_enabled = false
		_hushed.append(field)
