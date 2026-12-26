# The chat field and history: length, Enter and Esc, what is sent and what is kept.
extends "res://tests/ui/ui_test.gd"

const LIMIT := 220
# What was said sits between two marks that keep its writing direction to itself.
const SAID := "%s: \u2068%s\u2069"

var _hud: Control
var _bar: Control
var _field: LineEdit
var _history: Control


func run() -> void:
	fewest_checks = 42
	_hud = open("res://src/ui/hud.gd")
	await settle()
	_bar = _hud.get_node("Toolbar")
	_field = part(_hud, "ChatField")
	_history = _hud.get_node("ChatHistory")
	_limits_length()
	_enter_focuses_and_sends()
	_escape_closes_one_thing()
	_keeps_the_last_lines()
	await close(_hud)
	await _clicking_elsewhere_leaves_chat()


func _chats() -> Array:
	return net.sent.filter(func(frame): return frame[0] == "chat")


func _limits_length() -> void:
	checks.same(_field.max_length, LIMIT, "the chat field takes %d characters" % LIMIT)
	_field.text = "x".repeat(LIMIT + 50)
	checks.same(_field.text.length(), LIMIT, "longer text is cut to the limit")
	_field.clear()


func _enter_focuses_and_sends() -> void:
	checks.ok(not _hud.is_typing(), "nobody is typing at first")
	press_key(KEY_ENTER)
	checks.ok(_field.has_focus() and _field.is_editing(), "enter focuses the chat field")
	checks.ok(_hud.is_typing(), "typing is reported while the field has focus")
	_field.text = "  Hello there!  "
	press_key(KEY_ENTER)
	checks.same(_chats().back(), ["chat", {"text": "Hello there!"}], "enter sends the trimmed text")
	checks.ok(_field.text == "" and not _field.has_focus(), "sending empties and leaves the field")
	checks.ok(not _hud.is_typing(), "typing ends after sending")
	var sent := _chats().size()
	press_key(KEY_ENTER)
	_field.text = "   "
	press_key(KEY_ENTER)
	checks.same(_chats().size(), sent, "blank text is not sent")
	press(_bar, "Chat")
	checks.ok(_field.has_focus(), "the chat button focuses the field")
	_field.text = "By button"
	press(_bar, "Send")
	checks.same(_chats().back(), ["chat", {"text": "By button"}], "the send button sends")


func _escape_closes_one_thing() -> void:
	press(_bar, "History")
	press_key(KEY_ENTER)
	_field.text = "keep this draft"
	checks.ok(_history.visible and _field.has_focus(), "history is open and the field focused")
	press_key(KEY_ESCAPE)
	checks.ok(not _field.has_focus() and not _field.is_editing(), "escape leaves chat")
	checks.same(_field.text, "keep this draft", "escape keeps unsent chat text")
	checks.ok(_history.visible, "escape leaves chat without closing history")
	press_key(KEY_ESCAPE)
	checks.ok(not _history.visible, "a second escape closes history")
	_hud.show_player_card(8)
	press_key(KEY_ENTER)
	press_key(KEY_ESCAPE)
	checks.ok(not _field.has_focus() and _hud.get_node("PlayerCard").visible,
			"escape leaves chat before closing the player card")
	press_key(KEY_ESCAPE)
	checks.ok(not _hud.get_node("PlayerCard").visible, "a second escape closes the player card")
	press(_bar, "Moods")
	_bar.focus_chat()
	press_key(KEY_ESCAPE)
	checks.ok(not _field.has_focus() and _hud.get_node("Moods").visible,
			"escape leaves chat before closing moods")
	press_key(KEY_ESCAPE)
	checks.ok(not _hud.get_node("Moods").visible, "a second escape closes moods")
	press(_bar, "Help")
	press_key(KEY_ENTER)
	checks.ok(not _field.has_focus(), "enter does not reach the chat behind a window")
	press_key(KEY_ESCAPE)
	checks.ok(not _hud.get_node("Help").visible, "escape closes the window on top")
	_field.clear()


