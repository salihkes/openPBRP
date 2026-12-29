# Stands in for the Packs autoload in interface tests: a catalog to set, and packs that take time.
extends Node

signal download_progress(label: String, received: int, total: int)
signal download_finished(label: String)

var catalog_entries := {}
var sizes := {}
var frames := 0
var quick := []
var asked := []
var failing := []
# The path and hash of each file asked for.
var files := []


func need(ids: Array) -> bool:
	asked.append_array(ids)
	if not ids.all(func(id): return quick.has(id)):
		for i in frames:
			await get_tree().process_frame
	return ids.all(func(id): return not failing.has(id))


func catalog() -> Dictionary:
	return catalog_entries


func prepare() -> bool:
	return true


func has_pack(_id: String) -> bool:
	return true


func pending_bytes(ids: Array) -> int:
	var total := 0
	for id in ids:
		total += sizes.get(id, 0)
	return total


func verified(path: String, sha: String, _progress := Callable()) -> PackedByteArray:
	files.append([path, sha])
	return PackedByteArray()
