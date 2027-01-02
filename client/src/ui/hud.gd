# The in-world interface: toolbar, chat, moods, player card, players, help, settings, notices.
extends Control

signal map_requested
signal vr_requested
signal reconnect_requested
signal left

const UiTheme := preload("res://src/ui/ui_theme.gd")
const Looks := preload("res://src/ui/looks.gd")
const Toolbar := preload("res://src/ui/toolbar.gd")
const ChatHistory := preload("res://src/ui/chat_history.gd")
const MoodMenu := preload("res://src/ui/mood_menu.gd")
const PlayerCard := preload("res://src/ui/player_card.gd")
const PlayerList := preload("res://src/ui/player_list.gd")
const Help := preload("res://src/ui/help.gd")
const Teleport := preload("res://src/ui/teleport.gd")
const SettingsWindow := preload("res://src/ui/settings_window.gd")
const ServerNotice := preload("res://src/ui/server_notice.gd")
const DownloadCard := preload("res://src/ui/download_card.gd")
const TilePainter := preload("res://src/ui/tile_painter.gd")
const EDGE := 8.0
const HISTORY_AT := Vector2(18, 18)
const CORNER := 16.0
const MOOD_INSET := 6.0
# Below this width the chat history and the corner's windows cannot sit side by side.
const CROWDED_WIDTH := 810.0
# Below this height the corner's windows cannot sit one under the other.
const STACKING_HEIGHT := 460.0
const SHADE := Color(0.01, 0.08, 0.18, 0.28)
const LOST := "The connection has been lost.\nThank you for playing %s.\nSee you soon!"
const HOME_COMMAND := "/home"
const TELEPORT_TIP := "Teleport"
const KICK := "kick"
const POINTER_BUTTONS := [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
# The two marks keep what was said in its own writing direction, apart from the speaker's name.
const SAID := "%s: \u2068%s\u2069"

var _toolbar: Control
var _history: PanelContainer
var _corner: VBoxContainer
var _corner_windows: BoxContainer
var _vr_button: Button
var _downloads: PanelContainer
var _players: PanelContainer
var _moods: PanelContainer
var _card: HBoxContainer
var _shade: ColorRect
var _help: PanelContainer
var _teleport: PanelContainer
var _settings: PanelContainer
var _notice: Control
var _card_at := Vector2.INF


func _ready() -> void:
	UiTheme.adopt(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_build_bar()
	_build_corner()
	_build_floating()
	_build_dialogs()
	_listen_to_game()
	resized.connect(_layout)
	_refresh_people()
	_layout()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel") and _close_topmost():
		get_viewport().set_input_as_handled()
	elif _leaves_typing(event):
		_leave_text(_focused_text())


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _notice.visible or _shade.visible:
		return
	if event.is_action_pressed("chat_focus"):
		_moods.hide()
		_toolbar.focus_chat()
	elif event.is_action_pressed("toggle_players"):
		_toggle(_players)
	else:
		return
	get_viewport().set_input_as_handled()


func set_vr_available(available: bool) -> void:
	_vr_button.visible = available


func show_player_card(id: int) -> void:
	_close_dialogs()
	_toolbar.leave_chat()
	_moods.hide()
	_card.show_player(id)
	_layout()


# True while the player is typing, so the keys that move the countryball are left alone.
func is_typing() -> bool:
	return _focused_text() != null


func _focused_text() -> Control:
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or not is_ancestor_of(focused):
		return null
	return focused if focused is LineEdit or focused is TextEdit else null


func _leaves_typing(event: InputEvent) -> bool:
	var focused := _focused_text()
	if focused == null:
		return false
	var at := _press_position(event)
	if at == Vector2.INF or focused.get_global_rect().has_point(at):
		return false
	return focused != _toolbar.chat_field or not _toolbar.owns_chat_point(at)


func _leave_text(control: Control) -> void:
	if control is LineEdit and control.is_editing():
		control.unedit()
	control.release_focus()


static func _press_position(event: InputEvent) -> Vector2:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in POINTER_BUTTONS:
			return event.position
	elif event is InputEventScreenTouch and event.pressed:
		return event.position
	return Vector2.INF


func _add(control: Control, node_name: String, shown := false) -> Control:
	control.name = node_name
	control.visible = shown
	add_child(control)
	return control


func _build_bar() -> void:
	_toolbar = _add(Toolbar.new(), "Toolbar", true)
	_toolbar.chosen.connect(_on_chosen)
	_toolbar.message_submitted.connect(Game.say)
	if not Game.locations.is_empty():
		_toolbar.rename("home", TELEPORT_TIP)
	_history = _add(ChatHistory.new(), "ChatHistory")
	_history.close_requested.connect(_history.hide)
	_history.resized.connect(_layout)


func _build_corner() -> void:
	_corner = VBoxContainer.new()
	_corner.mouse_filter = MOUSE_FILTER_IGNORE
	_corner.add_theme_constant_override("separation", int(EDGE))
	_add(_corner, "Corner", true)
	_vr_button = UiTheme.button("Enter VR", vr_requested.emit)
	_vr_button.name = "EnterVR"
	_vr_button.size_flags_horizontal = SIZE_SHRINK_END
	_vr_button.hide()
	_corner.add_child(_vr_button)
	_corner_windows = BoxContainer.new()
	_corner_windows.name = "Windows"
	_corner_windows.mouse_filter = MOUSE_FILTER_IGNORE
	_corner_windows.size_flags_horizontal = SIZE_SHRINK_END
	_corner_windows.add_theme_constant_override("separation", int(EDGE))
	_corner.add_child(_corner_windows)
	_downloads = DownloadCard.new()
	_downloads.name = "Downloads"
	_players = PlayerList.new()
	_players.name = "Players"
	_players.player_chosen.connect(show_player_card)
	_players.close_requested.connect(_players.hide)
	_players.hide()
	for part in [_downloads, _players]:
		part.size_flags_horizontal = SIZE_SHRINK_END
		part.size_flags_vertical = SIZE_SHRINK_BEGIN
		_corner_windows.add_child(part)
	for part in [_vr_button, _downloads, _players]:
		part.visibility_changed.connect(_layout)
	_corner.minimum_size_changed.connect(_layout)


func _build_floating() -> void:
	var painter := TilePainter.new()
	add_child(painter)
	_moods = _add(MoodMenu.new(painter), "Moods")
	_moods.mood_chosen.connect(_wear_mood)
	_card = _add(PlayerCard.new(painter), "PlayerCard")
	_card.close_requested.connect(_card.hide)
	_card.moved.connect(_on_card_moved)
	_card.resized.connect(_place_card)


func _build_dialogs() -> void:
	_shade = ColorRect.new()
	_shade.color = SHADE
	_add(_shade, "Shade")
	_shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_help = _add(Help.new(), "Help")
	_help.settings_requested.connect(_open_settings)
	_teleport = _add(Teleport.new(Game.locations), "Teleport")
	_teleport.place_chosen.connect(_on_place_chosen)
	_settings = _add(SettingsWindow.new(), "Settings")
	_settings.left.connect(_on_left)
	_settings.sign_out_failed.connect(_on_sign_out_failed)
	for dialog in _dialogs():
		dialog.close_requested.connect(_close_dialogs)
		dialog.resized.connect(_layout)
	_notice = _add(ServerNotice.new(), "Notice")
	_notice.reconnect_requested.connect(reconnect_requested.emit)


func _dialogs() -> Array[Control]:
	return [_help, _teleport, _settings]


func _listen_to_game() -> void:
	Game.entered.connect(_on_entered)
	Game.ended.connect(_on_ended)
	Game.player_joined.connect(_refresh_people.unbind(1))
	Game.player_left.connect(_refresh_people.unbind(1))
	Game.chat_received.connect(_on_chat)
	Game.notice_received.connect(_on_notice)
	Game.look_changed.connect(_on_look_changed)
	Game.window_opened.connect(_on_window_opened)


func _my_look() -> Dictionary:
	return Looks.clean(Game.me.get("look"))


func _on_chosen(what: String) -> void:
	match what:
		"history":
			_toggle(_history)
		"moods":
			_toggle_moods()
		"card":
			show_player_card(int(Game.me.get("id", 0)))
		"map":
			_toolbar.leave_chat()
			map_requested.emit()
		"players":
			_toggle(_players)
		"home":
			_go_home()
		"help":
			_toggle_dialog(_help)


# Where there are places to choose from, the home button offers them.
func _go_home() -> void:
	if Game.locations.is_empty():
		Game.say(HOME_COMMAND)
	else:
		_toggle_dialog(_teleport)


func _on_place_chosen(id: String) -> void:
	_close_dialogs()
	Game.say(HOME_COMMAND + " " + id)


func _on_window_opened(window: String) -> void:
	match window:
		"inventory":
			show_player_card(int(Game.me.get("id", 0)))
			_card.toggle_inventory()
		"help":
			_show_dialog(_help)


func _toggle(panel: Control) -> void:
	panel.visible = not panel.visible
	if panel.visible and (size.x < CROWDED_WIDTH or _room().y < STACKING_HEIGHT):
		for other in [_history, _players]:
			other.visible = other == panel
	_layout()


func _toggle_moods() -> void:
	if _moods.visible:
		_moods.hide()
		return
	_moods.open(_my_look(), _room())
	_layout()


func _wear_mood(mood: String) -> void:
	_moods.hide()
	Game.wear(Looks.changed(_my_look(), "mood", mood))


func _toggle_dialog(dialog: Control) -> void:
	if dialog.visible:
		_close_dialogs()
	else:
		_show_dialog(dialog)


func _show_dialog(dialog: Control) -> void:
	_moods.hide()
	_toolbar.leave_chat()
	for other in _dialogs():
		other.visible = other == dialog
	_shade.show()
	_layout()
	dialog.close.grab_focus()


func _open_settings() -> void:
	_settings.reset(str(Game.me.get("name", "")))
	_show_dialog(_settings)


func _close_dialogs() -> void:
	_shade.hide()
	for dialog in _dialogs():
		dialog.hide()


func _close_topmost() -> bool:
	if _notice.visible:
		if not _notice.must_stay():
			_notice.hide()
	elif _shade.visible:
		_close_dialogs()
	elif is_typing():
		_leave_text(_focused_text())
	elif _moods.visible:
		_moods.hide()
	elif _card.visible:
		_card.hide()
	elif _history.visible:
		_history.hide()
	else:
		return false
	return true


func _open_notice(text: String, reconnects: bool) -> void:
	_close_dialogs()
	_moods.hide()
	_card.hide()
	get_viewport().gui_release_focus()
	_notice.open(text, reconnects)


func _on_entered(_welcome: Dictionary) -> void:
	_notice.hide()
	_refresh_people()


func _on_ended(reason: String) -> void:
	if not _settings.leaving:
		_open_notice(reason if reason != "" else _lost_text(), true)


func _lost_text() -> String:
	return LOST % Identity.value("short_title")


func _on_left() -> void:
	_close_dialogs()
	left.emit()


func _on_sign_out_failed() -> void:
	if not Game.in_world:
		_open_notice(_lost_text(), true)


func _on_chat(_id: int, speaker: String, text: String) -> void:
	_history.add_line(SAID % [speaker, text])


func _on_notice(text: String, kind: String) -> void:
	_history.add_line(text)
	if kind != KICK:
		_open_notice(text, false)


func _on_look_changed(id: int, _look: Dictionary) -> void:
	if id == Game.me.get("id") and _moods.visible:
		_moods.open(_my_look(), _room())


func _refresh_people() -> void:
	var names := []
	for player in Game.players.values():
		names.append(str(player.get("name", "")))
	names.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
	_history.set_names(names)
	_players.set_players(Game.players)


func _on_card_moved() -> void:
	_card_at = _card.position
	_place_card()


# The space above the toolbar that windows may use.
func _room() -> Vector2:
	return Vector2(size.x, _toolbar.top()) - Vector2.ONE * EDGE * 2.0


func _centered(window: Control) -> Vector2:
	return (Vector2.ONE * EDGE + (_room() - window.size) * 0.5).round()


func _layout() -> void:
	var room := _room()
	_layout_corner(room)
	_layout_history(room)
	for dialog in _dialogs():
		dialog.fit(room)
		dialog.position = _centered(dialog)
	_card.fit(room)
	_place_card()
	_moods.fit(room)
	_moods.position = Vector2(_toolbar.left() + MOOD_INSET, _toolbar.top() - _moods.size.y - EDGE)
	_moods.position = _moods.position.clamp(Vector2.ONE * EDGE, size - _moods.size)


func _place_card() -> void:
	if _card_at == Vector2.INF:
		_card_at = _centered(_card)
	var farthest := (Vector2.ONE * EDGE + _room() - _card.size).max(Vector2.ONE * EDGE)
	_card.position = _card_at.clamp(Vector2.ONE * EDGE, farthest)


# The player list takes what the VR button and the download card leave: the space under
# them, or on a low screen the space beside the card.
func _layout_corner(room: Vector2) -> void:
	_corner_windows.vertical = room.y >= STACKING_HEIGHT
	var spare := room - Vector2.ONE * (CORNER - EDGE)
	_downloads.fit(spare)
	if _vr_button.visible:
		spare.y -= _vr_button.get_combined_minimum_size().y + EDGE
	if _downloads.visible:
		var along := Vector2.DOWN if _corner_windows.vertical else Vector2.RIGHT
		spare -= (_downloads.get_combined_minimum_size() + Vector2.ONE * EDGE) * along
	_players.fit(spare)
	_corner.reset_size()
	_corner.position = Vector2(size.x - _corner.size.x - CORNER, CORNER)


# On a narrow screen the chat history sits under whatever the corner holds.
func _layout_history(room: Vector2) -> void:
	_history.position = HISTORY_AT
	if size.x < CROWDED_WIDTH and _corner.size.y > 0.0:
		_history.position.y = _corner.position.y + _corner.size.y + EDGE
	_history.fit(room + Vector2.ONE * EDGE - _history.position)
