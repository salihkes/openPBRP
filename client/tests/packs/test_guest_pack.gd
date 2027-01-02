# The guest pack, as the code stands and as last built: whole, and fit for another game.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const Inspector := preload("res://src/packs/pack_inspector.gd")
const Builder := preload("res://tools/build_packs.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const TITLE := "test_guest_pack.gd"
const BLOB := "res://../server/assets/blobs/%s.pck"
const LISTINGS := [Builder.ALL_PACKS, Builder.MANIFEST]
const PREFIX := "res://"
const SCRIPT := "gd"
# What a host adds to its scene or calls, and what those cannot do without.
const NEEDED := [
	"src/planet/planet.gd",
	"src/sky/sky.gd",
	"src/water/water.gd",
	"src/weather/weather.gd",
	"src/galaxy/ephemeris.gd",
	"src/character/players.gd",
	"src/character/flag_art.gdshaderinc",
	"src/sound/sounds.gd",
	"src/plugins/plugins.gd",
	"src/core/services.gd",
	"src/core/planet_space.gd",
	"src/ui/font_coverage.gd",
	"src/ui/guest_windows.gd",
	"assets/ui/chrome/frame.svg.import",
	"assets/fonts/arimo.ttf.import",
	"assets/fonts/scripts.json",
]
const UNWANTED := [
	"src/character/player.gd",
	"src/character/camera_rig.gd",
	"src/character/touch_controls.gd",
	"src/sound/loading_music.gd",
	"src/galaxy/galaxy_map.gd",
	"src/galaxy/map_*",
	"src/ui/*",
	"src/world/*",
	"content/*",
	"plugins/*",
	"assets/ui/portraits/*",
]
const SAMPLES := {
	"var id = Game.me.get(\"id\")": ["Game"],
	"\tPacks.need([])\n\tawait Net.api(path)": ["Packs", "Net"],
	"const GAME := \"/root/Game\"  # the Game autoload": [],
	"var text := \"\"\"Game\nSettings\"\"\"": [],
	"const Settings := preload(\"x.gd\")\nvar q = Settings.LOW": [],
	"var a = Quality.Settings\nvar b = MyGame.x + GameState.y": [],
}

var check := Checks.new()
var _names := Builder.autoloads()
# The built pack's files: path -> bytes.
var _held := {}


# Run with -- --list to print what the pack holds.
func _initialize() -> void:
	_tells_a_use_from_a_mention()
	var now := Builder.guest_files().map(func(path: String) -> String:
		return path.trim_prefix(PREFIX))
	check.ok(not now.is_empty(), "the code as it stands can go to another game")
	_holds_what_a_host_needs("the code to pack", now)
	var fewest := SAMPLES.size() + NEEDED.size() + UNWANTED.size() + 2
	var blob := _built_pack()
	if blob == "":
		print("%s: no built guest pack is here, so only the code was checked" % TITLE)
		check.finish(self, TITLE, fewest)
		return
	check.same(Inspector.refusal(blob, Builder.GUEST_PACK, Inspector.KIND_GUEST), "",
			"the inspector lets the built pack through")
	var size := _read(blob)
	if "--list" in OS.get_cmdline_user_args():
		_print_listing(size)
	_holds_what_a_host_needs("the built pack", _held.keys())
	_names_no_autoload()
	_is_whole()
	check.finish(self, TITLE, fewest + NEEDED.size() + UNWANTED.size() + 3)


func _tells_a_use_from_a_mention() -> void:
	check.ok(_names.has("Game") and _names.has("Packs"), "the project's autoloads are known")
	for source: String in SAMPLES:
		var named := Builder.autoloads_named(source, _names).map(
				func(hit: Array) -> String: return hit[1])
		named.sort()
		var wanted: Array = SAMPLES[source].duplicate()
		wanted.sort()
		check.same(named, wanted, "autoloads named in: %s" % source.c_escape())


# The pack the last build made, or "" when this copy has none.
func _built_pack() -> String:
	for listing: String in LISTINGS:
		var packs: Variant = JsonFile.read(listing).get("packs") if _exists(listing) else null
		if packs is Dictionary and packs.has(Builder.GUEST_PACK):
			var blob: String = BLOB % packs[Builder.GUEST_PACK]["sha256"]
			return blob if _exists(blob) else ""
	return ""


# The files of this game's code a text names that the built pack lacks.
func _named_but_not_held(text: String) -> Array:
	var named := RegEx.create_from_string("res://(src/[A-Za-z0-9_./-]+)")
	return named.search_all(text).map(func(hit: RegExMatch) -> String:
		return hit.get_string(1)
	).filter(func(path: String) -> bool:
		return FileAccess.file_exists(PREFIX + path) and not _held.has(path))


func _exists(path: String) -> bool:
	return FileAccess.file_exists(ProjectSettings.globalize_path(path))


# Keeps every file's bytes by its path and returns the pack's size.
func _read(blob: String) -> int:
	var file := FileAccess.open(blob, FileAccess.READ)
	for entry: Dictionary in Inspector.files(blob):
		file.seek(entry["offset"])
		_held[entry["path"]] = file.get_buffer(entry["size"])
	return file.get_length()


func _print_listing(size: int) -> void:
	var paths := _held.keys()
	paths.sort()
	for path: String in paths:
		print("%8d  %s" % [_held[path].size(), path])
	print("%d files, %d bytes" % [paths.size(), size])


func _holds_what_a_host_needs(title: String, paths: Array) -> void:
	for path: String in NEEDED:
		check.ok(paths.has(path), "%s holds %s" % [title, path])
	for pattern: String in UNWANTED:
		var found := paths.filter(func(path: String) -> bool:
			return path.match(pattern) and not _is_allowed(path))
		check.same(found, [], "%s holds nothing of %s" % [title, pattern])


func _names_no_autoload() -> void:
	var uses := []
	for path: String in _held:
		if path.get_extension() != SCRIPT:
			continue
		var source: String = _held[path].get_string_from_utf8()
		for hit: Array in Builder.autoloads_named(source, _names):
			uses.append("%s:%d %s" % [path, hit[0], hit[1]])
	check.same(uses, [], "no script of the built pack names an autoload")


# Every file of this game's code that a file of the pack names is in the pack too.
func _is_whole() -> void:
	var missing := []
	for path: String in _held:
		if path.get_extension() in Builder.GUEST_TEXT:
			missing.append_array(_named_but_not_held(_held[path].get_string_from_utf8()))
	check.same(missing, [], "the built pack holds every file its own files name")
	var stale := _held.keys().filter(func(path: String) -> bool:
		return FileAccess.get_file_as_bytes(PREFIX + path) != _held[path])
	if not stale.is_empty():
		print("%s: the built pack is older than the code in %s" % [TITLE, stale])


static func _is_allowed(path: String) -> bool:
	return Builder.GUEST_ALLOWED.any(func(allowed: String) -> bool:
		return path.match(allowed.trim_prefix(PREFIX) + "*"))
