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
const BLOBS := ASSETS + "/blobs"
const MANIFEST := ASSETS + "/manifest.json"
# Every pack of every server; tools/build/worlds.py makes each server's own manifest from it.
const ALL_PACKS := "res://../output/all_packs.json"
const SCRATCH := "user://pack_build.pck"
const SKIPPED_EXTENSIONS := ["uid", "md"]
# The pack of code that shows the world inside another game's client, for a server that names
# it among its shared packs.
const GUEST_PACK := "guest_planet"
# It holds these, a folder whole and a file alone, and everything they name, and no more.
const GUEST_ROOTS := [
	"res://src/planet",
	"res://src/sky",
	"res://src/water",
	"res://src/weather",
	"res://src/galaxy",
	"res://src/plugins",
	"res://src/character/players.gd",
	"res://src/sound/sounds.gd",
	"res://src/ui/guest_windows.gd",
	"res://assets/ui/chrome",
	"res://assets/fonts/arimo_licence.txt",
]
# What a host has from packs of their own, or does without.
const GUEST_ELSEWHERE := ["res://content/*"]
# What a host never runs: the player's own body, camera and controls, the screens and their
# music, the galaxy map. Guest code that names any of it could not be loaded there.
const GUEST_NEVER := [
	"res://src/character/player.gd",
	"res://src/character/camera_rig.gd",
	"res://src/character/touch_controls.gd",
	"res://src/sound/loading_music.gd",
	"res://src/galaxy/galaxy_map.gd",
	"res://src/galaxy/map_*",
	"res://src/ui/*",
	"res://src/world/*",
	"res://src/xr/*",
	"res://src/net/*",
	"res://src/packs/*",
	"res://plugins/*",
]
# The parts of the interface a host shows: what a name tag and a speech balloon need, a player's
# card and a notice of the server.
const GUEST_ALLOWED := [
	"res://src/ui/font_coverage.gd",
	"res://src/ui/guest_windows.gd",
	"res://src/ui/player_card.gd",
	"res://src/ui/inventory.gd",
	"res://src/ui/looks.gd",
	"res://src/ui/portrait.gd",
	"res://src/ui/avatar_stage.gd",
	"res://src/ui/tile_painter.gd",
	"res://src/ui/server_notice.gd",
	"res://src/ui/ui_theme.gd",
	"res://src/ui/backdrop.gdshader",
]
const GUEST_TEXT := ["gd", "gdshader", "gdshaderinc"]
const PICTURE := "svg"
const SCRIPT := "gd"
const IMPORT_SUFFIX := ".import"
const UID_SUFFIX := ".uid"
const AUTOLOAD_SETTING := "autoload/"
const COMMENT := "#"
const QUOTES := ["\"", "'"]
# What declares a name of a script's own, which then hides an autoload of that name.
const DECLARES := "\\b(?:const|var|class|enum|signal|func|for)\\s+%s\\b"
# After "--": the packs to build, comma separated. The others stay as the last build left them.
const ONLY := "--only="
# After "--": a pack another game built, as <id>=<its whole path>, to take in as a visitor's
# pack, and the folders its files are in, comma separated. Nothing else is built then.
const TAKE := "--take="
const HOMES := "--homes="
# After "--", comma separated: the visitors' packs already taken whose folders this one shares.
# Left out, a pack taken again stands beside those it stood beside before.
const BESIDE := "--beside="
const TAKEN_AS := "="
const PACK_ID := "\\A[a-z0-9_]+\\z"
const TAKE_SCRATCH := "user://pack_take.pck"

# Map pack -> patterns of the files in its folder that stay out of it.
var _left_out := {}
var _only := PackedStringArray()
# The pack to take, as [id, path], and its folders.
var _take := PackedStringArray()
var _homes := []
var _beside: Variant = null
# The packs as the last build listed them.
var _last := {}
var _built := {}


func _init() -> void:
	var has_servers := FileAccess.file_exists(SERVERS)
	if has_servers:
		_read_left_out()
	var output := ALL_PACKS if has_servers else MANIFEST
	if not _read_arguments():
		quit(1)
		return
	_last = listed(output)
	var packs: Dictionary = _last if _is_partial() else {}
	DirAccess.make_dir_recursive_absolute(BLOBS)
	if not (_build_own(packs) and _take_pack(packs)):
		quit(1)
		return
	if not _is_partial():
		packs.merge(kept_visitors(_last, BLOBS))
	var manifest := {"version": 1, "packs": packs, "catalog": JsonFile.read(CATALOG)}
	# The inventory follows the catalog order so matching pieces share a page.
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	FileAccess.open(output, FileAccess.WRITE).store_string(
		JSON.stringify(manifest, "\t", false)
	)
	quit(0)


func _read_left_out() -> void:
	for server: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(SERVERS)):
		if server.has("exclude"):
			_left_out[server["settings"]["body"]] = server["exclude"]


