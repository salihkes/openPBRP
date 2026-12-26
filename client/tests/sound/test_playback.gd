# Playing by name: silence before setup and the first press, gaps, groups, variety and places.
extends "res://tests/sound/harness.gd"

const PLAYS := 40

var _sounds: Node


func run() -> void:
	_sounds = add_sounds()
	_stays_silent_before_setup()
	await _stays_silent_before_the_first_press()
	_keeps_the_least_gap()
	_plays_one_of_a_group()
	_varies_its_files()
	_places_what_has_a_place()
	_swaps_sets()


func _stays_silent_before_setup() -> void:
	_sounds.play("ui_click")
	_sounds.play("hop", SPOT)
	_sounds.advance(STEP)
	checks.ok(heard.is_empty(), "nothing plays before setup")
	checks.ok(_sounds.get_child_count() == 0, "and no voice exists yet")
	checks.ok(get_nodes_in_group("sounds") == [_sounds], "the node is in the group 'sounds'")


# Fifty events before any press must not come out when the press arrives.
func _stays_silent_before_the_first_press() -> void:
	_sounds.setup(null, null, null)
	for i in 50:
		_sounds.play(["jump", "ui_click", "notice", "chat_send", "land"][i % 5])
		_sounds.advance(STEP)
	checks.ok(heard.is_empty(), "nothing plays before the first press")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	Input.parse_input_event(wheel)
	await process_frame
	await process_frame
	_sounds.play("jump")
	checks.ok(heard.is_empty(), "the mouse wheel is not a press")
	await press_a_key()
	advance(_sounds, 0.5)
	checks.ok(heard.is_empty(), "what was asked for before the press never comes out")
	_sounds.play("jump")
	checks.same(events(), ["jump"], "after the press an event plays at once")
	_sounds.play("no_such_event")
	checks.same(events(), ["jump"], "an unknown event is ignored")


func _keeps_the_least_gap() -> void:
	heard.clear()
	advance(_sounds, 1.0)
	for i in 5:
		_sounds.play("jump")
	checks.same(events(), ["jump"], "five plays in one frame sound once")
	advance(_sounds, 0.1)
	_sounds.play("jump")
	checks.ok(events().size() == 1, "still held back inside the gap of 0.15 s")
	advance(_sounds, 0.1)
	_sounds.play("jump")
	checks.ok(events().size() == 2, "plays again once the gap has passed")


func _plays_one_of_a_group() -> void:
	heard.clear()
	advance(_sounds, 1.0)
	_sounds.play("ui_click")
	_sounds.play("window_close")
	_sounds.play("ui_click")
	checks.ok(heard.is_empty(), "interface events wait for the end of the frame")
	_sounds.advance(STEP)
	checks.same(events(), ["window_close"],
		"the window closing is heard, not the click that closed it")
	advance(_sounds, 1.0)
	_sounds.play("window_close")
	_sounds.play("notice")
	_sounds.play("window_open")
	_sounds.advance(STEP)
	checks.same(events(), ["window_close", "notice"], "a notice outweighs the windows it closes")


func _varies_its_files() -> void:
	heard.clear()
	for i in PLAYS:
		advance(_sounds, 0.2)
		_sounds.play("hop")
	var repeats := 0
	var distinct := {}
	for i in files().size():
		distinct[files()[i]] = true
		repeats += int(i > 0 and files()[i] == files()[i - 1])
	checks.same(heard.size(), PLAYS, "every one of the plays sounded")
	checks.same(repeats, 0, "no file plays twice running")
	checks.same(distinct.size(), 5, "all five walking sounds are used")


func _places_what_has_a_place() -> void:
	heard.clear()
	advance(_sounds, 1.0)
	_sounds.play("hop", SPOT)
	checks.ok(heard.is_empty(), "a placed sound without a listener is dropped")
	var ear := add_ear(SPOT + Vector3.UP * 3.0)
	_sounds.play("hop", SPOT + Vector3.RIGHT * 30.0)
	checks.ok(heard.is_empty(), "a hop 30 m away is out of earshot")
	var nearby := SPOT + Vector3.RIGHT * 8.0
	_sounds.play("hop", nearby)
	_sounds.play("hop")
	checks.same(events(), ["hop", "hop"],
		"a hop nearby plays, and does not hold back the player's own")
	var spatial := used_voices(_sounds, "AudioStreamPlayer3D")
	checks.ok(spatial.size() == 1 and spatial[0].position.is_equal_approx(nearby),
		"the hop nearby plays from its place")
	checks.ok(spatial[0].max_distance == 24.0 and spatial[0].max_db == spatial[0].volume_db,
		"and fades out by its distance without ever exceeding its volume")
	advance(_sounds, 1.0)
	_sounds.play("ui_click", SPOT)
	_sounds.advance(STEP)
	var busy := used_voices(_sounds, "AudioStreamPlayer3D")
	checks.ok(events()[-1] == "ui_click" and busy.size() == 1,
		"an event without a place plays flat")
	ear.free()


func _swaps_sets() -> void:
	heard.clear()
	advance(_sounds, 1.0)
	checks.ok(_sounds.use("hop", "clay_synth"), "an event can be switched to another of its sets")
	checks.ok(not _sounds.use("hop", "nonsense"), "but not to a set it does not have")
	_sounds.play("hop")
	advance(_sounds, 1.0)
	_sounds.play("hop_run")
	checks.ok(files().all(func(file: String): return file.begins_with("clay_step_")),
		"the walk and the run that borrows from it both play the new set: %s" % [files()])
