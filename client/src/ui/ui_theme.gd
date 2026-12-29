# The game's look: one Theme built in code from the chrome art and the bundled fonts.
extends RefCounted

const INK := Color("034b78")
const DEEP := Color("0066a4")
const GOLD := Color("ffda58")
const SELECTION := Color("008fd0")
const OUTLINE := Color("043b66")
const HINT := Color("b6edff")
const LOBBY_BLUE := Color("205b96")
const LOBBY_EDGE := Color("2686be")
const STAGE_BLUE := Color("075b9f")
const NOTE_YELLOW := Color("ffdf3f")
const NOTE_INK := Color("4a3200")
const CLEAR := Color.TRANSPARENT
const CHROME := "res://assets/ui/chrome/%s.svg"
const PORTRAITS := "res://assets/ui/portraits/%s.png"
const UPRIGHT := preload("res://assets/fonts/arimo.ttf")
const ITALIC := preload("res://assets/fonts/arimo_italic.ttf")
const Backdrop := preload("res://src/ui/backdrop.gdshader")
# The OpenType tag "wght".
const WEIGHT_AXIS := 0x77676874
const REGULAR := 400
const BOLD := 700
const HEAVY := 0.55
const SMALL_SIZE := 13
const CAPTION_SIZE := 14
const BODY_SIZE := 17
const CARD_TITLE_SIZE := 22
const BUTTON_SIZE := 20
# The smallest side of anything a finger has to hit.
const TOUCH := 44.0
# The gap between the rows of a panel.
const GAP := 10
const BUTTON_STATES := ["normal", "hover", "pressed", "disabled"]
const SIDES := [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]

static var _theme: Theme


static func make() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


# A CanvasLayer or SubViewport above a screen stops the root window's theme from reaching it.
static func adopt(screen: Control) -> void:
	if not screen.has_theme_stylebox("panel", "InsetPanel"):
		screen.theme = make()


static func font(weight: int, italic := false, embolden := 0.0) -> FontVariation:
	var face := FontVariation.new()
	face.base_font = ITALIC if italic else UPRIGHT
	face.variation_opentype = {WEIGHT_AXIS: weight}
	face.variation_embolden = embolden
	return face


static func box(fill: Color, border: Color, radius := 14, width := 2,
		padding := 12) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.corner_detail = 10
	style.set_content_margin_all(padding)
	return style


static func skin(look: String, edge: float, padding: float) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = art(look)
	for side in SIDES:
		style.set_texture_margin(side, edge)
		style.set_content_margin(side, padding)
	return style


static func backdrop() -> ColorRect:
	var rings := ColorRect.new()
	rings.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rings.material = ShaderMaterial.new()
	rings.material.shader = Backdrop
	return rings


static func label(text: String, font_size := BODY_SIZE, variation := "") -> Label:
	var line := Label.new()
	line.text = text
	line.theme_type_variation = variation
	line.add_theme_font_size_override("font_size", font_size)
	return line


static func wrapped(text: String, font_size := BODY_SIZE, variation := "") -> Label:
	var line := label(text, font_size, variation)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return line


static func centered(text: String, font_size := BODY_SIZE, variation := "") -> Label:
	var line := wrapped(text, font_size, variation)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return line


static func heading(text: String, font_size := 25, variation := "Heading") -> Label:
	var title := label(text, font_size, variation)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return title


static func button(text: String, action: Callable, height := 48.0) -> Button:
	var control := Button.new()
	control.text = text
	control.custom_minimum_size.y = height
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	control.pressed.connect(action)
	return control


static func round_button(look: String, tip: String, action: Callable) -> TextureButton:
	var control := TextureButton.new()
	control.texture_normal = art(look)
	control.texture_focused = art("focus")
	control.ignore_texture_size = true
	control.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	control.custom_minimum_size = Vector2(TOUCH, TOUCH)
	control.tooltip_text = tip
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	control.pressed.connect(action)
	return control


static func art(name: String) -> Texture2D:
	return load(CHROME % name)


static func icon(name: String, dimensions: Vector2) -> TextureRect:
	var picture := picture_frame(dimensions)
	picture.texture = art(name)
	return picture


static func field(secret := false, limit := 128) -> LineEdit:
	var input := LineEdit.new()
	input.secret = secret
	input.max_length = limit
	input.context_menu_enabled = not OS.has_feature("web")
	input.custom_minimum_size.y = TOUCH
	if secret:
		input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
	return input


