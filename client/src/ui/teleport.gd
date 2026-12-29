# The "TELEPORT" window: a button for each place this server lets players go to.
extends "res://src/ui/window.gd"

signal place_chosen(id: String)

const WIDTH := 350.0


func _init(places: Array) -> void:
	super("TELEPORT", WIDTH)
	for place: Dictionary in places:
		var button := UiTheme.button(place["title"], place_chosen.emit.bind(place["id"]))
		button.name = place["id"]
		body.add_child(button)
