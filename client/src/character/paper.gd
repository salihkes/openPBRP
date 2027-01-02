# A flat drawing with a front and a back, shown in place of the ball for flags drawn that way.
extends MeshInstance3D

const SHADER := preload("res://src/character/paper.gdshader")
const WebFrame := preload("res://src/sky/web_frame.gd")
const Lamps := preload("res://src/planet/lamps.gd")

var _ink := ShaderMaterial.new()


func _init(side: float) -> void:
	var sheet := QuadMesh.new()
	sheet.size = Vector2.ONE * side
	mesh = sheet
	# The front faces local -Z, as the ball's eyes do.
	rotation.y = PI
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	_ink.shader = Lamps.lit(SHADER)
	WebFrame.tell(_ink)
	Lamps.tell(_ink)
	material_override = _ink


# null puts the drawing away.
func show_drawing(drawing: Texture2D) -> void:
	visible = drawing != null
	_ink.set_shader_parameter("sheet", drawing)
