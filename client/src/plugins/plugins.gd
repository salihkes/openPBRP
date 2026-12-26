# Starts the client half of each plugin the server has enabled, and hands it its messages.
extends Node

const Api := preload("res://src/plugins/plugin_api.gd")
const ENTRY := "res://plugins/%s/plugin.gd"

var _apis := {}


# parts holds the world's nodes a plugin may reach, named as in plugin_api.gd.
func start(parts: Dictionary) -> void:
	Game.plugin_received.connect(_on_received)
	for id: String in Game.plugins:
		await _start_plugin(id, parts)


func _start_plugin(id: String, parts: Dictionary) -> void:
	if not await Packs.need([id]) or not ResourceLoader.exists(ENTRY % id):
		push_error("plugin %s could not be loaded" % id)
		return
	var api := Api.new()
	api.id = id
	for part: String in parts:
		api.set(part, parts[part])
	var plugin: Node = (load(ENTRY % id) as Script).new()
	plugin.name = id
	add_child(plugin)
	_apis[id] = api
	plugin.start(api)


func _on_received(id: String, message: String, data: Dictionary) -> void:
	if _apis.has(id):
		_apis[id].received.emit(message, data)
