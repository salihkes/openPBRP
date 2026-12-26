# Stands in for the Packs autoload in tests: answers after a network-like wait and keeps count.
extends Node

const BLOBS := "res://../server/assets/blobs/"

var wait_frames := Vector2i(2, 8)
var bytes_served := 0
var blobs_served := 0
var most_at_once := 0
# Every pack asked for through need(), and the ones it is to refuse.
var needed := []
var refused := []

var _waiting := 0
var _random := RandomNumberGenerator.new()


func is_local() -> bool:
	return false


func blob(sha: String, extension: String) -> PackedByteArray:
	await _wait()
	var path := ProjectSettings.globalize_path(BLOBS) + "%s.%s" % [sha, extension]
	var bytes := FileAccess.get_file_as_bytes(path)
	bytes_served += bytes.size()
	blobs_served += 1
	return bytes


func need(ids: Array) -> bool:
	await _wait()
	needed.append_array(ids)
	return ids.all(func(id: String) -> bool: return not id in refused)


func _wait() -> void:
	_waiting += 1
	most_at_once = maxi(most_at_once, _waiting)
	for i in _random.randi_range(wait_frames.x, wait_frames.y):
		await get_tree().process_frame
	_waiting -= 1
