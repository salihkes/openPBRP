# One server in the list: whether anyone is there, its name, and how full it is.
extends Button

signal chosen(server: Dictionary)

const UiTheme := preload("res://src/ui/ui_theme.gd")
const FontCoverage := preload("res://src/ui/font_coverage.gd")
const PopulationBars := preload("res://src/ui/population_bars.gd")
const HEIGHT := 58.0
const ICON := Vector2(34, 34)
const TITLE_SIZE := 26
const FULL_TINT := Color(1.0, 1.0, 1.0, 0.6)
const POPULATION := "%d of %d players online"

var _server := {}
var _ball := UiTheme.icon("server_empty", ICON)
var _title := UiTheme.label("", TITLE_SIZE)
var _hammer := UiTheme.icon("hammer", ICON)
var _bars := PopulationBars.new()


func _init() -> void:
	theme_type_variation = "ServerButton"
	custom_minimum_size.y = HEIGHT
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	pressed.connect(func(): chosen.emit(_server))
	var parts := HBoxContainer.new()
	parts.mouse_filter = MOUSE_FILTER_IGNORE
	parts.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	parts.offset_left = 14.0
	parts.offset_right = -22.0
	parts.add_theme_constant_override("separation", 14)
	add_child(parts)
	_title.name = "Title"
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for piece: Control in [_ball, _title, _hammer, _bars]:
		piece.size_flags_vertical = SIZE_SHRINK_CENTER
		parts.add_child(piece)


func show_server(server: Dictionary) -> void:
	_server = server
	var online := int(server["online"])
	var capacity := int(server["capacity"])
	_title.text = server["title"]
	FontCoverage.cover(_title.text)
	_ball.texture = UiTheme.art("server_lively" if online > 0 else "server_empty")
	_hammer.visible = server["building"]
	_bars.fill(online, capacity)
	modulate = FULL_TINT if online >= capacity else Color.WHITE
	tooltip_text = (server["description"] + "\n" + POPULATION % [online, capacity]).strip_edges()
