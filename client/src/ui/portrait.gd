# A live 3D portrait of a countryball that turns when dragged.
extends TextureRect

const AvatarStage := preload("res://src/ui/avatar_stage.gd")
const SIDE := 384
const TURN_PER_PIXEL := 0.012

var _stage: SubViewport
var _yaw := 0.0
var _turning := false


func _ready() -> void:
	expand_mode = EXPAND_IGNORE_SIZE
	stretch_mode = STRETCH_KEEP_ASPECT_CENTERED
	mouse_default_cursor_shape = CURSOR_DRAG
	_stage = AvatarStage.new(SIDE)
	_stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_stage)
	texture = _stage.get_texture()


func show_look(look: Dictionary) -> void:
	_stage.show_look(look)


func face_front() -> void:
	_yaw = 0.0
	_stage.turn(_yaw)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_turning = event.pressed
		accept_event()
	elif event is InputEventMouseMotion and _turning:
		_yaw += event.relative.x * TURN_PER_PIXEL
		_stage.turn(_yaw)
		accept_event()