func _clicking_elsewhere_leaves_chat() -> void:
	var hud := open_in_viewport("res://src/ui/hud.gd", Vector2i(1152, 720))
	var view := hud.get_viewport()
	await settle()
	var bar := hud.get_node("Toolbar")
	var field: LineEdit = part(hud, "ChatField")
	var history: Control = hud.get_node("ChatHistory")
	press_key(KEY_ENTER, view)
	field.text = "unsent line"
	click(Vector2(20, 20), view)
	checks.ok(not field.has_focus(), "clicking the world leaves chat")
	checks.same(field.text, "unsent line", "clicking the world keeps unsent text")
	press_key(KEY_ENTER, view)
	_mouse_press(Vector2(20, 20), MOUSE_BUTTON_RIGHT, view)
	checks.ok(not field.has_focus(), "right-clicking the world leaves chat")
	press_key(KEY_ENTER, view)
	_touch(Vector2(20, 20), view)
	checks.ok(not field.has_focus() and field.text == "unsent line",
			"tapping the world leaves chat and keeps unsent text")
	press_key(KEY_ENTER, view)
	_mouse_press(Vector2(20, 20), MOUSE_BUTTON_WHEEL_UP, view)
	checks.ok(field.has_focus(), "scrolling the mouse wheel stays in chat")
	click(center_of(part(bar, "Chat")), view)
	checks.ok(not field.has_focus(), "clicking the chat button again leaves chat")
	checks.same(field.text, "unsent line", "toggling chat off keeps unsent text")
	click(center_of(part(bar, "Chat")), view)
	checks.ok(field.has_focus(), "clicking the chat button focuses chat again")
	click(center_of(part(bar, "History")), view)
	checks.ok(not field.has_focus() and history.visible,
			"clicking another toolbar button leaves chat and works on the first click")
	history.hide()
	press_key(KEY_ENTER, view)
	click(center_of(part(bar, "Send")), view)
	checks.same(_chats().back(), ["chat", {"text": "unsent line"}],
			"clicking send still sends the typed text")
	checks.ok(not field.has_focus() and field.text == "", "send clears and leaves chat")
	press_key(KEY_ENTER, view)
	field.text = "stay"
	hud.show_player_card(8)
	checks.ok(not field.has_focus() and field.text == "stay", "opening a card leaves chat")
	hud.get_node("PlayerCard").hide()
	press_key(KEY_ENTER, view)
	press(bar, "Map")
	checks.ok(not field.has_focus() and field.text == "stay", "opening the map leaves chat")
	await close(hud)


func _mouse_press(at: Vector2, button: MouseButton, viewport: Viewport) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = at
		event.global_position = at
		event.pressed = pressed
		viewport.push_input(event)


func _touch(at: Vector2, viewport: Viewport) -> void:
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = at
		event.pressed = pressed
		viewport.push_input(event)


func _keeps_the_last_lines() -> void:
	var lines: Control = part(_history, "Lines")
	for i in 100:
		game.chat_received.emit(8, "Reichtangle", "line %d" % i)
	var texts := lines.get_children().filter(func(line): return line.visible)
	checks.same(texts.size(), 80, "the history keeps the last 80 lines")
	checks.same(texts.front().text, SAID % ["Reichtangle", "line 20"], "the oldest lines go first")
	checks.same(texts.back().text, SAID % ["Reichtangle", "line 99"], "the newest line is last")
	var markup := "[b]bold[/b] [url]x[/url]"
	game.chat_received.emit(9, "pasta_lover", markup)
	checks.ok(lines.get_children().back() is Label, "chat is shown with a plain label")
	checks.same(lines.get_children().back().text, SAID % ["pasta_lover", markup],
			"markup in chat is shown as typed")
	var names: Label = part(_history, "Names")
	checks.same(names.text, "3 online  •  Guest1, pasta_lover, Reichtangle",
			"the names line lists who is here")
	game.players.erase(9)
	game.player_left.emit(9)
	checks.same(names.text, "2 online  •  Guest1, Reichtangle", "the names line follows who leaves")
