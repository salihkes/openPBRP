# The small controls the tools' option windows are made of, in the game's own theme.
extends RefCounted

const UiTheme := preload("res://src/ui/ui_theme.gd")
const GameSlider := preload("res://src/ui/slider.gd")
const IconShader := preload("res://plugins/build/icon.gdshader")
const ICONS := "res://plugins/build/icons/%s.svg"
const ROW_HEIGHT := 40.0
const FIELD_WIDTH := 76.0
const CAPTION_SIZE := 13
const LABEL_SIZE := 15
const GAP := 6
const DIGITS := 3


# A named line: the name on the left, its controls on the right.
static func row(text: String, controls: Array) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", GAP)
	var name := UiTheme.label(text, LABEL_SIZE)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name)
	for control: Control in controls:
		line.add_child(control)
	return line


static func caption(text: String) -> Label:
	var line := UiTheme.wrapped(text, CAPTION_SIZE, "HintLabel")
	line.custom_minimum_size.x = 120.0
	return line


# Buttons of which one is down. on_pick gets the index of the one pressed.
static func choices(options: Array, on_pick: Callable, columns := 0) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns if columns > 0 else options.size()
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	var group := ButtonGroup.new()
	for i in options.size():
		var option := toggle(options[i], "TabButton")
		option.button_group = group
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.pressed.connect(on_pick.bind(i))
		grid.add_child(option)
	return grid


# Presses the option at index without telling on_pick; a negative index leaves none down.
static func set_choice(grid: GridContainer, index: int) -> void:
	for i in grid.get_child_count():
		(grid.get_child(i) as Button).set_pressed_no_signal(i == index)


static func toggle(text: String, variation: String) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.theme_type_variation = variation
	button.custom_minimum_size.y = ROW_HEIGHT
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button


# A field for one number. on_change gets the number once the player confirms it with Enter
# or leaves the field; anything that is not a number puts back what was there.
static func number_field(on_change: Callable) -> LineEdit:
	var field := UiTheme.field(false, 12)
	field.custom_minimum_size = Vector2(FIELD_WIDTH, ROW_HEIGHT)
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.add_theme_font_size_override("font_size", LABEL_SIZE)
	field.set_meta("shown", "")
	field.text_submitted.connect(func(_text): field.release_focus())
	field.focus_exited.connect(_read_number.bind(field, on_change))
	return field


# Shows a number in a field, or leaves it blank for null (the selection disagrees).
static func set_number(field: LineEdit, value: Variant) -> void:
	if field.has_focus():
		return
	field.text = "" if value == null else written(value)
	field.set_meta("shown", field.text)


# A number as a builder reads it: at most three decimals and no trailing zeros.
static func written(value: float) -> String:
	var text := ("%.*f" % [DIGITS, value]).rstrip("0").rstrip(".")
	return "0" if text in ["", "-0"] else text


static func _read_number(field: LineEdit, on_change: Callable) -> void:
	var text := field.text.strip_edges().replace(",", ".")
	if text == field.get_meta("shown"):
		return
	if not text.is_valid_float() or not is_finite(text.to_float()):
		field.text = field.get_meta("shown")
		return
	field.set_meta("shown", text)
	on_change.call(text.to_float())


static func slider(lowest: float, highest: float, stride: float) -> Range:
	var control: Range = GameSlider.new(lowest, highest, stride)
	control.custom_minimum_size = Vector2(120.0, ROW_HEIGHT)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.focus_mode = Control.FOCUS_NONE
	return control


# A picture from the plugin's icons folder, drawn in one colour.
static func icon(name: String, side: float, tint := Color.WHITE) -> TextureRect:
	var picture := UiTheme.picture_frame(Vector2.ZERO)
	picture.custom_minimum_size = Vector2(side, side)
	picture.texture = load(ICONS % name)
	picture.material = ShaderMaterial.new()
	picture.material.shader = IconShader
	picture.material.set_shader_parameter("tint", tint)
	return picture


# One of the game's glossy buttons with nothing on it but an icon; its name is in the tooltip.
static func icon_button(name: String, tip: String, side: float, icon_side: float) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(side, side)
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var picture := icon(name, icon_side)
	picture.name = "Icon"
	button.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE,
			roundi((side - icon_side) * 0.5))
	return button
