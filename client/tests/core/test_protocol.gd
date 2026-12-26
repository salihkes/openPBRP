# The client handles every message the server may send and sends only what the contract allows.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const CONTRACT := "res://../protocol/messages.json"
const SOURCE := "res://src"
const SENT := "Net\\.send\\(\"(\\w+)\""
const FROM_SERVER := ["server", "both"]
const FROM_CLIENT := ["client", "both"]


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var check := Checks.new()
	var messages: Dictionary = JsonFile.read(CONTRACT)["messages"]
	var handled: Array = root.get_node("/root/Net").handled()
	var sent := _sent_names(SOURCE)
	for name: String in messages:
		var from: String = messages[name]["from"]
		check.same(name in handled, from in FROM_SERVER, "%s has a handler" % name)
		check.same(name in sent, from in FROM_CLIENT, "%s is sent by the client" % name)
	for name: String in handled + sent:
		check.ok(messages.has(name), "%s is in the contract" % name)
	check.finish(self, "test_protocol.gd", messages.size() * 2)


func _sent_names(folder: String) -> Array:
	var pattern := RegEx.create_from_string(SENT)
	var names := {}
	for path in _scripts(folder):
		for found in pattern.search_all(FileAccess.get_file_as_string(path)):
			names[found.get_string(1)] = true
	return names.keys()


func _scripts(folder: String) -> Array:
	var found := []
	for name in DirAccess.get_files_at(folder):
		if name.get_extension() == "gd":
			found.append(folder.path_join(name))
	for name in DirAccess.get_directories_at(folder):
		found.append_array(_scripts(folder.path_join(name)))
	return found
