# A stand-in for the game's 2D interface: a button, a chat line and a list to scroll.
extends Control

const LINES := 40

var button := Button.new()
var chat := LineEdit.new()
var list := ScrollContainer.new()
var presses := 0
var said: Array[String] = []


func _init() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	button.text = "Wave"
	button.position = Vector2(40, 40)
	button.size = Vector2(160, 60)
	button.pressed.connect(func(): presses += 1)
	add_child(button)
	list.position = Vector2(40, 130)
	list.size = Vector2(300, 200)
	var lines := VBoxContainer.new()
	for i in LINES:
		var line := Label.new()
		line.text = "Line %d" % i
		lines.add_child(line)
	list.add_child(lines)
	add_child(list)
	chat.placeholder_text = "Say something"
	chat.max_length = 200
	chat.anchor_top = 1.0
	chat.anchor_bottom = 1.0
	chat.anchor_right = 1.0
	chat.offset_left = 200.0
	chat.offset_right = -200.0
	chat.offset_top = -70.0
	chat.offset_bottom = -20.0
	chat.text_submitted.connect(_on_submitted)
	add_child(chat)


func _on_submitted(text: String) -> void:
	said.append(text)
	chat.clear()
	chat.release_focus()
