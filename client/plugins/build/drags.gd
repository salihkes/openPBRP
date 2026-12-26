# The pointer's drags in build mode: a handle pulled, a part slid freely, a rectangle drawn.
extends RefCounted

const Units := preload("res://plugins/build/units.gd")
const Moves := preload("res://plugins/build/moves.gd")
const Handles := preload("res://plugins/build/handles.gd")
const HANDLE := "handle"
const FREE := "free"
const RECTANGLE := "rectangle"
const WHISPER_EVERY := 0.25
const WHISPER_MOST := 24

var _editor: Node
var _drag := {}


func _init(editor: Node) -> void:
	_editor = editor


func is_under_way() -> bool:
	return not _drag.is_empty()


# The frame and the centre a handle drag began with, {basis, centre}; {} when none is under way.
func fixed_axes() -> Dictionary:
	return _drag if _drag.has("basis") else {}


func begin_rectangle(from: Vector2) -> void:
	_drag = {"kind": RECTANGLE, "from": from}


# grabbed is the part under the pointer; the whole selection slides with it.
func begin_free(grabbed: Dictionary) -> void:
	_drag = {"kind": FREE, "grabbed": grabbed}
	_hold_selection()


func begin_handle(handle: int, at: Vector2) -> void:
	var beam: Array = _editor.ray(at)
	var axes: Dictionary = _editor.axes()
	var basis: Basis = axes["basis"]
	var centre: Vector3 = axes["centre"]
	_drag = {"kind": HANDLE, "handle": handle, "basis": basis, "centre": centre, "amount": 0.0}
	if _editor.handles.kind == Handles.RINGS:
		_drag["reference"] = Moves.square_to(basis[handle])
		_drag["from"] = Moves.angle_about(beam[0], beam[1], centre, basis[handle],
				_drag["reference"])
	else:
		_drag["grip"] = _editor.handles.grip_position(handle, _editor.camera())
		_drag["along"] = Moves.direction(basis, handle)
		_drag["from"] = Moves.along_axis(beam[0], beam[1], _drag["grip"], _drag["along"])
	if is_nan(_drag["from"]):
		_drag = {}
		return
	_hold_selection()


func move_to(at: Vector2) -> void:
	match _drag["kind"]:
		RECTANGLE:
			_drag["area"] = Rect2(_drag["from"], at - _drag["from"]).abs()
			_editor.dock.show_rectangle(_drag["area"])
		HANDLE:
			_pull_handle(at)
		FREE:
			_slide(at)


# Ends the drag: a rectangle selects what is inside it, the others ask for their change.
func finish() -> void:
	var drag := _drag
	_drag = {}
	if drag["kind"] == RECTANGLE:
		_select_inside(drag["area"])
		return
	_editor.actions.commit(drag["before"], drag["after"])
	for part: Dictionary in drag["before"]:
		_editor.store.release(part["id"])
	_editor.refresh_handles()


func cancel() -> void:
	if _drag.is_empty():
		return
	for part: Dictionary in _drag.get("before", []):
		_editor.store.release(part["id"])
	_editor.dock.hide_rectangle()
	_drag = {}


# Lets other players watch a small drag as it happens.
func advance(delta: float) -> void:
	if not _drag.get("kind") in [HANDLE, FREE]:
		return
	_drag["since_whisper"] += delta
	var parts: Array = _drag["after"]
	if _drag["since_whisper"] < WHISPER_EVERY or parts.size() > WHISPER_MOST:
		return
	if parts == _drag["whispered"]:
		return
	_drag["since_whisper"] = 0.0
	_drag["whispered"] = parts
	_editor.changes.whisper(parts)


func _hold_selection() -> void:
	_drag["before"] = _editor.selected_parts()
	_drag["after"] = _drag["before"]
	_drag["since_whisper"] = 0.0
	_drag["whispered"] = _drag["before"]
	for part: Dictionary in _drag["before"]:
		_editor.store.hold(part["id"], part)


func _pull_handle(at: Vector2) -> void:
	var tool: RefCounted = _editor.tool
	var amount := Units.snap(_handle_travel(at), tool.increment())
	if amount == _drag["amount"]:
		return
	_drag["amount"] = amount
	_show(tool.dragged(_drag["before"], _drag["basis"], _drag["centre"], _drag["handle"], amount))


# How far the pointer has pulled a handle since the drag began: metres, or radians for a ring.
func _handle_travel(at: Vector2) -> float:
	var beam: Array = _editor.ray(at)
	if _editor.handles.kind != Handles.RINGS:
		return Moves.along_axis(beam[0], beam[1], _drag["grip"], _drag["along"]) - _drag["from"]
	var around: Vector3 = _drag["basis"][_drag["handle"]]
	var angle := Moves.angle_about(beam[0], beam[1], _drag["centre"], around, _drag["reference"])
	return _drag["amount"] if is_nan(angle) else wrapf(angle - _drag["from"], -PI, PI)


# The grabbed part rests on whatever is under the pointer, and the selection goes with it.
func _slide(at: Vector2) -> void:
	var beam: Array = _editor.ray(at)
	var surface: Dictionary = _editor.pointer.surface_under(beam[0], beam[1], _is_not_selected)
	if surface.is_empty():
		return
	var offset := Moves.rest_offset(_drag["grabbed"], surface["at"], surface["normal"],
			_editor.tool.increment())
	_show(_drag["before"].map(func(part): return Moves.shift(part, offset)))


func _is_not_selected(part: Dictionary) -> bool:
	return not _editor.selection.has(part["id"])


func _show(parts: Array) -> void:
	_drag["after"] = parts
	for part: Dictionary in parts:
		_editor.store.show(part["id"], part)


func _select_inside(area: Rect2) -> void:
	_editor.dock.hide_rectangle()
	var inside: Array = _editor.pointer.parts_inside(area, _editor.camera(), _editor.may_edit)
	var picked := []
	for id: int in inside:
		picked.append_array(_editor.with_group(id))
	_editor.select_by_pointer(func(): _editor.selection.add(picked))
