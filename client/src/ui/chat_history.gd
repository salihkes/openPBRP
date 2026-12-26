# The chat history window: who is here and the last lines said.
extends "res://src/ui/window.gd"

const FontCoverage := preload("res://src/ui/font_coverage.gd")
const MAX_LINES := 80
const WIDTH := 410.0
const LOG_HEIGHT := 114.0
const EMPTY := "Say hello!\nYour conversation will appear here."
const HINT := "Enter to talk  •  Esc to close"

var _names: Label
var _lines: VBoxContainer
var _scroll_bar: VScrollBar
var _empty: Label


func _init() -> void:
	super("CHAT HISTORY", WIDTH, 23)
	body.add_theme_constant_override("separation", UiTheme.GAP)
	_names = UiTheme.heading("", UiTheme.SMALL_SIZE, "HintLabel")
	_names.name = "Names"
	_names.clip_text = true
	_names.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(_names)
	body.add_child(_build_log())
	body.add_child(UiTheme.heading(HINT, UiTheme.SMALL_SIZE, "HintLabel"))


func add_line(text: String) -> void:
	FontCoverage.cover(text)
	_empty.hide()
	_lines.add_child(UiTheme.wrapped(text))
	if _lines.get_child_count() > MAX_LINES + 1:
		_lines.get_child(1).free()


func set_names(names: Array) -> void:
	_names.text = "%d online  •  %s" % [names.size(), ", ".join(names)]
	FontCoverage.cover(_names.text)


func _build_log() -> Control:
	var inset := PanelContainer.new()
	inset.theme_type_variation = "InsetPanel"
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = LOG_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inset.add_child(scroll)
	_scroll_bar = scroll.get_v_scroll_bar()
	_scroll_bar.changed.connect(_follow)
	_lines = VBoxContainer.new()
	_lines.name = "Lines"
	_lines.size_flags_horizontal = SIZE_EXPAND_FILL
	_lines.add_theme_constant_override("separation", 8)
	scroll.add_child(_lines)
	_empty = UiTheme.wrapped(EMPTY)
	_lines.add_child(_empty)
	return inset


func _follow() -> void:
	_scroll_bar.value = _scroll_bar.max_value
