# Resize (X): a knob on each face pulls that face of every selected part in or out in steps.
extends "res://plugins/build/tools/tool.gd"

const MODE_LABELS := ["Normal", "Both"]
const MODE_NOTES := [
	"Normal: only the face you pull moves.",
	"Both: the opposite face moves as far the other way.",
]
const BOTH := 1
const SIZE_STEP := 0.0001

var both := false

var _sizes: Array[LineEdit] = []


func _init(owner: Node) -> void:
	super(owner)
	name = "resize"
	title = "Resize"
	key = KEY_X
	tint = Color8(4, 175, 236)
	handles = Handles.KNOBS


func build(into: VBoxContainer) -> void:
	_add_modes(into, "Directions", MODE_LABELS, MODE_NOTES)
	_add_increment(into, "studs")
	_sizes = _add_triple(into, "Size (studs)", "Size", _set_size)
	set_mode(0)


func refresh() -> void:
	for i in _sizes.size():
		var side: Variant = editor.common(func(part): return snappedf(part["size"][i], SIZE_STEP))
		Widgets.set_number(_sizes[i], null if side == null else Units.studs(side))


func increment() -> float:
	return Units.metres(step)


func dragged(parts: Array, _basis: Basis, _pivot: Vector3, handle: int, amount: float) -> Array:
	return Moves.resized(parts, both, handle, amount)


func set_mode(index: int) -> void:
	both = index == BOTH
	super(index)


# Sets one side of every selected part; their centres stay.
func _set_size(studs: float, axis_index: int) -> void:
	var side := clampf(Units.metres(studs), Parts.SMALLEST_SIDE, Parts.LARGEST_SIDE)
	editor.alter(func(part): part["size"][axis_index] = side)
