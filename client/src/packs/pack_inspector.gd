# Reads a pack file's table of contents and refuses packs that hold what their kind may not.
extends RefCounted

const KIND_DATA := "data"
const KIND_CODE := "code"
# The code that shows the world, for another game's client that shows it inside its own.
const KIND_GUEST := "guest"
# The code a visitor's own game draws its things with, mounted here at that game's own paths.
const KIND_VISITOR := "visitor"
const MAGIC := 0x43504447
const FORMAT := 4
const FLAG_ENCRYPTED_DIRECTORY := 1
const FILE_FLAG_ENCRYPTED := 1
const MAX_ENTRIES := 100000
const MAX_PATH_BYTES := 1024
const MAX_SCANNED_BYTES := 64 << 20
const IMPORTED_PREFIX := ".godot/imported/"
const HOME_BY_KIND := {KIND_DATA: "content/%s/", KIND_CODE: "plugins/%s/", KIND_GUEST: "src/"}
# Guest code brings the fonts its names, speech and windows are drawn in, and the windows' art.
const GUEST_ASSETS := ["assets/fonts/", "assets/ui/chrome/"]
const KINDS_WITH_CODE := [KIND_CODE, KIND_GUEST]
# This game's own top folders. No folder of a visitor's pack is one, is in one or holds one.
const OWN_FOLDERS := [
	"src/", "plugins/", "content/", "data/", "addons/", "tests/", "tools/", ".godot/",
]
# A folder of a visitor's pack as its entry names it: from the project's top, ending in "/".
const VISITOR_FOLDER := "\\A(?:[A-Za-z0-9_-]+/)+\\z"
# Nothing here is imported: the pack's own scripts read the pictures and models as bytes.
const VISITOR_EXTENSIONS := [
	"gd", "gdshader", "gdshaderinc", "json", "txt", "wav", "ogg", "mp3",
	"png", "jpg", "webp", "glb", "res",
]
# Saved shapes of the other game, which its scripts load. One may hold no script of its own:
# the pack's scripts are its .gd files, where they can be read.
const VISITOR_RESOURCES := ["res"]
const PROJECT := "res://"
const DATA_EXTENSIONS := [
	"tscn", "scn", "tres", "res", "import", "remap", "json", "txt",
	"ctex", "ctex3d", "ctexarray", "ccube", "mesh", "png", "jpg", "webp",
	"oggvorbisstr", "mp3str", "sample", "fontdata", "gdshader", "gdshaderinc",
]
const CODE_EXTENSIONS := ["gd", "gdc"]
# Beside each script, the file that gives it the id scenes know it by.
const GUEST_EXTENSIONS := ["uid"]
const RESOURCE_EXTENSIONS := ["tscn", "scn", "tres", "res"]
const TEXT_EXTENSIONS := ["tscn", "tres"]
const EMBEDDED_SCRIPT := "script/source"
const LAST_BLANK := 0x20
const NEWLINE := 0x0a
const QUOTE := 0x22
const COMMENT := 0x3b
const ESCAPE := 0x5c
const CODE_POINT_ESCAPES := [0x55, 0x75]
const COMPRESSED_RESOURCE := "RSCC"


# Why the pack may not be mounted as pack id, or "". homes are a visitor's pack's own folders;
# beside are those of the mounted packs it stands beside, which it may share.
static func refusal(
	path: String, id: String, kind: String, homes: Variant = [], beside: Array = []
) -> String:
	var at := 0
	while at >= 0:
		var part := part_refusal(path, id, kind, homes, beside, at, MAX_ENTRIES)
		if part["why"] != "":
			return part["why"]
		at = part["next"]
	return ""


# refusal() for `count` files from number `from` on: {why, next}, next being -1 after the last.
static func part_refusal(
	path: String, id: String, kind: String, homes: Variant, beside: Array, from: int, count: int
) -> Dictionary:
	var folders := []
	if kind == KIND_VISITOR:
		var unfit := homes_refusal(homes, beside) if from == 0 else ""
		if unfit != "":
			return {"why": unfit, "next": -1}
		folders = homes
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"why": "cannot be opened", "next": -1}
	var entries := _entries(file)
	if entries.is_empty():
		return {"why": "is not a pack this game reads", "next": -1}
	var end := mini(from + count, entries.size())
	for number in range(from, end):
		var entry: Dictionary = entries[number]
		var why := _entry_refusal(file, entry, id, kind, folders)
		if why != "":
			return {"why": "%s: %s" % [entry["path"], why], "next": -1}
	return {"why": "", "next": end if end < entries.size() else -1}


# Returns "" when these may be the folders of a visitor's pack, otherwise why they may not.
static func homes_refusal(homes: Variant, beside: Array = []) -> String:
	if not homes is Array or homes.is_empty():
		return "names no folder of its own"
	for home: Variant in homes:
		var why := _home_refusal(home, beside)
		if why != "":
			return "folder %s: %s" % [home, why]
	return ""


