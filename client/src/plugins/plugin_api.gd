# What a plugin's client half may reach: the world's nodes, its own messages and its own pages.
extends RefCounted

# Messages sent before the plugin started are gone: a plugin asks for its state when it starts.
signal received(message: String, data: Dictionary)

const Services := preload("res://src/core/services.gd")
const PAGE := "/api/plugin/%s/%s"

var id := ""
var planet: Node3D
var player: Node3D
var players: Node3D
var camera_rig: Node3D
var interface: Control
var hud: Control
# Plays a named sound: sounds.play(event, null or a point of the scene).
var sounds: Node


func send(message: String, data: Dictionary = {}) -> void:
	Services.game().send_plugin(id, message, data)


# Gets one of the plugin's own pages from the server. Returns {code, data, retry_after}.
func fetch(path: String) -> Dictionary:
	return await Services.net().api(PAGE % [id, path])


func role() -> String:
	return Services.game().me.get("role", "")
