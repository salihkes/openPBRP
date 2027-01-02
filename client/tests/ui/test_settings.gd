# The settings window follows the Settings autoload, changes the password and signs out.
extends "res://tests/ui/ui_test.gd"

const PASSWORD := "correct horse battery"
const OLD_PASSWORD := "old password 123"
const KEYS := ["quality", "master_volume", "mouse_sensitivity", "vr_snap_turn", "vr_seated",
		"show_name_tags"]

var _hud: Control
var _window: Control
var _settings: Node
var _before := {}


func run() -> void:
	fewest_checks = 29
	_settings = root.get_node("Settings")
	for key in KEYS:
		_before[key] = _settings.value(key)
	_hud = open("res://src/ui/hud.gd")
	await settle()
	_window = _hud.get_node("Settings")
	await _open_settings()
	_follows_settings()
	_follows_quality()
	await _changes_password()
	await _signs_out()
	for key in KEYS:
		_settings.put(key, _before[key])
	await close(_hud)


# Opens the settings window the way a player does: help first, then its Settings button.
func _open_settings() -> void:
	press(_hud.get_node("Toolbar"), "Help")
	press(_hud.get_node("Help"), "Settings")
	await settle()


func _follows_settings() -> void:
	checks.same(part(_window, "Who").text, "Signed in as Guest1", "it says who is signed in")
	press(_window, "High")
	checks.same(_settings.value("quality"), _settings.QUALITY_HIGH, "choosing High sets it")
	_settings.put("quality", _settings.QUALITY_LOW)
	checks.ok(part(_window, "Low").button_pressed, "the quality shown follows the setting")
	var volume := part(_window, "master_volume")
	volume.value = 0.25
	checks.near(_settings.value("master_volume"), 0.25, "the volume slider sets the volume")
	_settings.put("mouse_sensitivity", 2.0)
	checks.near(part(_window, "mouse_sensitivity").value, 2.0, "sliders follow the setting")
	for key in ["show_name_tags", "vr_snap_turn", "vr_seated"]:
		var wanted: bool = not _settings.value(key)
		part(_window, key).button_pressed = wanted
		checks.same(_settings.value(key), wanted, "ticking %s sets it" % key)
	volume.grab_focus()
	press_key(KEY_RIGHT)
	checks.near(_settings.value("master_volume"), 0.3, "arrow keys move a slider")


func _follows_quality() -> void:
	_settings.follow_quality()
	_settings.put("quality", _settings.QUALITY_LOW)
	var slider := part(_window, "draw_distance")
	checks.near(slider.value, 40.0, "Low decides how far details are drawn")
	press(_window, "High")
	checks.near(slider.value, 200.0, "and so does High")
	checks.ok(not part(_window, "draw_limited").button_pressed, "High draws without a limit")
	slider.value = 120.0
	press(_window, "Medium")
	checks.near(_settings.value("draw_distance"), 120.0, "the player's own distance is kept")
	checks.near(_settings.value("room_download"), 10.0, "while the others follow the quality")
	var follow: Button = part(_window, "FollowQuality")
	checks.ok(not follow.disabled, "own distances can be given up")
	press(_window, "FollowQuality")
	checks.near(_settings.value("draw_distance"), 80.0, "which goes back to the quality's")
	var players := part(_window, "players_distance")
	checks.near(players.value, 300.0, "other players are shown up to 300 m until the player says")
	checks.ok(part(_window, "players_limited").button_pressed, "and that distance is a limit")
	players.value = 800.0
	checks.near(_settings.value("players_distance"), 800.0, "the player can show them farther off")
	part(_window, "players_limited").button_pressed = false
	checks.ok(not _settings.value("players_limited"), "or lift the limit")
	_settings.put("players_distance", 300.0)
	_settings.put("players_limited", true)
	checks.ok(follow.disabled, "and leaves nothing to give up")


func _fill(old: String, password: String) -> void:
	type(_window, "old", old)
	type(_window, "password", password)
	type(_window, "again", password)


func _status() -> String:
	return part(_window, "Status").text


func _changes_password() -> void:
	_fill("", PASSWORD)
	press(_window, "ChangePassword")
	checks.same(_status(), "Type your current password.", "the current password is asked for")
	_fill(OLD_PASSWORD, "short")
	press(_window, "ChangePassword")
	checks.ok(_status().contains("at least 12"), "a short new password is refused")
	checks.ok(not net.calls.any(func(entry): return entry[0] == "/api/password"),
			"nothing is sent while the form is wrong")
	net.replies["/api/password"] = {"code": 401, "data": {}}
	_fill(OLD_PASSWORD, PASSWORD)
	press(_window, "ChangePassword")
	await settle()
	checks.same(_status(), "Your current password is not right.", "401 is a wrong current password")
	checks.same(net.calls.back(), ["/api/password", {"old": OLD_PASSWORD, "password": PASSWORD}],
			"the old and new passwords are sent")
	checks.ok(part(_window, "old").text == "" and part(_window, "password").text == "",
			"passwords leave the screen")
	net.replies["/api/password"] = {"code": 200, "data": {}}
	_fill(OLD_PASSWORD, PASSWORD)
	press(_window, "ChangePassword")
	await settle()
	checks.same(_status(), "Your password is changed.", "success is confirmed")


func _drop_the_connection(_body: Variant) -> Dictionary:
	game.in_world = false
	game.ended.emit("")
	return {"code": 0, "data": {}}


func _signs_out() -> void:
	var heard := [0]
	var notice: Control = _hud.get_node("Notice")
	_hud.left.connect(func(): heard[0] += 1)
	net.replies["/api/logout"] = _drop_the_connection
	press(_window, "SignOut")
	await settle()
	checks.same(heard[0], 0, "signing out needs the server")
	checks.ok(notice.visible, "a connection lost during a failed sign-out is still reported")
	notice.hide()
	await _open_settings()
	net.replies["/api/logout"] = {"code": 200, "data": {}}
	press(_window, "SignOut")
	game.ended.emit("")
	await settle()
	checks.same(net.calls.back(), ["/api/logout", {}], "signing out tells the server")
	checks.same(heard[0], 1, "signing out is signalled once")
	checks.ok(not notice.visible, "signing out is not reported as a lost connection")
	checks.ok(not _window.visible, "the settings window closes")
