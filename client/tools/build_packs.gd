# Builds the content and plugin packs and writes the server's unsigned manifest.
extends SceneTree

const Inspector := preload("res://src/packs/pack_inspector.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const FOLDER_BY_KIND := {
	Inspector.KIND_DATA: "res://content",
	Inspector.KIND_CODE: "res://plugins",
}
const SETTINGS := "res://content/packs.json"
const CATALOG := "res://content/catalog.json"
const ASSETS := "res://../server/assets"
const SERVERS := "res://../server/config/servers.json"
const MANIFEST := ASSETS + "/manifest.json"
# Every pack of every server; tools/build/worlds.py makes each server's own manifest from it.
const ALL_PACKS := "res://../output/all_packs.json"
const SCRATCH := "user://pack_build.pck"
const SKIPPED_EXTENSIONS := ["uid", "md"]

# Map pack -> patterns of the files in its folder that stay out of it.
var _left_out := {}


func _init() -> void:
	var has_servers := FileAccess.file_exists(SERVERS)
	if has_servers:
		_read_left_out()
	var settings := JsonFile.read(SETTINGS)
	var packs := {}
	DirAccess.make_dir_recursive_absolute(ASSETS + "/blobs")
	for kind: String in FOLDER_BY_KIND:
		if not _build_kind(kind, settings.get("required", []), packs):
			quit(1)
			return
	var manifest := {"version": 1, "packs": packs, "catalog": JsonFile.read(CATALOG)}
	# The inventory follows the catalog order so matching pieces share a page.
	var output := ALL_PACKS if has_servers else MANIFEST
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	FileAccess.open(output, FileAccess.WRITE).store_string(
		JSON.stringify(manifest, "\t", false)
	)
	quit(0)


func _read_left_out() -> void:
	for server: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(SERVERS)):
		if server.has("exclude"):
			_left_out[server["settings"]["body"]] = server["exclude"]


func _build_kind(kind: String, required: Array, packs: Dictionary) -> bool:
	for id: String in DirAccess.get_directories_at(FOLDER_BY_KIND[kind]):
		if packs.has(id):
			push_error("two packs are named %s" % id)
			return false
		var entry := _build(id, kind)
		if entry.is_empty():
			return false
		entry["required"] = id in required
		packs[id] = entry
		print("%s  %s  %s  %d bytes" % [entry["sha256"].left(12), kind, id, entry["size"]])
	return true


func _build(id: String, kind: String) -> Dictionary:
	var files := _pack_files("%s/%s" % [FOLDER_BY_KIND[kind], id], kind)
	if files.is_empty():
		push_error("pack %s has no files or holds code it may not" % id)
		return {}
	files.sort()
	var packer := PCKPacker.new()
	packer.pck_start(SCRATCH)
	for file in files:
		packer.add_file(file, file)
	packer.flush()
	var why := Inspector.refusal(SCRATCH, id, kind)
	if why != "":
		push_error("pack %s refused: %s" % [id, why])
		return {}
	var sha := FileAccess.get_sha256(SCRATCH)
	var bytes := FileAccess.get_file_as_bytes(SCRATCH)
	FileAccess.open("%s/blobs/%s.pck" % [ASSETS, sha], FileAccess.WRITE).store_buffer(bytes)
	return {"sha256": sha, "size": bytes.size(), "kind": kind}


# Imported sources are replaced by what the importer made of them.
func _pack_files(folder: String, kind: String) -> Array:
	var files := []
	for path: String in _walk(folder):
		if _is_left_out(folder, path):
			continue
		var extension := path.get_extension().to_lower()
		if extension in SKIPPED_EXTENSIONS or FileAccess.file_exists(path + ".import"):
			continue
		if extension in Inspector.CODE_EXTENSIONS and kind != Inspector.KIND_CODE:
			return []
		files.append(path)
		if extension == "import":
			files.append_array(_imported(path))
	return files


func _imported(import_file: String) -> Array:
	var config := ConfigFile.new()
	config.load(import_file)
	var made := []
	for file in config.get_value("deps", "dest_files", []):
		if not file in made:
			made.append(file)
	return made


func _walk(folder: String) -> Array:
	var found := []
	for name in DirAccess.get_files_at(folder):
		found.append("%s/%s" % [folder, name])
	for name in DirAccess.get_directories_at(folder):
		found.append_array(_walk("%s/%s" % [folder, name]))
	return found


func _is_left_out(folder: String, path: String) -> bool:
	var patterns: Array = _left_out.get(folder.get_file(), [])
	return patterns.any(path.trim_prefix(folder + "/").match)
