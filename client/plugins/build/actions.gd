# What the builder does in one step: make, clone, delete and group parts, within the caps.
extends RefCounted

const Parts := preload("res://plugins/build/parts.gd")
const Units := preload("res://plugins/build/units.gd")
const Moves := preload("res://plugins/build/moves.gd")
const AFTER_NEW_PART := "move"
const WORLD_FULL := "The world holds as many parts as it may (%d)."
const BUILDER_FULL := "You have as many parts as a builder may (%d)."

var _editor: Node


func _init(editor: Node) -> void:
	_editor = editor


func run(action: String) -> void:
	match action:
		"undo":
			_editor.changes.undo()
		"redo":
			_editor.changes.redo()
		"clone":
			_clone()
		"delete":
			_delete()
		"group":
			var group := randi_range(1, Parts.LARGEST_ID)
			_editor.alter(func(part): part["group"] = group)
		"ungroup":
			_editor.alter(func(part): part["group"] = 0)
		"deselect":
			_editor.selection.clear()


# Asks for parts to become what after says, as one step that can be undone.
func commit(before: Array, after: Array) -> void:
	if after == before:
		return
	var was := {}
	var will := {}
	for i in before.size():
		was[before[i]["id"]] = before[i]
		will[after[i]["id"]] = after[i]
	_editor.changes.commit(was, will)


# Makes a new part where the pointer at a point of the screen meets the world, upright there,
# then selects it and hands over to the Move tool.
func place_new_part(shape: String, at: Vector2) -> void:
	var beam: Array = _editor.ray(at)
	var surface: Dictionary = _editor.pointer.surface_under(beam[0], beam[1], _is_any)
	if surface.is_empty() or not _has_room(1):
		return
	var spot: Vector3 = surface["at"]
	var part := Parts.fresh(shape, spot, Units.frame(spot).get_rotation_quaternion())
	part["at"] = spot + surface["normal"] * Moves.reach(part, surface["normal"])
	_create([part])
	_editor.equip(AFTER_NEW_PART)


static func _is_any(_part: Dictionary) -> bool:
	return true


# Asks for new parts and selects them; they show at once under ids of their own.
func _create(parts: Array) -> void:
	var was := {}
	var will := {}
	for part: Dictionary in parts:
		part["id"] = _editor.changes.draft_id()
		part["owner"] = _editor.own_name()
		was[part["id"]] = null
		will[part["id"]] = part
	_editor.selection.replace(will.keys())
	_editor.changes.commit(was, will)


# Copies of the selection in the same place, selected instead of it; each group copied
# becomes a group of its own.
func _clone() -> void:
	var originals: Array = _editor.selected_parts()
	if originals.is_empty() or not _has_room(originals.size()):
		return
	var groups := {0: 0}
	var copies := originals.map(Parts.copy)
	for part: Dictionary in copies:
		if not groups.has(part["group"]):
			groups[part["group"]] = randi_range(1, Parts.LARGEST_ID)
		part["group"] = groups[part["group"]]
	_create(copies)


func _delete() -> void:
	var doomed: Array = _editor.selected_parts()
	if doomed.is_empty():
		return
	var was := {}
	var will := {}
	for part: Dictionary in doomed:
		was[part["id"]] = part
		will[part["id"]] = null
	_editor.selection.clear()
	_editor.changes.commit(was, will)


# Says so and returns false when the caps leave no room for count more parts.
func _has_room(count: int) -> bool:
	var limits: Dictionary = _editor.store.limits
	var mine: int = _editor.store.owned_by(_editor.own_name())
	if _editor.store.count() + count > limits["max_parts"]:
		_editor.dock.say(WORLD_FULL % limits["max_parts"])
	elif not _editor.is_staff() and mine + count > limits["max_parts_per_builder"]:
		_editor.dock.say(BUILDER_FULL % limits["max_parts_per_builder"])
	else:
		return true
	return false
