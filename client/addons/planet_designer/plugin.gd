# Editor plugin that adds the Planet dock for placing scenes on a round planet.
@tool
extends EditorPlugin

const Dock := preload("res://addons/planet_designer/dock.gd")

var _dock: EditorDock


func _enter_tree() -> void:
	var panel := Dock.new()
	panel.undo_redo = get_undo_redo()
	_dock = EditorDock.new()
	_dock.title = "Planet"
	_dock.default_slot = EditorDock.DOCK_SLOT_RIGHT_BL
	_dock.add_child(panel)
	add_dock(_dock)


func _exit_tree() -> void:
	remove_dock(_dock)
	_dock.queue_free()
