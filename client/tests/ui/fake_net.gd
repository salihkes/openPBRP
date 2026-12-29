# Stands in for the Net autoload in interface tests: scripted answers and a record of requests.
extends Node

signal socket_opened
signal socket_closed(code: int, reason: String)

const UNREACHABLE := {"code": 0, "data": {}}

var servers := []
var path := ""
var replies := {}
var calls := []
var sent := []


func api(target: String, body: Variant = null) -> Dictionary:
	calls.append([target, body])
	await get_tree().process_frame
	var reply: Variant = replies.get(target, UNREACHABLE)
	return reply.call(body) if reply is Callable else reply


func send(type: String, fields: Dictionary = {}) -> void:
	sent.append([type, fields])


func download(_path: String, _progress := Callable()) -> PackedByteArray:
	return PackedByteArray()


func on(_type: String, _handler: Callable) -> void:
	pass


func open_socket(_path: String) -> void:
	pass


func close_socket() -> void:
	pass
