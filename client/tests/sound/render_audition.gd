# Opens the audition board, presses its buttons as a player would and saves a picture of it.
extends SceneTree

const SHOT := "res://../output/sound/audition.png"


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var board: Control = load("res://tests/sound/audition.tscn").instantiate()
	root.add_child(board)
	for i in 5:
		await process_frame
	var plays := board.find_children("*", "Button", true, false).filter(
		func(button: Button): return button.text == "Play"
	)
	var pickers := board.find_children("*", "OptionButton", true, false)
	print("%d events, %d with alternatives" % [plays.size(), pickers.size()])
	await _click(plays[0])
	pickers[0].select(2)
	pickers[0].item_selected.emit(2)
	for i in 5:
		await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT.get_base_dir()))
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(SHOT))
	print("status: ", board.find_children("*", "Label", true, false)[1].text)
	quit()


func _click(control: Control) -> void:
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = control.get_global_rect().get_center()
		click.global_position = click.position
		Input.parse_input_event(click)
		await process_frame
		await process_frame
