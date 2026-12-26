# The interface heard from outside: buttons, choices, windows, the map and the real HUD.
extends "res://tests/sound/harness.gd"

var _sounds: Node
var _interface: Control


func run() -> void:
	_interface = Control.new()
	_interface.theme = load("res://src/ui/ui_theme.gd").make()
	root.add_child(_interface)
	_interface.size = Vector2(1152, 720)
	var early := Button.new()
	_interface.add_child(early)
	_sounds = add_sounds()
	_sounds.setup(null, null, _interface)
	await press_a_key()
	_hears_buttons(early)
	_hears_windows()
	_hears_the_map()
	_hears_the_real_interface()


# What one frame of the interface sounded like.
func _frame() -> Array:
	_sounds.advance(STEP)
	var sounded := events()
	heard.clear()
	advance(_sounds, 1.0)
	return sounded


func _hears_buttons(early: Button) -> void:
	early.pressed.emit()
	checks.ok(_frame() == ["ui_click"], "a button that was there before the sounds is heard")
	var row := HBoxContainer.new()
	var late := Button.new()
	var choice := Button.new()
	choice.toggle_mode = true
	row.add_child(late)
	row.add_child(choice)
	_interface.add_child(row)
	late.pressed.emit()
	checks.ok(_frame() == ["ui_click"], "a button added later, inside something else, is heard")
	choice.pressed.emit()
	checks.ok(_frame() == ["ui_tab"], "a button that stays down sounds as a switch")
	var tabs := TabBar.new()
	tabs.add_tab("one")
	tabs.add_tab("two")
	_interface.add_child(tabs)
	tabs.current_tab = 1
	checks.ok(_frame() == ["ui_tab"], "a tab bar sounds as a switch")
	var outside := Button.new()
	root.add_child(outside)
	outside.pressed.emit()
	checks.ok(_frame().is_empty(), "a button outside the interface is not heard")
	row.get_parent().remove_child(row)
	_interface.add_child(row)
	late.pressed.emit()
	checks.ok(_frame() == ["ui_click"], "a button moved within the interface is heard once")


func _hears_windows() -> void:
	var window: PanelContainer = load("res://src/ui/window.gd").new("Test", 300.0)
	window.hide()
	_interface.add_child(window)
	window.close_requested.connect(window.hide)
	checks.ok(_frame().is_empty(), "a window added hidden makes no sound")
	window.show()
	checks.ok(_frame() == ["window_open"], "showing a window sounds as opening")
	window.close.pressed.emit()
	checks.ok(_frame() == ["window_close"], "its close button sounds as closing, not as a click")
	window.show()
	_frame()
	_interface.hide()
	checks.ok(_frame() == ["window_close"], "hiding everything closes the window it held")
	window.hide()
	window.show()
	checks.ok(_frame().is_empty(), "a window toggled while nothing is shown makes no sound")
	_interface.show()
	checks.ok(_frame() == ["window_open"], "and it opens again with the interface")
	window.free()
	checks.ok(_frame().is_empty(), "a window that is freed makes no sound")


func _hears_the_map() -> void:
	var map: Control = load("res://tests/sound/map_stub.gd").new()
	map.hide()
	_interface.add_child(map)
	var opener := Button.new()
	_interface.add_child(opener)
	opener.pressed.connect(map.show)
	opener.pressed.emit()
	checks.ok(_frame() == ["map_open"], "the map opening outweighs the button that opened it")
	map.hide()
	checks.ok(_frame() == ["map_close"], "and it is heard closing")


func _hears_the_real_interface() -> void:
	var hud: Control = load("res://src/ui/hud.gd").new()
	_interface.add_child(hud)
	_frame()
	hud.find_child("Help", true, false).pressed.emit()
	checks.ok(_frame() == ["window_open"], "the real toolbar's help button opens the help window")
	var help: Control = hud.get_node("Help")
	help.close.pressed.emit()
	checks.ok(_frame() == ["window_close"], "and its close button closes it")
	hud.find_child("Moods", true, false).pressed.emit()
	checks.ok(_frame() == ["window_open"], "the mood picker opens as a window")
	hud.get_node("Moods").find_children("*", "Button", true, false)[0].pressed.emit()
	checks.ok(_frame() == ["window_close"], "and picking a mood closes it")
	root.get_node("Game").notice_received.emit("Hello", "info")
	checks.ok(_frame() == ["notice"], "the orange notice sounds as a notice")
	hud.get_node("Notice").find_child("Answer", true, false).pressed.emit()
	checks.ok(_frame() == ["ui_click"], "and answering it is a click")
