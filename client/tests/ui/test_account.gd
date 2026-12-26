# The rules for names, passwords and recovery codes, and the words for the server's answers.
extends "res://tests/ui/ui_test.gd"

const Account := preload("res://src/ui/account.gd")
const GOOD_PASSWORD := "correct horse battery"


func run() -> void:
	fewest_checks = 37
	_names()
	_passwords()
	_codes()
	_failures_in_words()
	_waits_in_words()


func _names() -> void:
	for good in ["abc", "Guest_1", "a".repeat(20), "A1_"]:
		checks.same(Account.name_problem(good), "", "name '%s' is allowed" % good)
	for bad in ["", "ab", "a".repeat(21), "two words", "tab\t", "naïve", "semi;colon", "a-b"]:
		checks.ok(Account.name_problem(bad) != "", "name '%s' is refused" % bad)
	checks.ok(not Account.is_name(12) and not Account.is_name(null), "a name must be text")


func _passwords() -> void:
	var short := "a".repeat(11)
	checks.same(Account.password_problem(GOOD_PASSWORD, GOOD_PASSWORD), "", "a long one passes")
	checks.same(Account.password_problem(short + "a", short + "a"), "", "12 characters pass")
	checks.ok(Account.password_problem(short, short).contains("at least 12"),
			"11 characters are too few")
	checks.ok(Account.password_problem(GOOD_PASSWORD, GOOD_PASSWORD + "x").contains("do not match"),
			"both passwords must match")


func _codes() -> void:
	for good in ["abcd-efgh", "a1b2c3d4", "abcd-efgh-ijkl-mnop-qrst"]:
		checks.same(Account.code_problem(good), "", "code '%s' is allowed" % good)
	for bad in ["short", "ABCD-EFGH", "abcd efgh", "a".repeat(25)]:
		checks.ok(Account.code_problem(bad) != "", "code '%s' is refused" % bad)


func _reply(code: int, data := {}) -> Dictionary:
	return {"code": code, "data": data}


# What the form would say for this answer from the server.
func _said(code: int, data := {}) -> String:
	return Account.failure(_reply(code, data), "wrong")


func _failures_in_words() -> void:
	checks.ok(_said(0).begins_with("Can't reach the server"), "0 is unreachable")
	checks.same(_said(401), "wrong", "401 uses the form's own words")
	checks.ok(_said(409).contains("taken"), "409 is a taken name")
	checks.ok(_said(400).contains("did not accept"), "400 is invalid")
	checks.ok(_said(500).contains("went wrong"), "anything else is the server")
	checks.ok(_said(429, {"retry_after": 30}).contains("wait 30 seconds"),
			"429 says how long to wait")
	var hinted := _reply(429)
	hinted["retry_after"] = 120
	checks.ok(Account.failure(hinted, "").contains("wait 2 minutes"),
			"the wait may come beside the body")
	checks.ok(_said(429).contains("wait a little"), "429 without a time still asks to wait")
	checks.ok(_said(429, {"retry_after": "soon"}).contains("a little"),
			"a wait that is not a number is ignored")


func _waits_in_words() -> void:
	checks.same(Account.wait_words(1), "1 second", "one second is singular")
	checks.same(Account.wait_words(59), "59 seconds", "short waits are in seconds")
	checks.same(Account.wait_words(60), "1 minute", "one minute is singular")
	checks.same(Account.wait_words(61), "2 minutes", "long waits are in whole minutes")
