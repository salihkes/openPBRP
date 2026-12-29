# The bottom toolbar: the old bar's art, cut into pieces that rearrange on narrow screens.
extends Control

signal chosen(what: String)
signal message_submitted(text: String)

const UiTheme := preload("res://src/ui/ui_theme.gd")
const FontCoverage := preload("res://src/ui/font_coverage.gd")
const ART := preload("res://assets/ui/toolbar/toolbar.svg")
const HEIGHT := 79.0
const FULL_WIDTH := 1000.0
# The art's empty rows above the bar's top edge.
const BORDER := 9.0
const PITCH := 52.0
const SOCKET := Rect2(4, 11, 44, 44)
const HIT_TOP := 12.0
const CAP_LEFT := Vector2(0, 26)
const GROUP_LEFT := Vector2(26, 234)
const CHAT := Vector2(234, 759)
const GROUP_RIGHT := Vector2(759, 967)
const CAP_RIGHT := Vector2(967, 1000)
const FILLER := Vector2(235, 239)
const CHAT_MARGINS := Vector2i(36, 56)
const CHAT_MIN := 240.0
const FIELD_INSET := Vector2(28, 57)
const SEND_INSET := 26.0
const MESSAGE_LIMIT := 220
const MIN_SCALE := UiTheme.TOUCH / PITCH
const BUTTONS := [
	["history", 52, "Chat history"],
	["moods", 104, "Moods"],
	["card", 156, "Player card and inventory"],
	["chat", 208, "Chat"],
	["map", 785, "Galactic map"],
	["players", 837, "Players"],
	["home", 889, "Go home"],
	["help", 941, "How to play"],
]
const FACES := [
	[Vector2(104, 43), "eyes", 43.0],
	[Vector2(156, 44), "neutral", 43.0],
	[Vector2(830, 42), "neutral", 31.0],
	[Vector2(843, 47), "happy", 31.0],
]

var chat_field: LineEdit

var _canvas: Control
# What a button does -> the button.
var _buttons := {}
var _cap_left: NinePatchRect
var _left: NinePatchRect
var _chat: NinePatchRect
var _right: NinePatchRect
var _cap_right: NinePatchRect
var _filler: NinePatchRect
var _hover_glow := _glow(Color(0.55, 0.95, 1.0, 0.16))
var _press_glow := _glow(Color(0.0, 0.12, 0.25, 0.22))


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_canvas = Control.new()
	_canvas.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_canvas)
	_cap_left = _piece(CAP_LEFT)
	_left = _piece(GROUP_LEFT)
	_chat = _piece(CHAT)
	_right = _piece(GROUP_RIGHT)
	_cap_right = _piece(CAP_RIGHT)
	_filler = _piece(FILLER)
	_chat.patch_margin_left = CHAT_MARGINS.x
	_chat.patch_margin_right = CHAT_MARGINS.y
	for face in FACES:
		_add_face(face[0], face[1], face[2])
	_build_chat()
	for spec in BUTTONS:
		_add_button(spec[0], spec[1], spec[2])
	resized.connect(_layout)
	_layout()


# Where the bar's top edge is, measured down from the top of the screen.
func top() -> float:
	return _canvas.position.y + BORDER * _canvas.scale.y


# Where the bar's first button begins, measured from the left of the screen.
func left() -> float:
	return _left.position.x * _canvas.scale.x


# Changes what a button is called.
func rename(what: String, tip: String) -> void:
	_buttons[what].tooltip_text = tip


func focus_chat() -> void:
	chat_field.grab_focus()
	chat_field.edit()


func leave_chat() -> void:
	if chat_field.is_editing():
		chat_field.unedit()
	chat_field.release_focus()


# True when a point in viewport coordinates lies on the chat bar or its button.
func owns_chat_point(at: Vector2) -> bool:
	return _chat.get_global_rect().has_point(at) or _buttons["chat"].get_global_rect().has_point(at)


func _piece(span: Vector2) -> NinePatchRect:
	var piece := NinePatchRect.new()
	piece.texture = ART
	piece.region_rect = Rect2(span.x, 0, span.y - span.x, HEIGHT)
	piece.size = piece.region_rect.size
	piece.mouse_filter = MOUSE_FILTER_STOP
	_canvas.add_child(piece)
	return piece


func _piece_at(x: float) -> NinePatchRect:
	return _left if x < CHAT.x else _right