# The packs the last build listed. A size is read back as the whole number it was written as,
# so a pack that is left alone is listed again to the letter.
static func listed(output: String) -> Dictionary:
	var packs: Dictionary = JsonFile.read(output).get("packs", {})
	for entry: Dictionary in packs.values():
		if entry.has("size"):
			entry["size"] = int(entry["size"])
	return packs


# False when the arguments after "--" ask for a pack to be taken in a way that cannot be done.
func _read_arguments() -> bool:
	var takes := 0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(ONLY):
			_only = argument.trim_prefix(ONLY).split(",", false)
		elif argument.begins_with(HOMES):
			_homes = Array(argument.trim_prefix(HOMES).split(",", false))
		elif argument.begins_with(BESIDE):
			_beside = Array(argument.trim_prefix(BESIDE).split(",", false))
		elif argument.begins_with(TAKE):
			_take = argument.trim_prefix(TAKE).split(TAKEN_AS, false, 1)
			takes += 1
	if takes > 1 or (takes == 1 and _take.size() != 2):
		push_error("--take names one pack, as <id>=<path>")
		return false
	if takes == 0 and not _homes.is_empty():
		push_error("--homes names the folders of the pack --take names")
		return false
	if takes == 0 and _beside != null:
		push_error("--beside names the packs beside the pack --take names")
		return false
	return true


# A run that names packs or takes one leaves every other pack as the last build left it.
func _is_partial() -> bool:
	return not (_only.is_empty() and _take.is_empty())


func _builds(id: String) -> bool:
	return id in _only or not _is_partial()


# Builds this game's own packs: all of them, or those --only names.
func _build_own(packs: Dictionary) -> bool:
	var required: Array = JsonFile.read(SETTINGS).get("required", [])
	for kind: String in FOLDER_BY_KIND:
		if not _build_kind(kind, required, packs):
			return false
	if not _build_guest(packs):
		return false
	if not _built.has_all(Array(_only)):
		push_error("--only names a pack that does not exist")
		return false
	return true


func _take_pack(packs: Dictionary) -> bool:
	if _take.is_empty():
		return true
	var why := take(_take[0], _take[1], _homes, BLOBS, packs, _beside)
	if why != "":
		push_error("pack %s not taken: %s" % [_take[0], why])
		return false
	var entry: Dictionary = packs[_take[0]]
	print("%s  visitor  %s  %d bytes" % [entry["sha256"].left(12), _take[0], entry["size"]])
	return true


# Stores and lists a pack another game built, as it is; returns "" or why it was not taken.
# A null beside keeps the packs it stood beside before.
static func take(
	id: String, source: String, homes: Array, blobs: String, packs: Dictionary,
	beside: Variant = null
) -> String:
	var why := take_id_refusal(id, packs)
	if why == "":
		why = _source_refusal(source)
	if why != "":
		return why
	var bytes := FileAccess.get_file_as_bytes(source)
	FileAccess.open(TAKE_SCRATCH, FileAccess.WRITE).store_buffer(bytes)
	why = Inspector.refusal(TAKE_SCRATCH, id, Inspector.KIND_VISITOR, homes)
	var sha := FileAccess.get_sha256(TAKE_SCRATCH)
	var brought := Inspector.files(TAKE_SCRATCH)
	DirAccess.remove_absolute(TAKE_SCRATCH)
	if why != "":
		return why
	var stood: Variant = packs.get(id, {}).get("beside", [])
	var others: Array = beside if beside is Array else (stood if stood is Array else [])
	why = beside_refusal(id, homes, brought, others, blobs, packs)
	if why == "":
		why = _store_blob(blobs, sha, bytes)
	if why != "":
		return why
	packs[id] = {
		"sha256": sha,
		"size": bytes.size(),
		"kind": Inspector.KIND_VISITOR,
		"required": false,
		"homes": homes,
	}
	set_beside(id, others, packs)
	return ""


static func _source_refusal(source: String) -> String:
	if source.contains("://") or not source.is_absolute_path():
		return "%s is not a file's whole path" % source
	return "" if FileAccess.file_exists(source) else "%s is not there" % source


static func _store_blob(blobs: String, sha: String, bytes: PackedByteArray) -> String:
	var blob := "%s/%s.pck" % [blobs, sha]
	DirAccess.make_dir_recursive_absolute(blobs)
	FileAccess.open(blob, FileAccess.WRITE).store_buffer(bytes)
	return "" if FileAccess.get_sha256(blob) == sha else "%s could not be written whole" % blob


