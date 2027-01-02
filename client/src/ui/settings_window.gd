# The settings window: the player's choices on one side, their account on the other.
extends "res://src/ui/window.gd"

# The player is done with this world: signed out, or off to another server.
signal left
signal sign_out_failed

const Account := preload("res://src/ui/account.gd")
const GameSlider := preload("res://src/ui/slider.gd")
const WebForm := preload("res://src/ui/web_form.gd")
const Lamps := preload("res://src/planet/lamps.gd")
const WIDTH := 704.0
const COLUMN_WIDTH := 300.0
const ROW_GAP := 6
const QUALITIES := ["Low", "Medium", "High"]
const VOLUME_RANGE := Vector3(0.0, 1.0, 0.05)
const SENSITIVITY_RANGE := Vector3(0.2, 3.0, 0.1)
const TICKS := [
	["show_name_tags", "Show name tags"],
	["vr_snap_turn", "VR: turn in steps"],
	["vr_seated", "VR: play sitting down"],
]
# Setting -> its caption and the lowest, highest and step of its slider, in metres.
const DISTANCES := {
	"detail_download": ["Download building details within", Vector3(20.0, 150.0, 5.0)],
	"room_download": ["Download interiors within", Vector3(5.0, 100.0, 5.0)],
	"draw_distance": ["Draw details up to", Vector3(20.0, 300.0, 10.0)],
	"players_distance": ["Show other players up to", Vector3(50.0, 2000.0, 50.0)],
}
const FOLLOWING := "%s %d m"
const CUSTOM := "%s %d m (your choice)"
const WRONG_PASSWORD := "Your current password is not right."

# True from the moment the player asks to sign out, so the socket closing is no surprise.
var leaving := false

var _columns: BoxContainer
var _controls := {}
var _captions := {}
var _follow: Button
var _change_server: Button
var _fields := {}
var _status: Label
var _who: Label
var _web_form: WebForm
var _player_name := ""
var _busy := false


func _init() -> void:
	super("SETTINGS", WIDTH)
	_columns = BoxContainer.new()
	_columns.add_theme_constant_override("separation", 28)
	body.add_child(_columns)
	_columns.add_child(_game_column())
	_columns.add_child(_account_column())
	_web_form = WebForm.new(self, scroll)
	add_child(_web_form)


func _ready() -> void:
	Settings.changed.connect(_show_setting)
	visibility_changed.connect(_sync_web_form)
	for key in _controls:
		_show_setting(key)


func fit(room: Vector2) -> void:
	_columns.vertical = room.x < WIDTH
	super(room)


# Fills in whose account this is and forgets anything typed before.
func reset(player_name: String) -> void:
	leaving = false
	_change_server.visible = Net.servers.size() > 1
	_player_name = player_name
	_who.text = "Signed in as %s" % player_name
	_status.text = ""
	for key in _fields:
		_fields[key].clear()
	_web_form.clear_secrets()
	if is_visible_in_tree():
		_sync_web_form()


func _section(title_text: String) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = COLUMN_WIDTH
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", ROW_GAP)
	column.add_child(UiTheme.heading(title_text, 19))
	return column


func _game_column() -> Control:
	var column := _section("GAME")
	column.add_child(UiTheme.label("Graphics", UiTheme.CAPTION_SIZE))
	column.add_child(_quality_row())
	column.add_child(UiTheme.label("Volume", UiTheme.CAPTION_SIZE))
	column.add_child(_slider("master_volume", VOLUME_RANGE))
	column.add_child(UiTheme.label("Mouse speed", UiTheme.CAPTION_SIZE))
	column.add_child(_slider("mouse_sensitivity", SENSITIVITY_RANGE))
	for tick in TICKS:
		column.add_child(_tick(tick[0], tick[1]))
	_add_distances(column)
	return column


# The finer choices the graphics tier makes until the player makes them.
func _add_distances(column: Control) -> void:
	column.add_child(UiTheme.heading("DISTANCES", 19))
	_add_distance(column, "detail_download")
	_add_distance(column, "room_download")
	column.add_child(_tick("draw_limited", "Limit how far details are drawn"))
	_add_distance(column, "draw_distance")
	column.add_child(_tick("players_limited", "Limit how far players are shown"))
	_add_distance(column, "players_distance")
	# Only a server whose every lamp lights has lamps to light near the player alone.
	if Lamps.asks_every():
		column.add_child(_tick("lamps_near", "Light lamps only near me"))
	_follow = UiTheme.button("Match the graphics setting", Settings.follow_quality)
	_follow.name = "FollowQuality"
	column.add_child(_follow)


func _add_distance(column: Control, key: String) -> void:
	_captions[key] = UiTheme.label("", UiTheme.CAPTION_SIZE)
	column.add_child(_captions[key])
	column.add_child(_slider(key, DISTANCES[key][1]))


