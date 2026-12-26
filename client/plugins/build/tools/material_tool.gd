# Material (N): gives the selection a finish, and sets how clear and how reflective it is.
extends "res://plugins/build/tools/tool.gd"

const SHARE_STEP := 0.05

var _finishes: GridContainer
var _shares := {}


func _init(owner: Node) -> void:
	super(owner)
	name = "material"
	title = "Material"
	key = KEY_N
	tint = Color8(107, 50, 124)


func build(into: VBoxContainer) -> void:
	var labels := _labels_of(Parts.MATERIALS, Parts.MATERIAL_LABELS)
	_finishes = Widgets.choices(labels, _set_finish, CHOICE_COLUMNS)
	into.add_child(_finishes)
	_add_share(into, "Transparency", "transparency")
	_add_share(into, "Reflectance", "reflectance")


func refresh() -> void:
	var finish: Variant = editor.common(func(part): return part["material"])
	Widgets.set_choice(_finishes, Parts.MATERIALS.find(finish))
	for field: String in _shares:
		var share: Variant = editor.common(_share_of.bind(field))
		Widgets.set_number(_shares[field]["field"], share)
		_shares[field]["slider"].set_value_no_signal(share if share != null else 0.0)


static func _share_of(part: Dictionary, field: String) -> float:
	return snappedf(part[field], Parts.SHARE_STEP)


func _add_share(into: VBoxContainer, label: String, field: String) -> void:
	var slider := Widgets.slider(0.0, 1.0, SHARE_STEP)
	var typed := Widgets.number_field(_set_share.bind(field))
	typed.name = label
	slider.value_changed.connect(func(value): editor.soon(_set_share.bind(value, field)))
	_shares[field] = {"slider": slider, "field": typed}
	into.add_child(Widgets.row(label, [typed]))
	into.add_child(slider)


func _set_finish(index: int) -> void:
	editor.alter(func(part): part["material"] = Parts.MATERIALS[index])


func _set_share(value: float, field: String) -> void:
	editor.alter(func(part): part[field] = clampf(value, 0.0, 1.0))