# Why a pack may not stand beside these others, or "". No file may be in two of them, and a
# taken pack whose folders meet this one's must be among them.
static func beside_refusal(
	id: String, homes: Array, brought: Array, others: Array, blobs: String, packs: Dictionary
) -> String:
	var paths := {}
	for file: Dictionary in brought:
		paths[file["path"]] = true
	for other_id: Variant in others:
		var other: Variant = packs.get(other_id)
		if other_id == id or not other is Dictionary or not is_visitor(other):
			return "%s is not a visitor's pack taken before" % other_id
		var blob := "%s/%s.pck" % [blobs, other["sha256"]]
		var held := Inspector.files(blob)
		if held.is_empty():
			return "the file of pack %s is not among the blobs" % other_id
		for file: Dictionary in held:
			if paths.has(file["path"]):
				return "%s is also in pack %s" % [file["path"], other_id]
	for other_id: String in packs:
		var other: Dictionary = packs[other_id]
		var is_apart: bool = other_id == id or other_id in others or not is_visitor(other)
		if not is_apart and Inspector.shares_folder(homes, other.get("homes")):
			return "shares a folder with pack %s: name it with --beside" % other_id
	return ""


# Lists a pack beside these others and each of them beside it, and beside no pack else.
static func set_beside(id: String, others: Array, packs: Dictionary) -> void:
	for other_id: String in packs:
		var other: Dictionary = packs[other_id]
		if not is_visitor(other):
			continue
		var listed: Variant = other.get("beside")
		var names: Array = (listed as Array).duplicate() if listed is Array else []
		names.erase(id)
		if other_id == id:
			names = others.duplicate()
		elif other_id in others:
			names.append(id)
		names.sort()
		if not names.is_empty():
			other["beside"] = names
		elif other.has("beside"):
			other.erase("beside")


# Why no pack is taken under this id, or "": an id has one form, and a pack built here keeps
# its name.
static func take_id_refusal(id: String, packs: Dictionary) -> String:
	if RegEx.create_from_string(PACK_ID).search(id) == null:
		return "an id holds lowercase letters, digits and underscores only"
	var has_folder: bool = FOLDER_BY_KIND.values().any(func(folder: String) -> bool:
		return DirAccess.dir_exists_absolute(folder.path_join(id)))
	var is_listed: bool = packs.has(id) and not is_visitor(packs[id])
	if id == GUEST_PACK or has_folder or is_listed:
		return "a pack built here has that name"
	return ""


static func is_visitor(entry: Dictionary) -> bool:
	return entry.get("kind") == Inspector.KIND_VISITOR


# The visitors' packs of the last build whose files are still among the blobs: they are not
# built here, so a build of everything keeps them. One whose file is gone is left out, and said.
static func kept_visitors(last: Dictionary, blobs: String) -> Dictionary:
	var kept := {}
	for id: String in last:
		if not is_visitor(last[id]):
			continue
		if FileAccess.file_exists("%s/%s.pck" % [blobs, last[id]["sha256"]]):
			kept[id] = last[id]
		else:
			print("%s  visitor pack dropped: its file is no longer among the blobs" % id)
	return kept


func _build_kind(kind: String, required: Array, packs: Dictionary) -> bool:
	for id: String in DirAccess.get_directories_at(FOLDER_BY_KIND[kind]):
		if not _builds(id):
			continue
		if _built.has(id) or is_visitor(_last.get(id, {})):
			push_error("two packs are named %s" % id)
			return false
		var entry := _build(id, kind)
		if entry.is_empty():
			return false
		entry["required"] = id in required
		packs[id] = entry
		_built[id] = true
		print("%s  %s  %s  %d bytes" % [entry["sha256"].left(12), kind, id, entry["size"]])
	return true


func _build_guest(packs: Dictionary) -> bool:
	if not _builds(GUEST_PACK):
		return true
	var entry := _packed(GUEST_PACK, Inspector.KIND_GUEST, guest_files())
	if entry.is_empty():
		return false
	entry["required"] = false
	packs[GUEST_PACK] = entry
	_built[GUEST_PACK] = true
	print("%s  guest  %s  %d bytes" % [entry["sha256"].left(12), GUEST_PACK, entry["size"]])
	return true


# The roots' own files and every file of the game they name, each with its id file; [] when
# one of them could not run in another game.
static func guest_files() -> Array:
	var found := {}
	var waiting := []
	for root: String in GUEST_ROOTS:
		waiting.append_array(_guest_root(root))
	while not waiting.is_empty():
		var path: String = waiting.pop_back()
		if found.has(path) or not FileAccess.file_exists(path) or _is_any(path, GUEST_ELSEWHERE):
			continue
		found[path] = true
		if path.get_extension() in GUEST_TEXT:
			waiting.append_array(_named_files(path))
	var unfit := found.keys().filter(_is_unfit_for_guests)
	return [] if not unfit.is_empty() else _as_packed(found.keys())


