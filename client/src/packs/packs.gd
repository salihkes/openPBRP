# Fetches the server's content when the game asks for it, checks it, and mounts it.
extends Node

signal download_progress(label: String, received: int, total: int)
signal download_finished(label: String)

const Inspector := preload("res://src/packs/pack_inspector.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const Together := preload("res://src/core/together.gd")
const MANIFEST := "/assets/manifest.json"
const SIGNATURE := "/assets/manifest.sig"
const BLOBS := "/assets/blobs/"
const FRESH := "?fresh"
const PUBLIC_KEY := "res://data/manifest.pub"
const LOCAL_CONTENT := "res://content"
const LOCAL_CATALOG := "res://content/catalog.json"
const LOCAL_BLOBS := "res://../server/assets/blobs/"
const WEB_STORE := "/tmp/packs"
const NATIVE_STORE := "user://packs"
# How many files of a pack are judged in one frame.
const JUDGED_A_FRAME := 24

var _manifest := {}
var _mounted := {}
var _busy := {}


# True when the content folder is on this machine, as in the editor: nothing needs fetching.
# The folder holds what the main server offers; another one is always asked for its own.
func is_local() -> bool:
	if OS.has_feature("web") or Net.path != "":
		return false
	return DirAccess.dir_exists_absolute(LOCAL_CONTENT)


# Fetches and checks the list of content. False means the server's list cannot be trusted.
func prepare() -> bool:
	if is_local():
		_manifest = {"packs": {}, "catalog": JsonFile.read(LOCAL_CATALOG)}
		return true
	var files: Array[Callable] = [Net.download.bind(MANIFEST), Net.download.bind(SIGNATURE)]
	var found := await Together.results(get_tree(), files)
	var listing: PackedByteArray = found[0]
	if listing.is_empty() or not _is_signed(listing, found[1]):
		return false
	var parsed: Variant = JSON.parse_string(listing.get_string_from_utf8())
	if not parsed is Dictionary:
		return false
	_manifest = parsed
	return true


func catalog() -> Dictionary:
	return _manifest.get("catalog", {})


# True when the pack can be had: its folder is here, or the server lists it.
func has_pack(id: String) -> bool:
	if is_local():
		return DirAccess.dir_exists_absolute(LOCAL_CONTENT.path_join(id))
	return _manifest.get("packs", {}).has(id)


func required() -> Array:
	var ids := []
	for id in _manifest.get("packs", {}):
		if _manifest["packs"][id].get("required", false):
			ids.append(id)
	return ids


func pending_bytes(ids: Array) -> int:
	var total := 0
	for id in ids:
		if not _mounted.has(id) and _manifest.get("packs", {}).has(id):
			total += int(_manifest["packs"][id]["size"])
	return total


# Mounts every listed pack, fetching those not yet here. False if any could not be trusted.
func need(ids: Array) -> bool:
	if is_local():
		return true
	var mounts: Array[Callable] = []
	for id in ids:
		mounts.append(_mount.bind(id))
	return not (await Together.results(get_tree(), mounts)).has(false)


# The bytes stored under their own SHA-256, or nothing if they cannot be fetched or do not match.
func blob(sha: String, extension: String) -> PackedByteArray:
	var name := "%s.%s" % [sha, extension]
	if is_local() and FileAccess.file_exists(LOCAL_BLOBS + name):
		return FileAccess.get_file_as_bytes(LOCAL_BLOBS + name)
	return await _fetched(name, sha)


func verified(path: String, sha: String, progress := Callable()) -> PackedByteArray:
	var bytes := await Net.download(path, progress)
	return bytes if _sha256(bytes) == sha else PackedByteArray()


# A copy that does not match is asked for once more, past anything kept on this device.
func _fetched(name: String, sha: String, progress := Callable()) -> PackedByteArray:
	var bytes := await verified(BLOBS + name, sha, progress)
	if bytes.is_empty():
		bytes = await verified(BLOBS + name + FRESH, sha, progress)
	return bytes


func _mount(id: String) -> bool:
	while _busy.has(id):
		await get_tree().process_frame
	if _mounted.has(id):
		return true
	if not _manifest.get("packs", {}).has(id):
		return false
	_busy[id] = true
	var ok := await _fetch_and_mount(id, _manifest["packs"][id])
	_busy.erase(id)
	return ok


# A pack is mounted without replacing: a file the game already has stays the game's own, which
# matters most for a visitor's pack, whose folders are another game's.
func _fetch_and_mount(id: String, entry: Dictionary) -> bool:
	var path := await _stored(id, entry)
	if path == "":
		push_error("pack %s could not be fetched" % id)
		return false
	# Storing, judging and mounting a pack each take their own frames: a pack that comes while
	# the game is being played does not hold a frame for all three.
	await get_tree().process_frame
	var why := await _inspected(path, id, entry)
	if why != "":
		push_error("pack %s refused: %s" % [id, why])
		return false
	await get_tree().process_frame
	if not ProjectSettings.load_resource_pack(path, false):
		return false
	_mounted[id] = true
	return true


# Why the pack may not be mounted, or "". The mounted packs are read again with each part, as
# another may have been mounted since.
func _inspected(path: String, id: String, entry: Dictionary) -> String:
	var homes: Array = entry.get("homes", [])
	var at := 0
	while at >= 0:
		var beside := Inspector.mounted_beside(id, entry, _manifest.get("packs", {}), _mounted)
		if beside["refusal"] != "":
			return beside["refusal"]
		var part := Inspector.part_refusal(
				path, id, entry["kind"], homes, beside["homes"], at, JUDGED_A_FRAME)
		if part["why"] != "":
			return part["why"]
		at = part["next"]
		if at >= 0:
			await get_tree().process_frame
	return ""


func _stored(id: String, entry: Dictionary) -> String:
	var store := WEB_STORE if OS.has_feature("web") else NATIVE_STORE
	var path := "%s/%s.pck" % [store, entry["sha256"]]
	if FileAccess.file_exists(path) and FileAccess.get_sha256(path) == entry["sha256"]:
		return path
	var report := func(received: int):
		download_progress.emit(id, received, int(entry["size"]))
	var bytes := await _fetched("%s.pck" % entry["sha256"], entry["sha256"], report)
	download_finished.emit(id)
	if bytes.is_empty():
		return ""
	DirAccess.make_dir_recursive_absolute(store)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_buffer(bytes)
	file.close()
	return path


func _is_signed(listing: PackedByteArray, signature: PackedByteArray) -> bool:
	var key := CryptoKey.new()
	if key.load_from_string(FileAccess.get_file_as_string(PUBLIC_KEY), true) != OK:
		return false
	var digest := _digest(listing)
	var raw := Marshalls.base64_to_raw(signature.get_string_from_ascii().strip_edges())
	return Crypto.new().verify(HashingContext.HASH_SHA256, digest, raw, key)


func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish()


func _sha256(bytes: PackedByteArray) -> String:
	return "" if bytes.is_empty() else _digest(bytes).hex_encode()

