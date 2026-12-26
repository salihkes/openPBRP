# The rules for names, passwords and recovery codes, and plain words for the server's answers.
extends RefCounted

const NAME_MIN := 3
const NAME_MAX := 20
const PASSWORD_MIN := 12
const PASSWORD_MAX := 128
const CODE_MIN := 8
const CODE_MAX := 24
const NAME_PATTERN := "^[A-Za-z0-9_]{%d,%d}$"
const CODE_PATTERN := "^[a-z0-9-]{%d,%d}$"
const OK := 200
const UNREACHABLE := 0
const INVALID := 400
const WRONG := 401
const TAKEN := 409
const TOO_MANY := 429
const MINUTE := 60


static func is_name(name: Variant) -> bool:
	return name is String and _matches(NAME_PATTERN % [NAME_MIN, NAME_MAX], name)


static func is_code(code: Variant) -> bool:
	return code is String and _matches(CODE_PATTERN % [CODE_MIN, CODE_MAX], code)


static func name_problem(name: String) -> String:
	if is_name(name):
		return ""
	return "Names are %d to %d letters, numbers or underscores." % [NAME_MIN, NAME_MAX]


static func password_problem(password: String, again: String) -> String:
	if password.length() < PASSWORD_MIN:
		return "Passwords need at least %d characters." % PASSWORD_MIN
	if password != again:
		return "The two passwords do not match."
	return ""


static func code_problem(code: String) -> String:
	if is_code(code):
		return ""
	return "Recovery codes are %d to %d letters, numbers or dashes." % [CODE_MIN, CODE_MAX]


# Plain words for a reply that is not OK; wrong says what a refusal means on this form.
static func failure(reply: Dictionary, wrong: String) -> String:
	match int(reply["code"]):
		UNREACHABLE:
			return "Can't reach the server. Check your connection and try again."
		INVALID:
			return "The server did not accept that. Check what you typed."
		WRONG:
			return wrong
		TAKEN:
			return "That name is taken. Try another one."
		TOO_MANY:
			return "Too many tries. Please wait %s, then try again." % wait_words(_wait(reply))
	return "Something went wrong on the server. Please try again soon."


static func wait_words(seconds: int) -> String:
	if seconds <= 0:
		return "a little"
	if seconds == 1:
		return "1 second"
	if seconds < MINUTE:
		return "%d seconds" % seconds
	var minutes := ceili(seconds / float(MINUTE))
	return "1 minute" if minutes == 1 else "%d minutes" % minutes


static func _wait(reply: Dictionary) -> int:
	var seconds: Variant = reply.get("retry_after", reply["data"].get("retry_after", 0))
	return int(seconds) if seconds is float or seconds is int else 0


static func _matches(pattern: String, text: String) -> bool:
	return RegEx.create_from_string(pattern).search(text) != null
