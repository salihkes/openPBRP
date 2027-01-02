# The shipped moods work on a plain ball without any of the optional flag or item packs.
extends "res://tests/character/harness.gd"

const JsonFile := preload("res://src/core/json_file.gd")
const CONTRACT := "res://../protocol/messages.json"


func run() -> void:
	var catalog := part("catalog")
	var moods: Dictionary = catalog.moods()
	var welcome: Dictionary = JsonFile.read(CONTRACT)["messages"]["welcome"]["fields"]
	var limit := int(welcome["catalog"]["object"]["moods"]["max"])
	at_least = 2 * moods.size() + 5
	check.ok(moods.size() <= limit, "the server can offer every mood")
	var ball: Node3D = part("countryball").new()
	root.add_child(ball)
	for mood: String in moods:
		check.ok(catalog.is_key(mood), "%s can be sent in a look" % mood)
		ball.set_mood(mood)
		check.same(eye_art(ball), "eyes_%s.png" % mood, "%s shows its own art" % mood)
	_blinks_between_moods(ball)
	ball.free()


func _blinks_between_moods(ball: Node3D) -> void:
	ball.set_mood("happy")
	ball.animate(0.0, true, false, ball.NEXT_BLINK.y)
	check.same(eye_art(ball), "eyes_blink.png", "an ordinary mood blinks")
	ball.set_mood("anschluss")
	check.same(eye_art(ball), "eyes_anschluss.png", "the tiny eyes replace a blink at once")
	ball.animate(0.0, true, false, ball.NEXT_BLINK.y)
	check.same(eye_art(ball), "eyes_anschluss.png", "the dots hold their stare")
	ball.set_mood("rage")
	ball.animate(0.0, true, false, ball.NEXT_BLINK.y)
	check.same(eye_art(ball), "eyes_blink.png", "blinking resumes with another mood")
