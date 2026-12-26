# The keys of build mode: a tool each, the actions on the selection, and the tool's own.
extends Node

const SHIFT_ACTIONS := {
	KEY_Z: "undo", KEY_Y: "redo", KEY_C: "clone", KEY_X: "delete", KEY_G: "group",
	KEY_U: "ungroup", KEY_R: "deselect",
}

var _editor: Node


func setup(editor: Node) -> void:
	_editor = editor


func _unhandled_key_input(event: InputEvent) -> void:
	var pressed := event as InputEventKey
	if not _editor.active or pressed == null or pressed.echo or _is_elsewhere():
		return
	if pressed.ctrl_pressed or pressed.alt_pressed or pressed.meta_pressed:
		return
	var code := pressed.physical_keycode
	var used: bool = _press(code, pressed.shift_pressed) if pressed.pressed \
			else _editor.tool.key_released(code)
	if used:
		get_viewport().set_input_as_handled()


func _press(code: Key, shift: bool) -> bool:
	if shift:
		if SHIFT_ACTIONS.has(code):
			_editor.do_action(SHIFT_ACTIONS[code])
		return SHIFT_ACTIONS.has(code)
	for other: RefCounted in _editor.tools:
		if other.key == code:
			_editor.equip(other.name)
			return true
	return _editor.tool.key_pressed(code)


# True while keys belong to something else: a text field, or a screen that covers the world.
func _is_elsewhere() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return focused is LineEdit or focused is TextEdit or _editor.is_covered()