# Whether a face is drawn for this mood.
static func has_portrait(mood: String) -> bool:
	return mood.is_valid_ascii_identifier() and ResourceLoader.exists(PORTRAITS % mood)


static func picture_frame(dimensions: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.custom_minimum_size = dimensions
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


static func illustration(mood: String, dimensions: Vector2) -> TextureRect:
	var picture := picture_frame(dimensions)
	picture.texture = load(PORTRAITS % mood)
	return picture


static func _build() -> Theme:
	var theme := Theme.new()
	theme.default_font = font(REGULAR)
	theme.default_font_size = BODY_SIZE
	_labels(theme)
	_panels(theme)
	_buttons(theme)
	_list_buttons(theme)
	_server_list(theme)
	_menus(theme)
	_notice(theme)
	_line_edits(theme)
	_recovery_codes(theme)
	_check_boxes(theme)
	_bars(theme)
	_scroll_bars(theme)
	_tooltips(theme)
	return theme


static func _set_colors(theme: Theme, names: Array, type: String, color: Color) -> void:
	for name in names:
		theme.set_color(name, type, color)


static func _set_boxes(theme: Theme, states: Array, type: String, style: StyleBox) -> void:
	for state in states:
		theme.set_stylebox(state, type, style.duplicate())


static func _label_look(theme: Theme, type: String, color: Color) -> void:
	theme.set_type_variation(type, "Label")
	theme.set_color("font_color", type, color)


static func _labels(theme: Theme) -> void:
	theme.set_color("font_color", "Label", Color.WHITE)
	_label_look(theme, "Heading", Color.WHITE)
	theme.set_font("font", "Heading", font(BOLD, true, HEAVY))
	theme.set_color("font_outline_color", "Heading", OUTLINE)
	theme.set_constant("outline_size", "Heading", 6)
	_label_look(theme, "InkHeading", INK)
	theme.set_font("font", "InkHeading", font(BOLD, true, HEAVY))
	theme.set_color("font_outline_color", "InkHeading", Color.WHITE)
	theme.set_constant("outline_size", "InkHeading", 2)
	_label_look(theme, "InkLabel", INK)
	_label_look(theme, "HintLabel", HINT)
	_label_look(theme, "KeyLabel", Color("8ce6ff"))
	_label_look(theme, "StatusLabel", Color("ffec99"))
	_label_look(theme, "OnlineLabel", Color("aeefb0"))
	_label_look(theme, "NoticeLabel", Color.BLACK)
	_label_look(theme, "TitleLabel", Color.WHITE)
	theme.set_font("font", "TitleLabel", font(BOLD))


static func _panels(theme: Theme) -> void:
	theme.set_stylebox("panel", "PanelContainer", skin("frame", 25, 22))
	var looks := {
		"CardPanel": skin("frame", 25, 18),
		"InventoryPanel": skin("inventory_frame", 25, 18),
		"NoticePanel": skin("notice_frame", 18, 30),
		"InsetPanel": box(DEEP, Color("009cd4"), 16, 2, 16),
		"RowPanel": box(DEEP, CLEAR, 17, 0, 10),
		"StagePanel": box(STAGE_BLUE, CLEAR, 16, 0, 0),
		"LobbyPanel": box(LOBBY_BLUE, LOBBY_EDGE, 32, 3, 12),
		"BarePanel": StyleBoxEmpty.new(),
	}
	for type in looks:
		theme.set_type_variation(type, "PanelContainer")
		theme.set_stylebox("panel", type, looks[type])


static func _buttons(theme: Theme) -> void:
	for state in BUTTON_STATES:
		theme.set_stylebox(state, "Button", skin("button_" + state, 19, 13))
	theme.set_stylebox("hover_pressed", "Button", skin("button_pressed", 19, 13))
	theme.set_stylebox("focus", "Button", box(CLEAR, GOLD, 17, 2, 0))
	_set_colors(theme, ["font_color", "font_hover_color", "font_pressed_color",
			"font_hover_pressed_color", "font_focus_color"], "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color("b9d3e5"))
	theme.set_font("font", "Button", font(BOLD))
	theme.set_font_size("font_size", "Button", BUTTON_SIZE)
	theme.set_type_variation("TabButton", "Button")
	theme.set_font_size("font_size", "TabButton", CAPTION_SIZE)
	theme.set_type_variation("SocketButton", "Button")
	_set_boxes(theme, BUTTON_STATES + ["hover_pressed", "focus"], "SocketButton",
			StyleBoxEmpty.new())


static func _menus(theme: Theme) -> void:
	theme.set_stylebox("panel", "PopupMenu", box(INK, HINT, 12, 2, 7))
	theme.set_stylebox("hover", "PopupMenu", box(SELECTION, CLEAR, 7, 0, 4))
	theme.set_constant("v_separation", "PopupMenu", int(TOUCH) - BUTTON_SIZE)
	theme.set_color("font_color", "PopupMenu", Color.WHITE)
	theme.set_color("font_hover_color", "PopupMenu", GOLD)


static func _list_buttons(theme: Theme) -> void:
	var chosen := ["pressed", "hover_pressed"]
	theme.set_type_variation("ListButton", "Button")
	theme.set_stylebox("normal", "ListButton", box(DEEP, Color("009bd0"), 18, 1, 12))
	theme.set_stylebox("hover", "ListButton", box(Color("009ad2"), Color("65e7ff"), 18, 2, 12))
	_set_boxes(theme, chosen, "ListButton", box(Color("00578e"), GOLD, 18, 2, 12))
	theme.set_font_size("font_size", "ListButton", 16)
	theme.set_type_variation("TileButton", "Button")
	theme.set_stylebox("normal", "TileButton", box(Color("f8fafb"), Color("b9c7d0"), 9, 2, 4))
	theme.set_stylebox("hover", "TileButton", box(Color("d8f4ff"), Color("05a3d3"), 9, 2, 4))
	theme.set_stylebox("pressed", "TileButton", box(Color("bee8f6"), Color("e4ad27"), 9, 3, 4))
	theme.set_type_variation("WornTile", "TileButton")
	theme.set_stylebox("normal", "WornTile", box(Color("dff3fa"), Color("edb532"), 9, 3, 4))


static func _server_list(theme: Theme) -> void:
	var row := "ServerButton"
	theme.set_type_variation(row, "Button")
	_set_boxes(theme, BUTTON_STATES, row, box(LOBBY_BLUE, LOBBY_EDGE, 29, 3, 0))
	_set_boxes(theme, ["hover", "pressed"], row, box(DEEP, HINT, 29, 3, 0))
	theme.set_stylebox("focus", row, box(CLEAR, GOLD, 29, 3, 0))
	var note := "StickyNote"
	theme.set_type_variation(note, "Button")
	_set_boxes(theme, BUTTON_STATES, note, _paper(NOTE_YELLOW))
	theme.set_stylebox("hover", note, _paper(NOTE_YELLOW.lightened(0.35)))
	theme.set_stylebox("focus", note, box(CLEAR, Color.WHITE, 2, 2, 0))
	_set_colors(theme, ["font_color", "font_hover_color", "font_pressed_color",
			"font_focus_color"], note, NOTE_INK)
	theme.set_font("font", note, font(BOLD, true))
	for bar: Array in [["LitBar", Color("17cc12"), Color("078a08")],
			["UnlitBar", Color("0a4a80"), OUTLINE]]:
		theme.set_type_variation(bar[0], "Panel")
		theme.set_stylebox("panel", bar[0], _leaning(box(bar[1], bar[2], 3, 2, 0)))


static func _paper(colour: Color) -> StyleBoxFlat:
	var sheet := box(colour, CLEAR, 2, 0, 6)
	sheet.shadow_color = Color("04305a80")
	sheet.shadow_size = 5
	sheet.shadow_offset = Vector2(3, 5)
	return sheet


static func _leaning(style: StyleBoxFlat) -> StyleBoxFlat:
	style.skew = Vector2(0.12, 0.0)
	return style


static func _notice(theme: Theme) -> void:
	var type := "NoticeButton"
	theme.set_type_variation(type, "Button")
	var tints := {"normal": 1.0, "hover": 1.08, "pressed": 0.93, "hover_pressed": 0.93}
	for state in tints:
		var style := skin("notice_button", 20, 16)
		style.modulate_color = Color(tints[state], tints[state], tints[state])
		theme.set_stylebox(state, type, style)
	theme.set_stylebox("focus", type, box(CLEAR, Color.WHITE, 16, 2, 0))
	theme.set_font("font", type, font(REGULAR))


static func _line_edits(theme: Theme) -> void:
	theme.set_stylebox("normal", "LineEdit", box(Color("055688"), Color("00b8e5"), 18, 2, 14))
	theme.set_stylebox("read_only", "LineEdit", box(DEEP, INK, 18, 2, 14))
	theme.set_stylebox("focus", "LineEdit", box(CLEAR, GOLD, 18, 2, 14))
	_set_colors(theme, ["font_color", "caret_color", "font_selected_color"], "LineEdit",
			Color.WHITE)
	theme.set_color("font_placeholder_color", "LineEdit", Color("9ddcf2"))
	theme.set_color("selection_color", "LineEdit", SELECTION)
	theme.set_type_variation("ChatField", "LineEdit")
	_set_boxes(theme, ["normal", "focus"], "ChatField", StyleBoxEmpty.new())
	theme.set_color("selection_color", "ChatField", Color("087da8"))
	theme.set_font_size("font_size", "ChatField", 19)


static func _recovery_codes(theme: Theme) -> void:
	var type := "RecoveryCodes"
	theme.set_type_variation(type, "TextEdit")
	_set_boxes(theme, ["normal", "read_only"], type, box(LOBBY_BLUE, LOBBY_EDGE, 22, 3, 16))
	theme.set_stylebox("focus", type, box(CLEAR, GOLD, 22, 2, 16))
	_set_colors(theme, ["font_color", "font_readonly_color", "font_selected_color"], type,
			Color.WHITE)
	theme.set_color("selection_color", type, SELECTION)
	theme.set_color("current_line_color", type, CLEAR)
	theme.set_constant("line_spacing", type, 6)
	theme.set_font_size("font_size", type, 18)


static func _check_boxes(theme: Theme) -> void:
	var type := "CheckBox"
	_set_boxes(theme, ["normal", "pressed", "disabled"], type, box(CLEAR, CLEAR, 12, 0, 8))
	_set_boxes(theme, ["hover", "hover_pressed"], type, box(Color("205b9655"), CLEAR, 12, 0, 8))
	theme.set_stylebox("focus", type, box(CLEAR, GOLD, 12, 2, 8))
	theme.set_icon("unchecked", type, art("checkbox_unchecked"))
	theme.set_icon("checked", type, art("checkbox_checked"))
	theme.set_constant("h_separation", type, 10)
	theme.set_font("font", type, font(REGULAR))
	theme.set_font_size("font_size", type, BODY_SIZE)
	_set_colors(theme, ["font_color", "font_hover_color", "font_pressed_color",
			"font_hover_pressed_color", "font_focus_color"], type, Color.WHITE)


static func _bars(theme: Theme) -> void:
	theme.set_stylebox("background", "ProgressBar", box(LOBBY_BLUE, LOBBY_EDGE, 10, 2, 0))
	theme.set_stylebox("fill", "ProgressBar", box(Color("36dbec"), Color("b4fcff"), 10, 0, 0))
	theme.set_type_variation("LoadingBar", "ProgressBar")
	theme.set_stylebox("background", "LoadingBar", box(LOBBY_BLUE, LOBBY_EDGE, 0, 4, 0))
	theme.set_stylebox("fill", "LoadingBar", box(Color.WHITE, CLEAR, 0, 0, 0))
	theme.set_stylebox("track", "GameSlider", box(Color("055688"), Color("00b8e5"), 8, 2, 0))
	theme.set_stylebox("fill", "GameSlider", box(Color("36dbec"), Color("00b8e5"), 8, 2, 0))
	theme.set_stylebox("knob", "GameSlider", box(Color.WHITE, INK, 14, 3, 0))
	theme.set_stylebox("focus", "GameSlider", box(CLEAR, GOLD, 16, 2, 0))


static func _scroll_bars(theme: Theme) -> void:
	for bar in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", bar, box(Color("006195"), Color("008fc1"), 8, 1, 7))
		theme.set_stylebox("scroll_focus", bar, StyleBoxEmpty.new())
		_set_boxes(theme, ["grabber", "grabber_highlight", "grabber_pressed"], bar,
				box(Color("02b2dd"), Color("044f7d"), 7, 2, 7))


static func _tooltips(theme: Theme) -> void:
	theme.set_stylebox("panel", "TooltipPanel", box(INK, Color("91eaf8"), 9, 2, 9))
	theme.set_color("font_color", "TooltipLabel", Color.WHITE)
	theme.set_font_size("font_size", "TooltipLabel", CAPTION_SIZE)
