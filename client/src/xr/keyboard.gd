# A floating keyboard that types into a text field of the interface panel.
extends "res://src/xr/surface.gd"

enum {SHIFT_OFF, SHIFT_ONCE, SHIFT_LOCKED, SHIFT_STATES}

const Layouts := preload("res://src/xr/keyboard_layouts.gd")
const UiTheme := preload("res://src/ui/ui_theme.gd")
const PIXELS := Vector2i(1024, 432)
const METRES := Vector2(0.8, 0.3375)
const DISTANCE := 0.75
const DROP := 0.45
const TILT := deg_to_rad(35.0)
const MARGIN := 14
const GAP := 6
const CORNER := 18
const KEY_CORNER := 10
const KEY_FONT := 27
const WORD_FONT := 20
const PREVIEW_FONT := 24
const CARET := "|"
const HIDDEN_LETTER := "•"
const PRESS_THEN_RELEASE := [true, false]
const KEY_STATES := ["normal", "hover", "pressed", "hover_pressed"]
const FRAME_FILL := Color(UiTheme.INK, 0.94)
const WORKING_FILL := Color("04395c")
const PREVIEW_NAME := "Preview"

var _target: LineEdit
var _layout := 0
var _shift := SHIFT_OFF
var _symbols := false
var _pages := {}
var _shift_keys := {}
var _shown_page := ""
var _board := Control.new()
var _preview := Label.new()
var _key_styles := _styles(UiTheme.DEEP)
var _working_styles := _styles(WORKING_FILL)
var _key_font := UiTheme.font(UiTheme.BOLD)


func _init() -> void:
	super(PIXELS, METRES)
	tilt = TILT
	var frame := PanelContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_theme_stylebox_override("panel", _box(FRAME_FILL, UiTheme.SELECTION, CORNER, MARGIN))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", GAP)
	_preview.name = PREVIEW_NAME
	_preview.clip_text = true
	_preview.add_theme_font_override("font", UiTheme.font(UiTheme.REGULAR))
	_preview.add_theme_font_size_override("font_size", PREVIEW_FONT)
	_preview.add_theme_color_override("font_color", Color.WHITE)
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_preview)
	column.add_child(_board)
	frame.add_child(column)
	viewport.add_child(frame)
	_show_page()


# Appears before the head, which is given in the play space, ready to type into field.
func open(field: LineEdit, head: Transform3D) -> void:
	_aim_at(field)
	if visible:
		return
	stand_before(head, DISTANCE, DROP)
	set_shown(true)


func close() -> void:
	if not visible:
		return
	set_shown(false)
	if is_instance_valid(_target) and _target.has_focus():
		_target.release_focus()
	_aim_at(null)


# Presses a key by what is written in the layouts: a character or a working key's name.
func strike(key: String) -> void:
	match key:
		Layouts.SHIFT:
			_shift = (_shift + 1) % SHIFT_STATES
		Layouts.SYMBOLS, Layouts.LETTERS:
			_symbols = not _symbols
		Layouts.NEXT:
			_layout = (_layout + 1) % Layouts.LAYOUTS.size()
		Layouts.HIDE:
			close()
		Layouts.BACK:
			_send(KEY_BACKSPACE)
		Layouts.ENTER:
			_send(KEY_ENTER)
		Layouts.LEFT:
			_send(KEY_LEFT)
		Layouts.RIGHT:
			_send(KEY_RIGHT)
		Layouts.SPACE:
			_send(KEY_NONE, " ")
		_:
			_send(KEY_NONE, key)
			_shift = SHIFT_OFF if _shift == SHIFT_ONCE else _shift
	_show_page()


func _aim_at(field: LineEdit) -> void:
	if is_instance_valid(_target) and _target.text_changed.is_connected(_on_text_changed):
		_target.text_changed.disconnect(_on_text_changed)
	_target = field
	if field != null:
		field.text_changed.connect(_on_text_changed)
	_show_text()


func _on_text_changed(_text: String) -> void:
	_show_text()


# Types as a real keyboard would, so the field treats it no differently.
func _send(keycode: Key, text := "") -> void:
	if not _is_ready_to_type():
		return
	var window := _target.get_viewport()
	for down: bool in PRESS_THEN_RELEASE:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.unicode = text.unicode_at(0) if text != "" else 0
		event.pressed = down
		window.push_input(event)
	_show_text()


