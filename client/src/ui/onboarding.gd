# The sign-in screens: welcome, create account, save recovery codes and recover account.
extends Control

signal signed_in(name: String)
signal other_server_wanted

const UiTheme := preload("res://src/ui/ui_theme.gd")
const FontCoverage := preload("res://src/ui/font_coverage.gd")
const Account := preload("res://src/ui/account.gd")
const WebForm := preload("res://src/ui/web_form.gd")
const LOGO := preload("res://assets/ui/brand/logo.png")
const COLUMN_WIDTH := 560.0
const MARGIN := 18.0
const LOGO_SHARE := 0.16
const LOGO_HEIGHTS := Vector2(56, 120)
const TITLE_LIMIT := 64
const CODES_LIMIT := 16
const WELCOME := "WELCOME TO %s"
const TEXT_SIZE := 16
const SERVER_FACE := "neutral"
const WRONG_SIGN_IN := "Wrong name or password."
const WRONG_CODE := "That name and recovery code do not match."

var _scroll: ScrollContainer
var _column: VBoxContainer
var _logo: TextureRect
var _status: Label
var _web_form: WebForm
var _fields := {}
var _submit := Callable()
var _busy := false
var _server := {}
var _name := ""


func _ready() -> void:
	UiTheme.adopt(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(UiTheme.backdrop())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	center.add_child(_scroll)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = SIZE_EXPAND_FILL
	_column.add_theme_constant_override("separation", 12)
	_scroll.add_child(_column)
	_web_form = WebForm.new(self, _scroll)
	add_child(_web_form)
	_column.minimum_size_changed.connect(_layout)
	resized.connect(_layout)
	arrive()


# Asks the server who it is and whether this browser is already signed in.
func arrive() -> void:
	_clear(_welcome_title(), "Connecting to your community…", true)
	_busy = true
	var status: Dictionary = await Net.api("/api/status")
	var me: Dictionary = await Net.api("/api/me")
	_busy = false
	if status["code"] != Account.OK:
		_say(Account.failure(status, ""))
		_button("Try again", arrive)
		return
	_server = status["data"]
	if me["code"] == Account.OK and Account.is_name(me["data"].get("name")):
		signed_in.emit(me["data"]["name"])
		return
	_welcome()


func _welcome_title() -> String:
	return WELCOME % str(Identity.value("short_title")).to_upper()


func _layout() -> void:
	var room := size - Vector2.ONE * MARGIN * 2.0
	_logo_height(room.y)
	var wanted := Vector2(COLUMN_WIDTH, _column.get_combined_minimum_size().y)
	_scroll.custom_minimum_size = wanted.min(room)


func _logo_height(room: float) -> void:
	if is_instance_valid(_logo):
		_logo.custom_minimum_size.y = clampf(room * LOGO_SHARE, LOGO_HEIGHTS.x, LOGO_HEIGHTS.y)


func _clear(title: String, description: String, with_logo := false) -> void:
	_web_form.unmount()
	_busy = false
	_submit = Callable()
	_fields.clear()
	_scroll.scroll_vertical = 0
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	if with_logo:
		_add_logo()
	var heading := UiTheme.heading(title, 28)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_column.add_child(heading)
	_column.add_child(UiTheme.wrapped(description, TEXT_SIZE))
	_status = UiTheme.wrapped("", TEXT_SIZE, "StatusLabel")
	_status.name = "Status"
	_status.hide()
	_column.add_child(_status)
	_layout()


func _add_logo() -> void:
	_logo = TextureRect.new()
	_logo.name = "Logo"
	_logo.texture = LOGO
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_logo.mouse_filter = MOUSE_FILTER_IGNORE
	_column.add_child(_logo)


func _say(text: String) -> void:
	_status.text = text
	_status.show()


func _field(key: String, caption: String, secret := false,
		limit := Account.PASSWORD_MAX) -> LineEdit:
	_column.add_child(UiTheme.label(caption, UiTheme.CAPTION_SIZE))
	var input := UiTheme.field(secret, limit)
	input.name = key
	input.text_submitted.connect(_submitted)
	_column.add_child(input)
	_fields[key] = input
	return input


func _button(text: String, action: Callable) -> Button:
	var control := UiTheme.button(text, _press.bind(action))
	control.name = text.validate_node_name()
	_column.add_child(control)
	return control


func _press(action: Callable) -> void:
	if not _busy:
		action.call()


func _submitted(_text: String) -> void:
	_press(_submit)


func _form(action_text: String, action: Callable) -> void:
	_submit = action
	_button(action_text, action)


func _mount_form(form_id: String, specs: Array, action: Callable) -> void:
	var entries := []
	for spec: Array in specs:
		entries.append({"key": spec[0], "control": _fields[spec[0]], "autocomplete": spec[1]})
	_web_form.mount(form_id, entries, _press.bind(action))


func _typed(key: String) -> String:
	return _fields[key].text.strip_edges()


# Sends a form; passwords leave the screen as soon as they are sent.
func _ask(path: String, body: Dictionary) -> Dictionary:
	_busy = true
	_say("Please wait…")
	_web_form.notify_submit()
	_web_form.set_busy(true)
	_web_form.clear_secrets()
	for key in _fields:
		if _fields[key].secret:
			_fields[key].clear()
	var reply: Dictionary = await Net.api(path, body)
	_busy = false
	_web_form.set_busy(false)
	return reply


func _welcome() -> void:
	_clear(_welcome_title(), "Sign in to join the community.", true)
	_column.add_child(_server_row())
	_field("name", "Name", false, Account.NAME_MAX).text = _name
	_field("password", "Password", true)
	_form("Sign in", _sign_in)
	_button("Create an account", _register)
	_button("Recover account", _recover)
	_mount_form("sign_in", [["name", "username"], ["password", "current-password"]], _sign_in)


func _server_row() -> Control:
	var row := PanelContainer.new()
	row.name = "ServerRow"
	row.theme_type_variation = "LobbyPanel"
	var parts := HBoxContainer.new()
	parts.add_theme_constant_override("separation", 14)
	row.add_child(parts)
	parts.add_child(UiTheme.illustration(SERVER_FACE, Vector2(44, 44)))
	var title := UiTheme.label(str(_server.get("title", "")).left(TITLE_LIMIT), 26, "TitleLabel")
	FontCoverage.cover(title.text)
	title.name = "Title"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parts.add_child(title)
	var online := UiTheme.label(_population(), 18, "OnlineLabel")
	online.name = "Online"
	parts.add_child(online)
	if Net.servers.size() > 1:
		parts.add_child(_change_button())
	return row


func _change_button() -> Button:
	var change := UiTheme.button("Change", _press.bind(other_server_wanted.emit), UiTheme.TOUCH)
	change.name = "ChangeServer"
	change.theme_type_variation = "TabButton"
	return change


func _population() -> String:
	var online := maxi(0, int(_server.get("online", 0)))
	var text := "%d online" % online
	if online >= int(_server.get("capacity", 1)):
		text += " · full"
	return text


func _sign_in() -> void:
	_web_form.pull()
	_name = _typed("name")
	var password: String = _fields["password"].text
	var problem := Account.name_problem(_name)
	if problem == "" and password == "":
		problem = "Type your password."
	if problem != "":
		_say(problem)
		return
	var reply := await _ask("/api/login", {"name": _name, "password": password})
	if reply["code"] != Account.OK:
		_say(Account.failure(reply, WRONG_SIGN_IN))
		return
	signed_in.emit(_name)


func _register() -> void:
	_clear("CREATE YOUR ACCOUNT", "Choose a name and a long password you use nowhere else.")
	_field("name", "Name · %d to %d letters, numbers or underscores"
			% [Account.NAME_MIN, Account.NAME_MAX], false, Account.NAME_MAX).text = _name
	_field("password", "Password · at least %d characters" % Account.PASSWORD_MIN, true)
	_field("again", "Password again", true)
	_column.add_child(UiTheme.wrapped("Next, save your recovery codes. There is no email"
			+ " reset: without your password or a saved code, the account is lost.",
			UiTheme.CAPTION_SIZE))
	_form("Create account", _create_account)
	_button("Back to sign in", _welcome)
	_mount_form("register", [
		["name", "username"],
		["password", "new-password"],
		["again", "new-password"],
	], _create_account)


func _create_account() -> void:
	_web_form.pull()
	_name = _typed("name")
	var password: String = _fields["password"].text
	var problem := Account.name_problem(_name)
	if problem == "":
		problem = Account.password_problem(password, _fields["again"].text)
	if problem != "":
		_say(problem)
		return
	var reply := await _ask("/api/register", {"name": _name, "password": password})
	_show_codes(reply, "")


func _recover() -> void:
	_clear("RECOVER YOUR ACCOUNT", "Set a new password with one of your saved recovery codes.")
	_field("name", "Name", false, Account.NAME_MAX).text = _name
	_field("code", "Unused recovery code", true, Account.CODE_MAX)
	_field("password", "New password · at least %d characters" % Account.PASSWORD_MIN, true)
	_field("again", "New password again", true)
	_form("Reset password", _reset_password)
	_button("Back to sign in", _welcome)
	_mount_form("recover", [
		["name", "username"],
		["code", "one-time-code"],
		["password", "new-password"],
		["again", "new-password"],
	], _reset_password)


func _reset_password() -> void:
	_web_form.pull()
	_name = _typed("name")
	var code := _typed("code").to_lower()
	var password: String = _fields["password"].text
	var problem := Account.name_problem(_name)
	if problem == "":
		problem = Account.code_problem(code)
	if problem == "":
		problem = Account.password_problem(password, _fields["again"].text)
	if problem != "":
		_say(problem)
		return
	var body := {"name": _name, "code": code, "password": password}
	_show_codes(await _ask("/api/recover", body), WRONG_CODE)


func _show_codes(reply: Dictionary, wrong: String) -> void:
	if reply["code"] != Account.OK:
		_say(Account.failure(reply, wrong))
		return
	var codes: Variant = reply["data"].get("recovery_codes")
	var listed: Array = codes.slice(0, CODES_LIMIT) if codes is Array else []
	_codes(listed.filter(Account.is_code))


func _codes(codes: Array) -> void:
	_clear("SAVE YOUR RECOVERY CODES", "Store these in a password manager or write them down"
			+ " somewhere safe. Each code works once. They will not be shown again.")
	var text := TextEdit.new()
	text.name = "Codes"
	text.theme_type_variation = "RecoveryCodes"
	text.text = "\n".join(codes)
	text.editable = false
	text.context_menu_enabled = false
	text.scroll_fit_content_height = true
	_column.add_child(text)
	var saved := CheckBox.new()
	saved.name = "Saved"
	saved.custom_minimum_size.y = UiTheme.TOUCH
	saved.text = "I saved these codes somewhere safe"
	_column.add_child(saved)
	var next := _button("Let's play!", _leave_codes.bind(text))
	next.disabled = true
	saved.toggled.connect(func(on: bool): next.disabled = not on)


func _leave_codes(text: TextEdit) -> void:
	text.clear()
	signed_in.emit(_name)
