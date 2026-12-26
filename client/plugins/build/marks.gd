# Marks the selection in the world: its outlines and the handles of the tool in hand.
extends RefCounted

const Moves := preload("res://plugins/build/moves.gd")
const Handles := preload("res://plugins/build/handles.gd")
const Outlines := preload("res://plugins/build/outlines.gd")
const SELECTION_ACTIONS := ["clone", "delete", "group", "ungroup"]

# The frame and the box the handles sit on: {basis, centre, half}.
var axes := {}

var _editor: Node
var _outlines := Outlines.new()


func _init(editor: Node) -> void:
	_editor = editor
	_outlines.hide()
	editor.add_child(_outlines)


func set_shown(shown: bool) -> void:
	_outlines.visible = shown


# The frame and the box handles would sit on for these parts; a handle drag keeps its frame.
func find_axes(parts: Array) -> Dictionary:
	var tool: RefCounted = _editor.tool
	var focus: Dictionary = _editor.focus_part()
	var fixed: Dictionary = _editor.drags.fixed_axes()
	var basis: Basis = fixed["basis"] if not fixed.is_empty() else tool.frame(parts, focus)
	var box := Moves.bounds(tool.boxed(parts, focus), basis)
	return {"basis": basis, "centre": box["centre"], "half": box["half"]}


func redraw() -> void:
	var tool: RefCounted = _editor.tool
	var parts: Array = _editor.selected_parts()
	var hovered: int = _editor.clicks.hovered
	var lit: Dictionary = {} if _editor.selection.has(hovered) else _editor.store.part(hovered)
	_outlines.show_parts(parts, lit, tool.tint)
	tool.refresh()
	refresh_actions()
	if parts.is_empty() or tool.handles == "":
		_editor.handles.hide_handles()
		return
	axes = find_axes(parts)
	_editor.handles.show_handles(tool.handles, _pivot(), axes["basis"], axes["half"], tool.tint)


# Greys out the dock's actions that have nothing to act on.
func refresh_actions() -> void:
	var has_selection: bool = not _editor.selection.is_empty()
	_editor.dock.set_action_enabled("undo", _editor.changes.history.can_undo())
	_editor.dock.set_action_enabled("redo", _editor.changes.history.can_redo())
	for action: String in SELECTION_ACTIONS:
		_editor.dock.set_action_enabled(action, has_selection)


# Rings stay around the point a rotation began about while it is dragged.
func _pivot() -> Vector3:
	var fixed: Dictionary = _editor.drags.fixed_axes()
	if not fixed.is_empty() and _editor.tool.handles == Handles.RINGS:
		return fixed["centre"]
	return axes["centre"]
