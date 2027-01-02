# What another game puts at /root/Game: the members the world's code uses, and a record.
extends Node

signal entered(welcome: Dictionary)
signal ended(reason: String)
signal player_joined(player: Dictionary)
signal player_left(id: int)
signal players_moved(rows: Array)
signal look_changed(id: int, look: Dictionary)
signal chat_received(id: int, speaker: String, text: String)
signal notice_received(text: String, kind: String)
signal plugin_received(id: String, message: String, data: Dictionary)

var me := {}
var players := {}
var plugins := []
var required_plugins := []
# What plugins sent to the server: [id, message, data] each.
var sent := []


func clock() -> float:
	return Time.get_unix_time_from_system()


func send_plugin(id: String, message: String, data: Dictionary) -> void:
	sent.append([id, message, data])


func wear(look: Dictionary) -> void:
	sent.append(["", "look", {"look": look}])
