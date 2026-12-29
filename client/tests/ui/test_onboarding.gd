# The sign-in flow against a fake server: session, sign in, create, recovery codes, recover.
extends "res://tests/ui/ui_test.gd"

const PASSWORD := "correct horse battery"
const ONBOARDING := "res://src/ui/onboarding.gd"
const SIGNED_IN := {"code": 200, "data": {"name": "Guest1", "role": "player"}}

var _screen: Control
var _signed_in := []


func run() -> void:
	fewest_checks = 35
	await _skips_sign_in_with_a_session()
	await _signs_in()
	await _creates_an_account()
	await _recovers_an_account()
	await _goes_back_to_the_servers()
	await _reports_an_unreachable_server()


func _start() -> void:
	net.calls.clear()
	_signed_in.clear()
	_screen = open(ONBOARDING)
	_screen.signed_in.connect(_signed_in.append)
	await settle(5)


func _paths() -> Array:
	return net.calls.map(func(entry): return entry[0])


func _type(key: String, text: String) -> void:
	type(_screen, key, text)


func _press(button: String) -> void:
	press(_screen, button)
	await settle(4)


func _status() -> String:
	var status: Label = part(_screen, "Status")
	return status.text if status.visible else ""


func _skips_sign_in_with_a_session() -> void:
	net.replies["/api/me"] = SIGNED_IN
	await _start()
	checks.same(_signed_in, ["Guest1"], "a session signs in without the form")
	checks.same(_paths(), ["/api/status", "/api/me"], "arriving asks for status and session")
	await close(_screen)
	net.replies["/api/me"] = {"code": 200, "data": {"name": "<b>bad</b>"}}
	await _start()
	checks.ok(_signed_in.is_empty(), "a session with a malformed name is not trusted")
	await close(_screen)
	net.replies["/api/me"] = Fixtures.SIGNED_OUT


func _signs_in() -> void:
	await _start()
	var welcome: String = root.get_node("Identity").value("short_title").to_upper()
	var headings := _screen.find_children("*", "Label", true, false).map(
			func(label): return label.text)
	checks.ok(headings.has("WELCOME TO " + welcome), "the welcome names the game")
	checks.same(part(_screen, "Title").text, "Test server", "the server title is shown")
	checks.same(part(_screen, "Online").text, "3 online", "the population is shown")
	_type("name", "no")
	await _press("Sign in")
	checks.ok(_status().begins_with("Names are 3 to 20"), "a short name is refused in plain words")
	_type("name", "Guest1")
	await _press("Sign in")
	checks.same(_status(), "Type your password.", "an empty password is refused")
	checks.ok(not _paths().has("/api/login"), "nothing is sent while the form is wrong")
	net.replies["/api/login"] = {"code": 401, "data": {}}
	_type("password", "wrong password")
	await _press("Sign in")
	checks.same(_status(), "Wrong name or password.", "401 is a wrong name or password")
	checks.same(part(_screen, "password").text, "", "the password leaves the screen")
	net.replies["/api/login"] = {"code": 429, "data": {"retry_after": 90}}
	_type("password", PASSWORD)
	await _press("Sign in")
	checks.ok(_status().contains("wait 2 minutes"), "429 says how long to wait")
	net.replies["/api/login"] = SIGNED_IN
	_type("password", PASSWORD)
	part(_screen, "password").text_submitted.emit(PASSWORD)
	await settle(4)
	checks.same(_signed_in, ["Guest1"], "enter in the password field signs in")
	checks.same(net.calls.back(), ["/api/login", {"name": "Guest1", "password": PASSWORD}],
			"sign in sends the name and password")
	await close(_screen)


func _creates_an_account() -> void:
	await _start()
	await _press("Create an account")
	_type("name", "New_Ball")
	_type("password", "too short")
	_type("again", "too short")
	await _press("Create account")
	checks.ok(_status().contains("at least 12"), "a short password is refused")
	_type("password", PASSWORD)
	_type("again", PASSWORD + "!")
	await _press("Create account")
	checks.ok(_status().contains("do not match"), "passwords that differ are refused")
	checks.ok(not _paths().has("/api/register"), "nothing is sent while the form is wrong")
	net.replies["/api/register"] = {"code": 409, "data": {}}
	_type("password", PASSWORD)
	_type("again", PASSWORD)
	await _press("Create account")
	checks.ok(_status().contains("taken"), "409 is a taken name")
	var codes := Fixtures.CODES + ["<script>", 5]
	net.replies["/api/register"] = {"code": 200, "data": {"recovery_codes": codes}}
	_type("password", PASSWORD)
	_type("again", PASSWORD)
	await _press("Create account")
	checks.same(net.calls.back(), ["/api/register", {"name": "New_Ball", "password": PASSWORD}],
			"create sends the name and password")
	await _passes_the_codes_gate("New_Ball")
	await close(_screen)


func _passes_the_codes_gate(expected: String) -> void:
	var listed: TextEdit = part(_screen, "Codes")
	checks.ok(listed != null and listed.text == "\n".join(Fixtures.CODES),
			"the recovery codes are shown, without anything malformed")
	var next: Button = part(_screen, "Let's play!")
	checks.ok(next.disabled and _signed_in.is_empty(), "the codes screen holds until saved")
	part(_screen, "Saved").button_pressed = true
	checks.ok(not next.disabled, "saying they are saved opens the way")
	next.pressed.emit()
	checks.same(_signed_in, [expected], "leaving the codes screen signs in")


func _recovers_an_account() -> void:
	await _start()
	await _press("Recover account")
	_type("name", "Guest1")
	_type("code", "NOT A CODE")
	_type("password", PASSWORD)
	_type("again", PASSWORD)
	await _press("Reset password")
	checks.ok(_status().begins_with("Recovery codes are"), "a malformed code is refused")
	net.replies["/api/recover"] = {"code": 401, "data": {}}
	_type("code", " ABCD-efgh-1234 ")
	_type("password", PASSWORD)
	_type("again", PASSWORD)
	await _press("Reset password")
	checks.same(_status(), "That name and recovery code do not match.", "401 is a wrong code")
	var sent := {"name": "Guest1", "code": "abcd-efgh-1234", "password": PASSWORD}
	checks.same(net.calls.back(), ["/api/recover", sent], "the code is sent trimmed, in lower case")
	net.replies["/api/recover"] = {"code": 200, "data": {"recovery_codes": Fixtures.CODES}}
	_type("code", "abcd-efgh-1234")
	_type("password", PASSWORD)
	_type("again", PASSWORD)
	await _press("Reset password")
	await _passes_the_codes_gate("Guest1")
	await close(_screen)


func _reports_an_unreachable_server() -> void:
	net.replies.erase("/api/status")
	await _start()
	checks.ok(_status().begins_with("Can't reach the server"), "an unreachable server is reported")
	checks.ok(part(_screen, "name") == null, "there is no form without a server")
	net.replies["/api/status"] = Fixtures.STATUS
	await _press("Try again")
	checks.ok(part(_screen, "name") != null, "try again reaches the sign-in form")
	await close(_screen)


func _goes_back_to_the_servers() -> void:
	await _start()
	checks.ok(part(_screen, "ChangeServer") == null, "a single server cannot be changed")
	await close(_screen)
	net.servers = Fixtures.SERVERS
	await _start()
	var asked := [0]
	_screen.other_server_wanted.connect(func(): asked[0] += 1)
	await _press("ChangeServer")
	checks.same(asked[0], 1, "with several the player can go back to the list")
	net.servers = []
	await close(_screen)
