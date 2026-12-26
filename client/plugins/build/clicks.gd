# The pointer in build mode: what a press, a move and a release of its button mean.
extends Node

const Handles := preload("res://plugins/build/handles.gd")
const DRAG_SLOP := 6.0
const NOTHING := 0

# The part under the resting pointer that could be selected, or NOTHING.
var hovered := NOTHING

var _editor: Node
var _press := {}


func setup(editor: Node) -> void:
	_editor = editor


# Drops a press that build mode will not see the end of.
func forget() -> void:
	_press = {}


func _unhandled_input(event: InputEvent) -> void:
	if not _editor.active or _editor.is_covered():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().gui_release_focus()
		if event.pressed:
			_on_press(event.position, event.shift_pressed)
		else:
			_on_release(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		_on_motion(event.position)


# A handle under the pointer takes the press before the part behind it.
func _on_press(at: Vector2, shift: bool) -> void:
	var handle: int = _editor.handles.handle_at(at, _editor.camera())
	if handle != Handles.NONE and not _editor.selection.is_empty():
		_editor.drags.begin_handle(handle, at)
		return
	_press = {"at": at, "shift": shift, "hit": _part_at(at)}


func _on_motion(at: Vector2) -> void:
	if _editor.drags.is_under_way():
		_editor.drags.move_to(at)
	elif not _press.is_empty() and not _press.has("spent"):
		if at.distance_to(_press["at"]) > DRAG_SLOP:
			_begin_drag(at)
	elif _press.is_empty() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		_hover(at)


func _on_release(at: Vector2) -> void:
	if _editor.drags.is_under_way():
		_editor.drags.move_to(at)
		_editor.drags.finish()
	elif not _press.is_empty() and not _press.has("spent"):
		_click(_press)
	_press = {}


# The part the builder may change under a point of the screen: {id, at, normal, distance} or {}.
func _part_at(at: Vector2) -> Dictionary:
	var beam: Array = _editor.ray(at)
	return _editor.pointer.part_under(beam[0], beam[1], _editor.may_edit)


func _click(press: Dictionary) -> void:
	if _editor.tool.clicked(press):
		return
	var hit: Dictionary = press["hit"]
	var picked: Array = _editor.with_group(hit["id"]) if not hit.is_empty() else []
	_editor.select_by_pointer(func(): _editor.selection.click(picked, press["shift"]))
	if not picked.is_empty() and _editor.selection.has(hit["id"]):
		_editor.tool.picked()


func _hover(at: Vector2) -> void:
	var handles: Node3D = _editor.handles
	handles.hovered = handles.handle_at(at, _editor.camera())
	var hit := _part_at(at)
	var over: int = hit.get("id", NOTHING) if handles.hovered == Handles.NONE else NOTHING
	if over != hovered:
		hovered = over
		_editor.refresh_handles()


# A press that moves becomes a rectangle with Shift held, or a free drag of the part under it
# with a tool that drags.
func _begin_drag(at: Vector2) -> void:
	var hit: Dictionary = _press["hit"]
	if _press["shift"]:
		_editor.drags.begin_rectangle(_press["at"])
	elif not hit.is_empty() and _editor.tool.drags_freely():
		_grab(hit["id"])
	else:
		_press["spent"] = true
		return
	_editor.drags.move_to(at)


# A part dragged while not selected is selected first, with its group.
func _grab(id: int) -> void:
	if not _editor.selection.has(id):
		_editor.selection.replace(_editor.with_group(id))
	_editor.drags.begin_free(_editor.store.part(id))