# A folder's code, less what no host runs, or the one file.
static func _guest_root(root: String) -> Array:
	if FileAccess.file_exists(root):
		return [root]
	return _walk(root).filter(func(path: String) -> bool:
		return path.get_extension() in GUEST_TEXT + [PICTURE] and not _is_kept_from_guests(path))


# The files of the game a script or shader names: whole paths, and includes beside itself.
static func _named_files(path: String) -> Array:
	var source := FileAccess.get_file_as_string(path)
	var files := []
	for hit in RegEx.create_from_string("res://[A-Za-z0-9_./-]+").search_all(source):
		files.append(hit.get_string())
	for hit in RegEx.create_from_string("#include\\s+\"([^\":]+)\"").search_all(source):
		files.append(path.get_base_dir().path_join(hit.get_string(1)).simplify_path())
	return files


static func _is_kept_from_guests(path: String) -> bool:
	return not path in GUEST_ALLOWED and _is_any(path, GUEST_NEVER)


static func _is_any(path: String, patterns: Array) -> bool:
	return patterns.any(path.match)


# Says why a file cannot go to another game: no host runs it, or it names an autoload, which
# another game cannot declare.
static func _is_unfit_for_guests(path: String) -> bool:
	if _is_kept_from_guests(path):
		push_error("guest code names %s, which no host runs" % path)
		return true
	if path.get_extension() != SCRIPT:
		return false
	var named := autoloads_named(FileAccess.get_file_as_string(path), autoloads())
	for hit: Array in named:
		push_error("%s:%d names the autoload %s" % [path, hit[0], hit[1]])
	return not named.is_empty()


# Each file with its id file, and an imported one as what the importer made of it.
static func _as_packed(paths: Array) -> Array:
	var files := []
	for path: String in paths:
		if FileAccess.file_exists(path + IMPORT_SUFFIX):
			files.append(path + IMPORT_SUFFIX)
			files.append_array(_imported(path + IMPORT_SUFFIX))
			continue
		files.append(path)
		if FileAccess.file_exists(path + UID_SUFFIX):
			files.append(path + UID_SUFFIX)
	return files


# The names this project's scripts may use without declaring them.
static func autoloads() -> Array:
	var names := []
	for property: Dictionary in ProjectSettings.get_property_list():
		if property["name"].begins_with(AUTOLOAD_SETTING):
			names.append(property["name"].trim_prefix(AUTOLOAD_SETTING))
	return names


# Where a script uses one of these names as an identifier of the project: [line, name] each.
# Strings, comments, members of something else and names the script declares do not count.
static func autoloads_named(source: String, names: Array) -> Array:
	var code := _without_text(source)
	var found := []
	for name: String in names:
		if RegEx.create_from_string(DECLARES % name).search(code) != null:
			continue
		for hit in RegEx.create_from_string("(?<![.$%%\\w])%s\\b" % name).search_all(code):
			found.append([code.count("\n", 0, hit.get_start()) + 1, name])
	return found


# A script with every string and comment taken out, line breaks kept.
static func _without_text(source: String) -> String:
	var code := ""
	var quote := ""
	var at := 0
	while at < source.length():
		var here := source[at]
		var step := 1
		var is_code := false
		if quote == "":
			quote = _opening(source, at)
			step = maxi(quote.length(), 1)
			is_code = quote == ""
		elif quote == COMMENT:
			quote = "" if here == "\n" else quote
		elif here == "\\":
			step = 2
		elif source.substr(at, quote.length()) == quote:
			step = quote.length()
			quote = ""
		if is_code or here == "\n":
			code += here
		at += step
	return code


# The mark that opens a string or a comment at this place, or "".
static func _opening(source: String, at: int) -> String:
	var here := source[at]
	if here == COMMENT:
		return here
	if not here in QUOTES:
		return ""
	return here.repeat(3) if source.substr(at, 3) == here.repeat(3) else here


func _build(id: String, kind: String) -> Dictionary:
	var files := _pack_files("%s/%s" % [FOLDER_BY_KIND[kind], id], kind)
	return _packed(id, kind, files)


func _packed(id: String, kind: String, files: Array) -> Dictionary:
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
	FileAccess.open("%s/%s.pck" % [BLOBS, sha], FileAccess.WRITE).store_buffer(bytes)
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


static func _imported(import_file: String) -> Array:
	var config := ConfigFile.new()
	config.load(import_file)
	var made := []
	for file in config.get_value("deps", "dest_files", []):
		if not file in made:
			made.append(file)
	return made


static func _walk(folder: String) -> Array:
	var found := []
	for name in DirAccess.get_files_at(folder):
		found.append("%s/%s" % [folder, name])
	for name in DirAccess.get_directories_at(folder):
		found.append_array(_walk("%s/%s" % [folder, name]))
	return found


func _is_left_out(folder: String, path: String) -> bool:
	var patterns: Array = _left_out.get(folder.get_file(), [])
	return patterns.any(path.trim_prefix(folder + "/").match)
