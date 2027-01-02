# The built guest pack in a project that declares no autoloads: it compiles and plays a visit.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const Inspector := preload("res://src/packs/pack_inspector.gd")
const Builder := preload("res://tools/build_packs.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const TITLE := "test_guest_host.gd"
const HOST := "user://guest_host"
const BLOB := "res://../server/assets/blobs/%s.pck"
const PROJECT_FILE := "project.godot"
const PROJECT := """config_version=5

[application]

config/name="Another game"
config/features=PackedStringArray("4.9", "GL Compatibility")

[rendering]

renderer/rendering_method="gl_compatibility"
"""
# The code, and the content its scripts load as they compile or the visit shows.
const PACKS := [Builder.GUEST_PACK, "countryball", "sky", "galaxy"]
const PACKS_IF_HERE := ["sounds", "font_arabic"]
# The visit and its stand-ins, and the plugin as it stands: its own pack may be an older build.
const COPIED := [
	"res://tests/core/test_guest_scene.gd",
	"res://tests/core/stand_in_game.gd",
	"res://tests/core/stand_in_net.gd",
	"res://tests/core/stand_in_packs.gd",
	"res://tests/core/stand_in_settings.gd",
	"res://tests/support/checks.gd",
	"res://tests/character/planet_stub.gd",
	"res://tests/packs/compile_scripts.gd",
	"res://content/catalog.json",
	"res://plugins/life/plugin.gd",
	"res://plugins/life/residents.gd",
]
const COMPILE := "res://tests/packs/compile_scripts.gd"
const VISIT := "res://tests/core/test_guest_scene.gd"

var check := Checks.new()
var _listing := {}


func _initialize() -> void:
	# The visit it runs includes a plugin's residents, and plugins are not part of this repository.
	if not FileAccess.file_exists(COPIED[-2]):
		print("SKIPPED: this test plays a visit with the life plugin, which is not here")
		quit(0)
		return
	_listing = _built_packs()
	var missing := PACKS.filter(func(id: String) -> bool: return _blob(id) == "")
	if not missing.is_empty():
		check.skip(self, TITLE, "the built pack %s" % missing[0])
		return
	_make_host()
	check.same(_run(COMPILE), 0, "every script of the pack compiles with no autoload declared")
	check.same(_run(VISIT), 0, "the visit plays there as it does here")
	_remove(HOST)
	check.finish(self, TITLE, 2)


func _built_packs() -> Dictionary:
	if not FileAccess.file_exists(Builder.ALL_PACKS):
		return {}
	var packs: Variant = JsonFile.read(Builder.ALL_PACKS).get("packs")
	return packs if packs is Dictionary else {}


# The pack's file as the last build left it, or "" when this copy has none.
func _blob(id: String) -> String:
	var blob: String = BLOB % _listing.get(id, {}).get("sha256", "")
	return blob if FileAccess.file_exists(blob) else ""


func _make_host() -> void:
	_remove(HOST)
	for id: String in PACKS + PACKS_IF_HERE:
		if _blob(id) != "":
			_unpack(_blob(id))
	for path: String in COPIED:
		_write(path.trim_prefix("res://"), FileAccess.get_file_as_bytes(path))
	_write(PROJECT_FILE, PROJECT.to_utf8_buffer())


func _unpack(blob: String) -> void:
	var file := FileAccess.open(blob, FileAccess.READ)
	for entry: Dictionary in Inspector.files(blob):
		file.seek(entry["offset"])
		_write(entry["path"], file.get_buffer(entry["size"]))


func _write(path: String, bytes: PackedByteArray) -> void:
	var target := HOST.path_join(path)
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	FileAccess.open(target, FileAccess.WRITE).store_buffer(bytes)


# Runs a script of the host project in an engine of its own and returns how it ended.
func _run(script: String) -> int:
	var said := []
	var host := ProjectSettings.globalize_path(HOST)
	var arguments := ["--headless", "--path", host, "--script", script]
	var ended := OS.execute(OS.get_executable_path(), arguments, said, true)
	if ended != 0:
		print("\n".join(said))
	return ended


func _remove(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	dir.include_hidden = true
	for inner in dir.get_directories():
		_remove(folder.path_join(inner))
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(folder)