# A field that lost the focus, as after sending a chat line, is taken up again.
func _is_ready_to_type() -> bool:
	if not is_instance_valid(_target) or not _target.is_visible_in_tree():
		close()
		return false
	if not _target.has_focus():
		_target.grab_focus()
	if not _target.is_editing():
		_target.edit()
	return true


func _show_text() -> void:
	if not is_instance_valid(_target):
		_preview.text = ""
		return
	var text := _target.text
	if _target.secret:
		text = HIDDEN_LETTER.repeat(text.length())
	var caret := clampi(_target.caret_column, 0, text.length())
	_preview.text = text.left(caret) + CARET + text.substr(caret)


func _layer() -> String:
	if _symbols:
		return Layouts.SYMBOL
	return Layouts.LOWER if _shift == SHIFT_OFF else Layouts.UPPER


func _show_page() -> void:
	var layer := _layer()
	var name := layer if _symbols else "%d %s" % [_layout, layer]
	if not _pages.has(name):
		_pages[name] = _build_page(name, layer)
	if _shown_page != name and _pages.has(_shown_page):
		_pages[_shown_page].hide()
	_shown_page = name
	_pages[name].show()
	if _shift_keys.has(name):
		var style: StyleBox = _working_styles[2 if _shift == SHIFT_LOCKED else 0]
		_shift_keys[name].add_theme_stylebox_override("normal", style)


func _build_page(name: String, layer: String) -> Control:
	var layout: Dictionary = Layouts.LAYOUTS[_layout]
	var rows: Array = Layouts.SYMBOL_ROWS if _symbols else layout[layer]
	var foot: Array = Layouts.SYMBOL_FOOT if _symbols else Layouts.LETTER_FOOT
	var page := VBoxContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", GAP)
	for row: Array in rows + [foot]:
		var line := HBoxContainer.new()
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		line.add_theme_constant_override("separation", GAP)
		for key in _keys_of(row):
			line.add_child(_key(name, key, layout))
		page.add_child(line)
	_board.add_child(page)
	return page


static func _keys_of(row: Array) -> Array:
	var keys := []
	for run: String in row:
		if run in Layouts.WORKING:
			keys.append(run)
		else:
			keys.append_array(run.split(""))
	return keys


func _key(page: String, key: String, layout: Dictionary) -> Button:
	var working := key in Layouts.WORKING
	var button := Button.new()
	button.text = _caption(key, layout) if working else key
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.size_flags_stretch_ratio = Layouts.WIDTHS.get(key, 1.0)
	button.clip_text = true
	button.add_theme_font_override("font", _key_font)
	var font_size := WORD_FONT if button.text.length() > 1 else KEY_FONT
	button.add_theme_font_size_override("font_size", font_size)
	var styles: Array = _working_styles if working else _key_styles
	for state in KEY_STATES.size():
		button.add_theme_stylebox_override(KEY_STATES[state], styles[mini(state, 2)])
	for colour: String in ["font_color", "font_hover_color", "font_focus_color"]:
		button.add_theme_color_override(colour, Color.WHITE)
	button.add_theme_color_override("font_pressed_color", UiTheme.INK)
	button.add_theme_color_override("font_hover_pressed_color", UiTheme.INK)
	button.button_down.connect(strike.bind(key))
	if key == Layouts.SHIFT:
		_shift_keys[page] = button
	return button


func _caption(key: String, layout: Dictionary) -> String:
	if key == Layouts.NEXT:
		var after: Dictionary = Layouts.LAYOUTS[(_layout + 1) % Layouts.LAYOUTS.size()]
		return after[Layouts.TAG]
	return Layouts.ARROWS.get(key, layout[Layouts.LABELS].get(key, key))


# Resting, under the laser, and held down.
static func _styles(fill: Color) -> Array:
	return [
		_box(fill, UiTheme.OUTLINE, KEY_CORNER, 0),
		_box(UiTheme.SELECTION, UiTheme.HINT, KEY_CORNER, 0),
		_box(UiTheme.GOLD, Color.WHITE, KEY_CORNER, 0),
	]


static func _box(fill: Color, border: Color, radius: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(padding)
	return style
