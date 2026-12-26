# The orange notice from the server; it covers the screen until it is answered.
extends Control

signal dismissed
signal reconnect_requested

const UiTheme := preload("res://src/ui/ui_theme.gd")
const FontCoverage := preload("res://src/ui/font_coverage.gd")
const PANEL_WIDTH := 400.0
const SEPARATION := 24
const TEXT_HEIGHTS := Vector2(92, 240)
const EDGE := 12.0

var _panel: PanelContainer
var _scroll: ScrollContainer
var _message: Label
var _answer: Button
var _reconnects := false


func _init() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.12)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	_panel = PanelContainer.new()
	_panel.theme_type_variation = "NoticePanel"
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", SEPARATION)
	_panel.add_child(column)
	_build_message(column)
	_answer = UiTheme.button("", _answered, 56)
	_answer.name = "Answer"
	_answer.theme_type_variation = "NoticeButton"
	_answer.custom_minimum_size.x = 178
	_answer.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(_answer)
	resized.connect(_layout)
	hide()


# Shows the text; reconnects makes the answer "Reconnect" instead of "Okay".
func open(text: String, reconnects: bool) -> void:
	_reconnects = reconnects
	_message.text = text
	FontCoverage.cover(text)
	_answer.text = "Reconnect" if reconnects else "Okay"
	show()
	_layout()
	_answer.grab_focus()


func must_stay() -> bool:
	return _reconnects


func _build_message(column: VBoxContainer) -> void:
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_message = UiTheme.centered("", 20, "NoticeLabel")
	_message.name = "Message"
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.size_flags_horizontal = SIZE_EXPAND_FILL
	_message.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.add_child(_message)


func _answered() -> void:
	hide()
	if _reconnects:
		reconnect_requested.emit()
	else:
		dismissed.emit()


func _layout() -> void:
	var room := size - Vector2.ONE * EDGE * 2.0
	var frame := _panel.get_theme_stylebox("panel").get_minimum_size()
	var width := minf(PANEL_WIDTH, room.x)
	_message.custom_minimum_size.x = width - frame.x
	_message.size.x = width - frame.x
	var answer := _answer.get_combined_minimum_size().y + SEPARATION
	var tallest := minf(TEXT_HEIGHTS.y, room.y - frame.y - answer)
	_scroll.custom_minimum_size.y = clampf(_message.get_minimum_size().y, TEXT_HEIGHTS.x, tallest)
	_panel.custom_minimum_size.x = width
	_panel.reset_size()
	_panel.position = ((size - _panel.size) * 0.5).round()
