# Starts the client half of each plugin the server has enabled, and hands it its messages.
extends Node3D

const Api := preload("res://src/plugins/plugin_api.gd")
const Services := preload("res://src/core/services.gd")
const PlanetSpace := preload("res://src/core/planet_space.gd")
const ENTRY := "res://plugins/%s/plugin.gd"
const PLANET := "planet"

var _apis := {}
var _planet: Node3D


# What a plugin draws under its own node is placed in the planet's own metres.
func _process(_delta: float) -> void:
	PlanetSpace.keep(self, _planet)


# parts holds the world's nodes a plugin may reach, named as in plugin_api.gd. Returns once the
# plugins the server requires have started, false if one could not; the others start afterwards.
func start(parts: Dictionary) -> bool:
	_planet = parts.get(PLANET)
	PlanetSpace.keep(self, _planet)
	var game := Services.game()
	game.plugin_received.connect(_on_received)
	for id: String in game.required_plugins:
		if not await _start_plugin(id, parts):
			return false
	_start_optional(parts)
	return true


func _start_optional(parts: Dictionary) -> void:
	for id: String in Services.game().plugins:
		if not _apis.has(id):
			await _start_plugin(id, parts)


func _start_plugin(id: String, parts: Dictionary) -> bool:
	if not await Services.packs().need([id]) or not ResourceLoader.exists(ENTRY % id):
		push_error("plugin %s could not be loaded" % id)
		return false
	var api := Api.new()
	api.id = id
	for part: String in parts:
		api.set(part, parts[part])
	var plugin: Node = (load(ENTRY % id) as Script).new()
	plugin.name = id
	add_child(plugin)
	_apis[id] = api
	plugin.start(api)
	return true


func _on_received(id: String, message: String, data: Dictionary) -> void:
	if _apis.has(id):
		_apis[id].received.emit(message, data)
