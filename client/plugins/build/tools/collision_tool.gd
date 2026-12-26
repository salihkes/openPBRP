# Collision (K): decides whether players bump into the selected parts or pass through them.
extends "res://plugins/build/tools/tool.gd"

const LABELS := ["On", "Off"]
const NOTE := "On: players stand on the part and bump into it. Off: they pass through."

var _switch: GridContainer


func _init(owner: Node) -> void:
	super(owner)
	name = "collision"
	title = "Collision"
	key = KEY_K
	tint = Color8(17, 17, 17)


func build(into: VBoxContainer) -> void:
	_switch = Widgets.choices(LABELS, _set_solid)
	into.add_child(Widgets.row("Collision", [_switch]))
	into.add_child(Widgets.caption(NOTE))


func refresh() -> void:
	var solid: Variant = editor.common(func(part): return part["collide"])
	Widgets.set_choice(_switch, -1 if solid == null else int(not solid))


func _set_solid(index: int) -> void:
	editor.alter(func(part): part["collide"] = index == 0)
