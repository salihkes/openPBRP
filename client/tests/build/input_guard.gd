# Keeps the real keyboard and pointer of the person at the machine out of a windowed run.
extends Node

# The device the run's own key and pointer events claim to come from.
const OWN_DEVICE := 7

var dropped := 0


# The last node of the tree sees input first.
func _process(_delta: float) -> void:
	if get_index() != get_parent().get_child_count() - 1:
		get_parent().move_child(self, -1)


func _input(event: InputEvent) -> void:
	var is_real := event is InputEventKey or event is InputEventMouse
	if is_real and event.device != OWN_DEVICE:
		dropped += 1
		get_viewport().set_input_as_handled()