# Whether the game has a file at this path of the project, its own or an earlier pack's.
# An exported game keeps a script under another name, so the loader is asked as well.
static func has_file(path: String) -> bool:
	return FileAccess.file_exists(PROJECT + path) or ResourceLoader.exists(PROJECT + path)


# Whether one folder is the other, is in it or holds it.
static func folders_meet(one: String, other: String) -> bool:
	return one.begins_with(other) or other.begins_with(one)


# Every file of the pack at path as {path, offset, size, flags}, or [] when it is not a pack.
static func files(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	return _entries(file) if file != null else []


static func _entries(file: FileAccess) -> Array:
	if file.get_length() < 40 or file.get_32() != MAGIC or file.get_32() != FORMAT:
		return []
	file.seek(file.get_position() + 12)
	if file.get_32() & FLAG_ENCRYPTED_DIRECTORY:
		return []
	var base := file.get_64()
	var directory := file.get_64()
	if directory + 4 > file.get_length():
		return []
	file.seek(directory)
	var count := file.get_32()
	if count == 0 or count > MAX_ENTRIES:
		return []
	var entries := []
	for i in count:
		var entry := _read_entry(file, base)
		if entry.is_empty():
			return []
		entries.append(entry)
	return entries


static func _read_entry(file: FileAccess, base: int) -> Dictionary:
	var length := file.get_32()
	if length == 0 or length > MAX_PATH_BYTES:
		return {}
	var path := file.get_buffer(length).get_string_from_utf8().trim_prefix("res://")
	var offset := base + file.get_64()
	var size := file.get_64()
	file.seek(file.get_position() + 16)
	var flags := file.get_32()
	if offset + size > file.get_length():
		return {}
	return {"path": path, "offset": offset, "size": size, "flags": flags}


# A folder the game has, by the list above or as the project stands, is never a visitor's;
# but one that is there because a pack this one stands beside brought it may be shared.
static func _home_refusal(home: Variant, beside: Array = []) -> String:
	if not home is String or RegEx.create_from_string(VISITOR_FOLDER).search(home) == null:
		return "is not written as a folder of the project"
	var lowered: String = home.to_lower()
	if OWN_FOLDERS.any(func(own: String) -> bool: return folders_meet(lowered, own)):
		return "is the game's own"
	var is_shared := beside.any(func(other: Variant) -> bool:
		return other is String and folders_meet(home, other))
	if not is_shared and DirAccess.dir_exists_absolute(PROJECT + home):
		return "is one the game already has"
	return ""


# Why two visitors' packs may not both be mounted, or "": packs whose folders meet must each
# name the other under `beside` in the server's list. one and other are their entries there.
static func beside_refusal(
	id: String, one: Dictionary, other_id: String, other: Dictionary
) -> String:
	if not shares_folder(one.get("homes"), other.get("homes")):
		return ""
	if not names(one, other_id) or not names(other, id):
		return "shares a folder with pack %s, which it is not listed beside" % other_id
	return ""


# What the mounted visitors' packs mean for one about to be: {refusal, homes it may share}.
# Two whose folders meet must name each other under `beside` in the signed list.
static func mounted_beside(
	id: String, entry: Dictionary, listed: Dictionary, mounted: Dictionary
) -> Dictionary:
	var found := {"refusal": "", "homes": []}
	if entry.get("kind") != KIND_VISITOR:
		return found
	for other_id: String in mounted:
		var other: Variant = listed.get(other_id)
		if other_id == id or not other is Dictionary:
			continue
		if other.get("kind") != KIND_VISITOR:
			continue
		var why := beside_refusal(id, entry, other_id, other)
		if why != "":
			found["refusal"] = why
			return found
		if names(entry, other_id) and names(other, id):
			found["homes"].append_array(other.get("homes", []))
	return found


# Whether an entry of the server's list names a pack under `beside`.
static func names(entry: Dictionary, id: String) -> bool:
	var beside: Variant = entry.get("beside")
	return beside is Array and id in beside


static func shares_folder(homes: Variant, others: Variant) -> bool:
	if not homes is Array or not others is Array:
		return false
	return homes.any(func(home: Variant) -> bool:
		return others.any(func(other: Variant) -> bool:
			return home is String and other is String and folders_meet(home, other)))


static func _entry_refusal(
	file: FileAccess, entry: Dictionary, id: String, kind: String, folders: Array
) -> String:
	var path: String = entry["path"]
	if path.contains("..") or path.contains("://") or path.begins_with("/"):
		return "path leaves the project"
	if kind == KIND_VISITOR:
		return _visitor_refusal(file, entry, folders)
	if not HOME_BY_KIND.has(kind):
		return "pack kind is unknown"
	if not _is_at_home(path, kind, id):
		return "path is outside this pack's folder"
	if entry["flags"] & FILE_FLAG_ENCRYPTED:
		return "is encrypted"
	return _content_refusal(file, entry, kind)


# A visitor's file is in a folder its pack names, of a type it may hold, and new to the game.
static func _visitor_refusal(file: FileAccess, entry: Dictionary, folders: Array) -> String:
	var path: String = entry["path"]
	if not folders.any(path.begins_with):
		return "path is outside this pack's folders"
	if entry["flags"] & FILE_FLAG_ENCRYPTED:
		return "is encrypted"
	var extension := path.get_extension().to_lower()
	if not extension in VISITOR_EXTENSIONS:
		return "file type is not allowed"
	if has_file(path):
		return "is a file the game already has"
	return _script_refusal(file, entry) if extension in VISITOR_RESOURCES else ""


static func _is_at_home(path: String, kind: String, id: String) -> bool:
	if path.begins_with(_home(kind, id)) or path.begins_with(IMPORTED_PREFIX):
		return true
	return kind == KIND_GUEST and GUEST_ASSETS.any(path.begins_with)


# The folder a pack's files must be in: its own, or for guest code the game's own sources.
static func _home(kind: String, id: String) -> String:
	var home: String = HOME_BY_KIND[kind]
	return home % id if home.contains("%s") else home


static func _content_refusal(file: FileAccess, entry: Dictionary, kind: String) -> String:
	var extension: String = entry["path"].get_extension().to_lower()
	if kind in KINDS_WITH_CODE and extension in CODE_EXTENSIONS + GUEST_EXTENSIONS:
		return ""
	if not extension in DATA_EXTENSIONS:
		return "file type is not allowed"
	if kind == KIND_DATA and extension in RESOURCE_EXTENSIONS:
		return _script_refusal(file, entry)
	return ""


static func _script_refusal(file: FileAccess, entry: Dictionary) -> String:
	if entry["size"] > MAX_SCANNED_BYTES:
		return "is too large to check"
	file.seek(entry["offset"])
	var bytes := file.get_buffer(entry["size"])
	if bytes.slice(0, 4).get_string_from_ascii() == COMPRESSED_RESOURCE:
		bytes = _inflated(bytes)
		if bytes.is_empty():
			return "cannot be unpacked to check"
	var needle := EMBEDDED_SCRIPT.to_ascii_buffer()
	if entry["path"].get_extension().to_lower() in TEXT_EXTENSIONS:
		return _text_script_refusal(bytes, needle)
	return "holds a script" if _contains(bytes, needle) else ""


# A text resource may spell a name with blanks, quotes, escapes and comments inside it.
static func _text_script_refusal(bytes: PackedByteArray, needle: PackedByteArray) -> String:
	if bytes.has(0) or _has_code_point_escape(bytes):
		return "holds characters written as codes"
	var at := bytes.find(needle[0])
	while at != -1:
		if _spells(bytes, at, needle):
			return "holds a script"
		at = bytes.find(needle[0], at + 1)
	return ""


static func _has_code_point_escape(bytes: PackedByteArray) -> bool:
	var at := bytes.find(ESCAPE)
	while at != -1 and at + 1 < bytes.size():
		if bytes[at + 1] in CODE_POINT_ESCAPES:
			return true
		at = bytes.find(ESCAPE, at + 1)
	return false


# Whether the bytes from `at` are the needle once everything the text parser drops is left out.
static func _spells(bytes: PackedByteArray, at: int, needle: PackedByteArray) -> bool:
	for wanted in needle:
		at = _past_dropped(bytes, at)
		if at >= bytes.size() or bytes[at] != wanted:
			return false
		at += 1
	return true


static func _past_dropped(bytes: PackedByteArray, at: int) -> int:
	while at < bytes.size():
		var byte := bytes[at]
		if byte == COMMENT:
			var end := bytes.find(NEWLINE, at)
			at = bytes.size() if end == -1 else end
		elif byte > LAST_BLANK and byte != QUOTE and byte != ESCAPE:
			break
		at += 1
	return at


static func _inflated(bytes: PackedByteArray) -> PackedByteArray:
	var mode := bytes.decode_u32(4)
	var block := bytes.decode_u32(8)
	var total := bytes.decode_u32(12)
	if block == 0 or total > MAX_SCANNED_BYTES:
		return PackedByteArray()
	var count := total / block + 1
	var at := 16 + count * 4
	var out := PackedByteArray()
	for i in count:
		var packed := bytes.decode_u32(16 + i * 4)
		var plain := mini(block, total - i * block)
		if plain > 0:
			out.append_array(bytes.slice(at, at + packed).decompress(plain, mode))
		at += packed
	return out if out.size() == total else PackedByteArray()


static func _contains(bytes: PackedByteArray, needle: PackedByteArray) -> bool:
	var at := bytes.find(needle[0])
	while at != -1:
		if bytes.slice(at, at + needle.size()) == needle:
			return true
		at = bytes.find(needle[0], at + 1)
	return false
