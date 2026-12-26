# A framed window with a title and a close button; its body scrolls when the screen is small.
extends PanelContainer

signal close_requested

const UiTheme := preload("res://src/ui/ui_theme.gd")
const SEPARATION := 12

var body: VBoxContainer
var title: Label
var close: TextureButton
var scroll: ScrollContainer
var width := 0.0

var _column: VBoxContainer
var _header: HBoxContainer
var _room := Vector2.INF


func _init(title_text: String, preferred_width: float, title_size := 25) -> void:
	width = preferred_width
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", SEPARATION)
	add_child(_column)
	_build_header(title_text, title_size)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_column.add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", SEPARATION)
	scroll.add_child(body)
	body.minimum_size_changed.connect(_refit)


# Takes its preferred size, or as much of the room as there is.
func fit(room: Vector2) -> void:
	_room = room
	_refit()


func _build_header(title_text: String, title_size: int) -> void:
	_header = HBoxContainer.new()
	_column.add_child(_header)
	var balance := Control.new()
	balance.custom_minimum_size.x = UiTheme.TOUCH
	_header.add_child(balance)
	title = UiTheme.heading(title_text, title_size)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.clip_text = true
	_header.add_child(title)
	close = UiTheme.round_button("close", "Close", close_requested.emit)
	close.name = "Close"
	_header.add_child(close)


func _refit() -> void:
	var frame := get_theme_stylebox("panel").get_minimum_size()
	var chrome := frame + Vector2(0, _header.get_combined_minimum_size().y + SEPARATION)
	var wanted := Vector2(width - frame.x, body.get_combined_minimum_size().y)
	scroll.custom_minimum_size = wanted.min(_room - chrome).max(Vector2.ZERO)
	reset_size()
