# Reads a pack file's table of contents and refuses packs that hold what their kind may not.
extends RefCounted

const KIND_DATA := "data"
const KIND_CODE := "code"
const MAGIC := 0x43504447
const FORMAT := 4
const FLAG_ENCRYPTED_DIRECTORY := 1
const FILE_FLAG_ENCRYPTED := 1
const MAX_ENTRIES := 100000
const MAX_PATH_BYTES := 1024
const MAX_SCANNED_BYTES := 64 << 20
const IMPORTED_PREFIX := ".godot/imported/"
const HOME_BY_KIND := {KIND_DATA: "content/%s/", KIND_CODE: "plugins/%s/"}
const DATA_EXTENSIONS := [
	"tscn", "scn", "tres", "res", "import", "remap", "json", "txt",
	"ctex", "ctex3d", "ctexarray", "ccube", "mesh", "png", "jpg", "webp",
	"oggvorbisstr", "mp3str", "sample", "fontdata", "gdshader", "gdshaderinc",
]
const CODE_EXTENSIONS := ["gd", "gdc"]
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


# Returns "" when the pack at path may be mounted as pack id, otherwise the reason it may not.
static func refusal(path: String, id: String, kind: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "cannot be opened"
	var entries := _entries(file)
	if entries.is_empty():
		return "is not a pack this game reads"
	for entry in entries:
		var why := _entry_refusal(file, entry, id, kind)
		if why != "":
			return "%s: %s" % [entry["path"], why]
	return ""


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


static func _entry_refusal(file: FileAccess, entry: Dictionary, id: String, kind: String) -> String:
	var path: String = entry["path"]
	if path.contains("..") or path.contains("://") or path.begins_with("/"):
		return "path leaves the project"
	if not HOME_BY_KIND.has(kind):
		return "pack kind is unknown"
	if not (path.begins_with(HOME_BY_KIND[kind] % id) or path.begins_with(IMPORTED_PREFIX)):
		return "path is outside this pack's folder"
	if entry["flags"] & FILE_FLAG_ENCRYPTED:
		return "is encrypted"
	return _content_refusal(file, entry, kind)


static func _content_refusal(file: FileAccess, entry: Dictionary, kind: String) -> String:
	var extension: String = entry["path"].get_extension().to_lower()
	if kind == KIND_CODE and extension in CODE_EXTENSIONS:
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
