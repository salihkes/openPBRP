# A horizontal slider drawn with the game's own boxes, wide enough for a finger.
extends Range

const UiTheme := preload("res://src/ui/ui_theme.gd")
const TRACK_HEIGHT := 16.0
const KNOB := 28.0
const WIDTH := 160.0
const STYLES := "GameSlider"

var _dragging := false


func _init(lowest: float, highest: float, stride: float) -> void:
	min_value = lowest
	max_value = highest
	step = stride
	custom_minimum_size = Vector2(WIDTH, UiTheme.TOUCH)
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	value_changed.connect(queue_redraw.unbind(1))
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _draw() -> void:
	var track := Rect2(KNOB * 0.5, (size.y - TRACK_HEIGHT) * 0.5, size.x - KNOB, TRACK_HEIGHT)
	var filled := track.size.x * ratio
	draw_style_box(get_theme_stylebox("track", STYLES), track)
	if filled >= TRACK_HEIGHT:
		draw_style_box(get_theme_stylebox("fill", STYLES),
				Rect2(track.position, Vector2(filled, TRACK_HEIGHT)))
	var knob := Vector2(track.position.x + filled - KNOB * 0.5, (size.y - KNOB) * 0.5)
	draw_style_box(get_theme_stylebox("knob", STYLES), Rect2(knob, Vector2(KNOB, KNOB)))
	if has_focus():
		draw_style_box(get_theme_stylebox("focus", STYLES), Rect2(Vector2.ZERO, size))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		_slide_to(event.position.x)
	elif event is InputEventMouseMotion and _dragging:
		_slide_to(event.position.x)
	elif event.is_action_pressed("ui_left", true):
		value -= step
	elif event.is_action_pressed("ui_right", true):
		value += step
	else:
		return
	accept_event()


func _slide_to(x: float) -> void:
	ratio = clampf((x - KNOB * 0.5) / (size.x - KNOB), 0.0, 1.0)
