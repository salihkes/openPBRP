# New Part (J): a click puts a part of the chosen shape where the pointer is and selects it.
extends "res://plugins/build/tools/tool.gd"

const NOTE := "Click where the new part should stand."

var shape: String = Parts.SHAPES[0]

var _shapes: GridContainer


func _init(owner: Node) -> void:
	super(owner)
	name = "new_part"
	title = "New Part"
	key = KEY_J
	tint = Color8(17, 17, 17)


func build(into: VBoxContainer) -> void:
	var labels := _labels_of(Parts.SHAPES, Parts.SHAPE_LABELS)
	_shapes = Widgets.choices(labels, _set_shape, CHOICE_COLUMNS)
	into.add_child(_shapes)
	into.add_child(Widgets.caption(NOTE))
	Widgets.set_choice(_shapes, 0)


func clicked(press: Dictionary) -> bool:
	editor.place_new_part(shape, press["at"])
	return true


func _set_shape(index: int) -> void:
	shape = Parts.SHAPES[index]
