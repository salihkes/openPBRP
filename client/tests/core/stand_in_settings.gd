# What another game puts at /root/Settings: the viewer's choices the world's code reads.
extends Node

signal changed(key: String)

var values := {
	"show_name_tags": true, "quality": 1, "players_limited": true, "players_distance": 300.0,
}


func value(key: String) -> Variant:
	return values[key]


func put(key: String, chosen: Variant) -> void:
	values[key] = chosen
	changed.emit(key)
