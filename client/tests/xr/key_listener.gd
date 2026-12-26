# Counts the key presses that nothing took first, as the game's own listeners would get them.
extends Node

var heard := 0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		heard += 1
