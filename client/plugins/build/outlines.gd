# Boxes around parts: the selection in the active tool's colour, and the part under the pointer.
extends MultiMeshInstance3D

const Solids := preload("res://plugins/build/solids.gd")
const Parts := preload("res://plugins/build/parts.gd")
const SHADER := preload("res://plugins/build/outline.gdshader")
const SELECTED_PIXELS := 2.5
const HOVERED_PIXELS := 1.25
const FIRST_ROOM := 32


func _init() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = Solids.mesh("block")
	multimesh.instance_count = FIRST_ROOM
	multimesh.visible_instance_count = 0
	material_override = ShaderMaterial.new()
	material_override.shader = SHADER
	custom_aabb = Solids.EVERYWHERE
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# Outlines the selected parts, and more thinly the hovered one when it is not among them.
func show_parts(selected: Array, hovered: Dictionary, color: Color) -> void:
	var count := selected.size() + int(not hovered.is_empty())
	if count > multimesh.instance_count:
		multimesh.instance_count = maxi(count, multimesh.instance_count * 2)
	for i in selected.size():
		_box(i, selected[i], color, SELECTED_PIXELS)
	if not hovered.is_empty():
		_box(selected.size(), hovered, color, HOVERED_PIXELS)
	multimesh.visible_instance_count = count


func _box(slot: int, part: Dictionary, color: Color, pixels: float) -> void:
	multimesh.set_instance_transform(slot, Parts.boxed(part))
	multimesh.set_instance_color(slot, color)
	multimesh.set_instance_custom_data(slot, Color(pixels, 0.0, 0.0, 0.0))
