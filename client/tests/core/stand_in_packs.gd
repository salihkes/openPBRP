# What another game puts at /root/Packs, answered from this machine's folders.
extends Node

const JsonFile := preload("res://src/core/json_file.gd")
const CONTENT := "res://content"
const PLUGINS := "res://plugins"
const CATALOG := CONTENT + "/catalog.json"
const SERVER_FILES := "res://../server"

# The packs asked for.
var asked := []


func catalog() -> Dictionary:
	return JsonFile.read(CATALOG)


func has_pack(id: String) -> bool:
	return [CONTENT, PLUGINS].any(func(folder: String) -> bool:
		return DirAccess.dir_exists_absolute(folder.path_join(id)))


func need(ids: Array) -> bool:
	asked.append_array(ids)
	await get_tree().process_frame
	return ids.all(has_pack)


func verified(path: String, sha: String) -> PackedByteArray:
	await get_tree().process_frame
	var file := SERVER_FILES + path.get_slice("?", 0)
	if not FileAccess.file_exists(file) or FileAccess.get_sha256(file) != sha:
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(file)


func is_local() -> bool:
	return true


func blob(_sha: String, _extension: String) -> PackedByteArray:
	return PackedByteArray()
