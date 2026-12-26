# Paint (V): a colour from the swatches or typed exactly paints the selection and clicked parts.
extends "res://plugins/build/tools/tool.gd"

const Palette := preload("res://plugins/build/palette.gd")
const UiTheme := preload("res://src/ui/ui_theme.gd")
const SWATCH := 26.0
const SWATCH_GAP := 3
const PREVIEW_HEIGHT := 30.0
const PICK_TIP := "Take the colour of the part under the pointer (R)"
const PICK_ICON := 22.0
const HUE_DEGREES := 360.0
const PERCENT := 100.0

# The colour to paint with, or null before one is chosen.
var chosen: Variant = null

var _preview: Panel
var _rgb: Array[LineEdit] = []
var _hsv: Array[LineEdit] = []


func _init(owner: Node) -> void:
	super(owner)
	name = "paint"
	title = "Paint"
	key = KEY_V
	tint = Color8(255, 0, 0)


func build(into: VBoxContainer) -> void:
	into.add_child(_swatches())
	_preview = Panel.new()
	_preview.custom_minimum_size.y = PREVIEW_HEIGHT
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pick := Widgets.icon_button("pick_color", PICK_TIP, Widgets.ROW_HEIGHT, PICK_ICON)
	pick.pressed.connect(_pick)
	var line := HBoxContainer.new()
	line.add_child(_preview)
	line.add_child(pick)
	into.add_child(line)
	_rgb = _add_triple(into, "RGB", "Rgb", _set_channel)
	_hsv = _add_triple(into, "HSV", "Hsv", _set_hsv)
	_show_chosen()


func refresh() -> void:
	if chosen != null:
		return
	var shared: Variant = editor.common(func(part): return part["color"])
	if shared != null:
		_show(shared)


func picked() -> void:
	_paint()


func key_pressed(code: Key) -> bool:
	if code != KEY_R:
		return false
	_pick()
	return true


func _swatches() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = Palette.COLUMNS
	grid.add_theme_constant_override("h_separation", SWATCH_GAP)
	grid.add_theme_constant_override("v_separation", SWATCH_GAP)
	for swatch: String in Palette.SWATCHES:
		grid.add_child(_swatch(Color(swatch)))
	return grid


func _swatch(color: Color) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(SWATCH, SWATCH)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.tooltip_text = "%d, %d, %d" % [color.r8, color.g8, color.b8]
	button.add_theme_stylebox_override("normal", UiTheme.box(color, UiTheme.INK, 5, 1, 0))
	button.add_theme_stylebox_override("hover", UiTheme.box(color, Color.WHITE, 5, 2, 0))
	button.add_theme_stylebox_override("pressed", UiTheme.box(color, UiTheme.GOLD, 5, 3, 0))
	button.pressed.connect(choose.bind(color))
	return button


# Takes a colour to paint with and paints the selection with it.
func choose(color: Color) -> void:
	chosen = Color(color.r, color.g, color.b)
	_show_chosen()
	_paint()


func _paint() -> void:
	if chosen != null:
		editor.alter(func(part): part["color"] = chosen)


func _pick() -> void:
	var part: Dictionary = editor.pointed_part()
	if not part.is_empty():
		chosen = part["color"]
		_show_chosen()


func _show_chosen() -> void:
	_show(_base())


func _show(color: Color) -> void:
	_preview.add_theme_stylebox_override("panel", UiTheme.box(color, UiTheme.INK, 8, 2, 0))
	var channels := [color.r8, color.g8, color.b8]
	var wheel := [color.h * HUE_DEGREES, color.s * PERCENT, color.v * PERCENT]
	for i in TRIPLE:
		Widgets.set_number(_rgb[i], float(channels[i]))
		Widgets.set_number(_hsv[i], roundf(wheel[i]))


func _base() -> Color:
	return chosen if chosen != null else Parts.DEFAULT_COLOR


func _set_channel(value: float, index: int) -> void:
	var color := _base()
	color[index] = _channel(value)
	choose(color)


# Hue in degrees, saturation and value in percent.
func _set_hsv(value: float, index: int) -> void:
	var color := _base()
	var wheel := [color.h, color.s, color.v]
	wheel[index] = clampf(value / (HUE_DEGREES if index == 0 else PERCENT), 0.0, 1.0)
	choose(Color.from_hsv(wheel[0], wheel[1], wheel[2]))
