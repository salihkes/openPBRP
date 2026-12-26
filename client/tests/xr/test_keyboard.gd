# The floating keyboard: typing into the chat line with the laser, in both layouts.
extends "res://tests/xr/harness.gd"

const Keyboard := preload("res://src/xr/keyboard.gd")
const LEFT: String = Layouts.ARROWS[Layouts.LEFT]
const RIGHT: String = Layouts.ARROWS[Layouts.RIGHT]

var _board: Node3D


func run() -> void:
	at_least = 21
	enter_simulated()
	_board = xr.keyboard
	place(Vector3.BACK, 0.0)
	await settle()
	click(xr.panel, interface.chat)
	await settle()
	_floats_under_the_view()
	await _types_in_english()
	await _types_in_turkish()
	await _edits()
	await _hides()
	xr.leave()


func _has(caption: String) -> bool:
	return key_marked(_board, caption) != null


func _shown_text() -> String:
	var preview: Label = _board.viewport.find_child(Keyboard.PREVIEW_NAME, true, false)
	return preview.text


func _strike(caption: String) -> void:
	var key := key_marked(_board, caption)
	if key == null:
		check.ok(false, "the keyboard has a key marked %s" % caption)
		return
	click(_board, key)
	await settle()


func _strike_each(captions: Array) -> void:
	for caption: String in captions:
		await _strike(caption)


func _floats_under_the_view() -> void:
	var up: Vector3 = player.global_position.normalized()
	var away: Vector3 = _board.global_position - head().global_position
	check.ok(_board.visible, "the keyboard is up")
	check.ok(away.dot(up) < -0.3 and away.length() < 1.0, "within reach below the view")
	check.ok(_board.global_basis.z.dot(-away) > 0.0, "facing the head")
	check.ok(_has(layout_offer(TURKISH)), "and starts on English, offering Turkish")
	check.ok(_has("q") and not _has("ğ"), "which has q and no ğ")


func _types_in_english() -> void:
	await _strike_each([key_word(ENGLISH, Layouts.SHIFT), "H", "e", "l", "l", "o"])
	check.same(interface.chat.text, "Hello", "the laser types Hello")
	check.same(_shown_text(), "Hello|", "the keyboard shows what is typed")
	await _strike(key_word(ENGLISH, Layouts.ENTER))
	check.same(interface.said, ["Hello"] as Array[String], "Enter sends it as the Enter key would")
	check.ok(_board.visible, "the keyboard stays up for the next line")


func _types_in_turkish() -> void:
	var shift := key_word(TURKISH, Layouts.SHIFT)
	await _strike(layout_offer(TURKISH))
	check.ok(_has(layout_offer(ENGLISH)), "the layout key switches to Turkish")
	check.ok(_has("ğ") and _has("ı"), "which has ğ and the dotless ı")
	await _strike_each([shift, "H", "e", "l", "l", "o"])
	check.same(interface.chat.text, "Hello", "typing takes the chat line up again")
	await _strike(key_word(TURKISH, Layouts.SPACE))
	await _strike_each(["ı", "ş", "ı", "ğ", shift, "İ", shift, "I", "ç", "ö", "ü"])
	check.same(interface.chat.text, "Hello ışığİIçöü", "Turkish letters keep their own capitals")
	await _strike(key_word(TURKISH, Layouts.ENTER))
	check.ok(interface.said.size() == 2 and interface.said[1] == "Hello ışığİIçöü",
			"and Enter sends the line")
	await _strike(layout_offer(ENGLISH))
	check.ok(_has(layout_offer(TURKISH)), "the layout key switches back to English")


func _edits() -> void:
	var shift := key_word(ENGLISH, Layouts.SHIFT)
	await _strike_each([shift, shift, "A", "B", shift, "c"])
	check.same(interface.chat.text, "ABc", "Shift twice locks capitals until pressed again")
	await _strike_each([LEFT, LEFT, key_word(ENGLISH, Layouts.BACK), RIGHT])
	await _strike_each([key_word(ENGLISH, Layouts.SYMBOLS), "7"])
	await _strike_each([key_word(ENGLISH, Layouts.LETTERS), "d"])
	check.same(interface.chat.text, "B7dc", "arrows, Delete and the symbols page edit the line")


func _hides() -> void:
	await _strike(key_word(ENGLISH, Layouts.HIDE))
	check.ok(not _board.visible, "the Hide key puts the keyboard away")
	check.ok(not interface.chat.has_focus(), "and lets go of the chat line")
	click(xr.panel, interface.chat)
	await settle()
	check.ok(_board.visible, "the chat line brings it back")
	tap("left", Hand.UPPER_INPUT)
	check.ok(not _board.visible, "hiding the panel puts the keyboard away too")