func _add_face(center: Vector2, mood: String, side: float) -> void:
	var piece := _piece_at(center.x)
	var picture := UiTheme.illustration(mood, Vector2.ONE * side)
	picture.size = picture.custom_minimum_size
	picture.position = center - Vector2(piece.region_rect.position.x, 0) - picture.size * 0.5
	piece.add_child(picture)


func _socket_button(what: String, tip: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = what.capitalize()
	button.theme_type_variation = "SocketButton"
	button.size = Vector2(PITCH, HEIGHT - HIT_TOP)
	button.tooltip_text = tip
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.focus_mode = FOCUS_NONE
	button.pressed.connect(action)
	button.draw.connect(_draw_glow.bind(button))
	return button


func _add_button(what: String, x: float, tip: String) -> void:
	var piece := _piece_at(x)
	var button := _socket_button(what, tip, _choose.bind(what))
	button.position = Vector2(x - piece.region_rect.position.x - PITCH * 0.5, HIT_TOP)
	piece.add_child(button)
	_buttons[what] = button


func _build_chat() -> void:
	chat_field = LineEdit.new()
	chat_field.name = "ChatField"
	chat_field.theme_type_variation = "ChatField"
	chat_field.max_length = MESSAGE_LIMIT
	chat_field.context_menu_enabled = not OS.has_feature("web")
	chat_field.caret_blink = true
	chat_field.text_submitted.connect(_submit)
	chat_field.text_changed.connect(FontCoverage.cover)
	_chat.add_child(chat_field)
	chat_field.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	chat_field.offset_left = FIELD_INSET.x
	chat_field.offset_right = -FIELD_INSET.y
	chat_field.offset_top = HIT_TOP + 4.0
	var send := _socket_button("send", "Send message", _send_typed)
	_chat.add_child(send)
	send.set_anchors_preset(PRESET_TOP_RIGHT)
	send.position = Vector2(_chat.size.x - SEND_INSET - PITCH * 0.5, HIT_TOP)


func _draw_glow(button: Button) -> void:
	match button.get_draw_mode():
		BaseButton.DRAW_HOVER:
			button.draw_style_box(_hover_glow, SOCKET)
		BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED:
			button.draw_style_box(_press_glow, SOCKET)


func _glow(color: Color) -> StyleBoxFlat:
	return UiTheme.box(color, UiTheme.CLEAR, int(SOCKET.size.x * 0.5), 0, 0)


func _choose(what: String) -> void:
	if what != "chat":
		chosen.emit(what)
		return
	if chat_field.has_focus():
		leave_chat()
	else:
		focus_chat()


func _send_typed() -> void:
	_submit(chat_field.text)


func _submit(text: String) -> void:
	text = text.strip_edges()
	chat_field.clear()
	chat_field.release_focus()
	if text != "":
		message_submitted.emit(text)


# Wide screens show the art as drawn, shrunk to fit; the buttons never shrink below a
# finger's width, so on narrower screens the chat field gives way and then takes its own row.
func _layout() -> void:
	var zoom := clampf(size.x / FULL_WIDTH, MIN_SCALE, 1.0)
	var fixed := FULL_WIDTH - _chat.region_rect.size.x
	var rows := 1
	if size.x / zoom >= fixed + CHAT_MIN:
		_one_row(size.x / zoom, fixed)
	else:
		rows = 2
		zoom = minf(zoom, size.x / (_left.size.x + _right.size.x))
		_two_rows(size.x / zoom)
	_canvas.scale = Vector2.ONE * zoom
	_canvas.position.y = size.y - (HEIGHT * rows - BORDER * (rows - 1)) * zoom


func _one_row(room: float, fixed: float) -> void:
	_chat.size.x = minf(_chat.region_rect.size.x, room - fixed)
	var x := (room - fixed - _chat.size.x) * 0.5
	for piece in [_cap_left, _left, _chat, _right, _cap_right]:
		piece.show()
		piece.position = Vector2(x, 0)
		x += piece.size.x
	_filler.hide()


func _two_rows(room: float) -> void:
	_cap_left.hide()
	_cap_right.hide()
	_chat.position = Vector2.ZERO
	_chat.size.x = room
	var row := HEIGHT - BORDER
	_left.position = Vector2(0, row)
	_right.position = Vector2(room - _right.size.x, row)
	_filler.show()
	_filler.position = Vector2(_left.size.x, row)
	_filler.size.x = room - _left.size.x - _right.size.x