func _quality_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", ROW_GAP)
	var group := ButtonGroup.new()
	for level in QUALITIES.size():
		var choice := UiTheme.button(QUALITIES[level], Settings.put.bind("quality", level),
				UiTheme.TOUCH)
		choice.name = QUALITIES[level]
		choice.theme_type_variation = "TabButton"
		choice.toggle_mode = true
		choice.button_group = group
		choice.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(choice)
	_controls["quality"] = row
	return row


func _slider(key: String, span: Vector3) -> Control:
	var slider := GameSlider.new(span.x, span.y, span.z)
	slider.name = key
	slider.value_changed.connect(func(chosen: float): Settings.put(key, chosen))
	_controls[key] = slider
	return slider


func _tick(key: String, caption: String) -> Control:
	var tick := CheckBox.new()
	tick.name = key
	tick.text = caption
	tick.custom_minimum_size.y = UiTheme.TOUCH
	tick.toggled.connect(func(on: bool): Settings.put(key, on))
	_controls[key] = tick
	return tick


func _show_setting(key: String) -> void:
	var control: Control = _controls.get(key)
	var chosen: Variant = Settings.value(key)
	if control is CheckBox:
		control.set_pressed_no_signal(chosen)
	elif control is Range:
		control.set_value_no_signal(chosen)
		control.queue_redraw()
	elif control != null:
		control.get_child(clampi(chosen, 0, QUALITIES.size() - 1)).set_pressed_no_signal(true)
	if _captions.has(key):
		var form := CUSTOM if Settings.is_custom(key) else FOLLOWING
		_captions[key].text = form % [DISTANCES[key][0], chosen]
	_follow.disabled = not Settings.PRESETS.keys().any(Settings.is_custom)


func _account_column() -> Control:
	var column := _section("ACCOUNT")
	_who = UiTheme.centered("", 15, "HintLabel")
	_who.name = "Who"
	column.add_child(_who)
	_field(column, "old", "Current password")
	_field(column, "password", "New password · at least %d characters" % Account.PASSWORD_MIN)
	_field(column, "again", "New password again")
	_status = UiTheme.wrapped("", UiTheme.CAPTION_SIZE, "StatusLabel")
	_status.name = "Status"
	column.add_child(_status)
	var change := UiTheme.button("Change password", _change_password)
	change.name = "ChangePassword"
	column.add_child(change)
	_change_server = UiTheme.button("Change server", _leave)
	_change_server.name = "ChangeServer"
	column.add_child(_change_server)
	var leave := UiTheme.button("Sign out", _sign_out)
	leave.name = "SignOut"
	column.add_child(leave)
	return column


func _field(column: Control, key: String, caption: String) -> void:
	column.add_child(UiTheme.label(caption, UiTheme.CAPTION_SIZE))
	var input := UiTheme.field(true, Account.PASSWORD_MAX)
	input.name = key
	input.text_submitted.connect(_change_password.unbind(1))
	column.add_child(input)
	_fields[key] = input


func _sync_web_form() -> void:
	if not is_visible_in_tree():
		_web_form.unmount()
		return
	var entries := [
		{"key": "old", "control": _fields["old"], "autocomplete": "current-password"},
		{"key": "password", "control": _fields["password"], "autocomplete": "new-password"},
		{"key": "again", "control": _fields["again"], "autocomplete": "new-password"},
	]
	_web_form.mount("password", entries, _change_password, close_requested.emit, _player_name)


func _ask(path: String, body: Dictionary) -> Dictionary:
	_busy = true
	_web_form.set_busy(true)
	_status.text = "Please wait…"
	var reply: Dictionary = await Net.api(path, body)
	_busy = false
	_web_form.set_busy(false)
	return reply


func _change_password() -> void:
	if _busy:
		return
	_web_form.pull()
	var old: String = _fields["old"].text
	var password: String = _fields["password"].text
	var problem := "Type your current password." if old == "" else ""
	if problem == "":
		problem = Account.password_problem(password, _fields["again"].text)
	if problem != "":
		_status.text = problem
		return
	_web_form.notify_submit()
	_web_form.clear_secrets()
	for key in _fields:
		_fields[key].clear()
	var reply := await _ask("/api/password", {"old": old, "password": password})
	_status.text = "Your password is changed."
	if reply["code"] != Account.OK:
		_status.text = Account.failure(reply, WRONG_PASSWORD)


func _leave() -> void:
	leaving = true
	left.emit()


func _sign_out() -> void:
	if _busy:
		return
	leaving = true
	var reply := await _ask("/api/logout", {})
	if reply["code"] == Account.UNREACHABLE:
		leaving = false
		_status.text = Account.failure(reply, "")
		sign_out_failed.emit()
		return
	_status.text = ""
	left.emit()
