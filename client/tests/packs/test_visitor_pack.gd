# A visitor's pack is let in only at folders of its own, with files new to the game.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const Inspector := preload("res://src/packs/pack_inspector.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const TITLE := "test_visitor_pack.gd"
const ID := "ships"
const VISITOR := Inspector.KIND_VISITOR
const PACK := "user://test_visitor_pack.pck"
const LATER_PACK := "user://test_visitor_pack_later.pck"
const BESIDE_PACK := "user://test_visitor_pack_beside.pck"
const SOURCE := "user://test_visitor_pack_%d.txt"
const LISTING := "res://../output/all_packs.json"
const BLOB := "res://../server/assets/blobs/%s.pck"
# After "--": a pack another game built and the folders it names, to check beside those taken.
const PACK_ARGUMENT := "--pack="
const HOMES_ARGUMENT := "--homes="
# Folders no part of this game has.
const HULL := "visitor_test_hull/"
const SOUNDS := "visitor_test_deep/inner/sounds/"
const HOMES := [HULL, SOUNDS]
const ALLOWED := [
	"gd", "gdshader", "gdshaderinc", "json", "txt", "wav", "ogg", "mp3",
	"png", "jpg", "webp", "glb", "res",
]
const NOT_ALLOWED := [
	"gdc", "uid", "tscn", "tres", "import", "ctex", "scn", "remap", "gdextension",
	"cfg", "ttf", "sample", "gd.uid", "gd.remap", "wav.import", "png.import", "gltf", "bin",
]
const OUTSIDE := [
	"elsewhere/thing.gd", "visitor_test_hull_2/thing.gd", "thing.gd", "src/visitor_test.gd",
	".godot/imported/visitor_test.txt", "visitor_test_deep/inner/thing.gd",
]
const OWN := ["plugins/life/", "src/visitor_test/", "content/visitor_test/", "Src/", "TOOLS/x/"]
const HELD := ["assets/", "assets/fonts/", "assets/ui/"]
const MALFORMED := [
	"", "/", "../x/", "galaxy", "/galaxy/", "galaxy//ships/", "./galaxy/", "galaxy/../src/",
	"galaxy/./ships/", "res://galaxy/", "galaxy/\n", "gal axy/", "galaxy\\ships/", ".galaxy/",
]
const NOT_FOLDERS: Array = [1, null, 0.5, ["galaxy/"], {"galaxy/": true}, &"galaxy/"]
const NOT_LISTS: Array = ["galaxy/", null, {}, 3]
const GAMES_OWN_FILE := "assets/fonts/arimo_licence.txt"
const KEY := "0000000000000000000000000000000000000000000000000000000000000000"
const ALIGNMENT := 32

var check := Checks.new()
var _bytes := "a visitor's".to_utf8_buffer()


func _initialize() -> void:
	_lets_in_what_is_its_own()
	_refuses_files()
	_refuses_folders()
	_leaves_other_kinds_alone()
	_keeps_scripts_out_of_saved_shapes()
	_judges_in_parts_as_whole()
	_mounts_without_replacing()
	_is_let_in_only_beside()
	_shares_a_folder_only_beside()
	var real := _checks_real_packs()
	for path: String in [PACK, LATER_PACK, BESIDE_PACK]:
		DirAccess.remove_absolute(path)
	var fewest := ALLOWED.size() + NOT_ALLOWED.size() + OUTSIDE.size() + HELD.size()
	fewest += (Inspector.OWN_FOLDERS.size() + OWN.size()) * 2 + MALFORMED.size()
	check.finish(self, TITLE, fewest + NOT_FOLDERS.size() + NOT_LISTS.size() + 40 + real)


func _lets_in_what_is_its_own() -> void:
	var every := {}
	for extension: String in ALLOWED:
		var path := "%sthing.%s" % [HOMES[every.size() % HOMES.size()], extension]
		every[path] = _bytes
		check.same(_refusal({path: _bytes}, HOMES), "", "a %s file is let in" % extension)
	check.same(_refusal(every, HOMES), "", "and all of them in one pack, in two folders")
	check.same(_refusal({HULL + "deep/er/THING.GD": _bytes}, [HULL]), "",
			"a file may be deep in its folder")
	check.same(Inspector.homes_refusal(["galaxy/", "source/", "assets/audio/weapons/"]), "",
			"the folders of another game's ships may be named")


func _refuses_files() -> void:
	for path: String in OUTSIDE:
		check.ok(_refusal({path: _bytes}, HOMES) != "", "%s is outside the folders named" % path)
	check.ok(_refusal({HULL + "thing.gd": _bytes, "elsewhere/thing.gd": _bytes}, HOMES) != "",
			"one file outside refuses the whole pack")
	for extension: String in NOT_ALLOWED:
		var path := "%sthing.%s" % [HULL, extension]
		check.same(_refusal({path: _bytes}, HOMES), path + ": file type is not allowed",
				"a %s file is refused" % extension)
	check.ok(_refusal({HULL + "thing": _bytes}, HOMES) != "", "a file of no type is refused")
	check.ok(_refusal({HULL + "../src/visitor_test.gd": _bytes}, HOMES) != "",
			"a path that climbs out of its folder is refused")
	check.same(_encrypted_refusal(HULL + "thing.txt"), HULL + "thing.txt: is encrypted",
			"an encrypted file is refused")
	check.ok(Inspector.has_file("src/packs/packs.gd"), "a script of the game's is a file it has")
	check.ok(Inspector.has_file(GAMES_OWN_FILE), "and so is any other file of its own")
	check.ok(not Inspector.has_file(HULL + "thing.gd"), "a visitor's path is not")


func _refuses_folders() -> void:
	for home: String in Inspector.OWN_FOLDERS + OWN:
		check.ok(Inspector.homes_refusal([home]) != "", "%s is the game's own" % home)
		check.ok(_refusal({home + "visitor_test.gd": _bytes}, [HULL, home]) != "",
				"and a pack that names %s is refused" % home)
	check.ok(Inspector.folders_meet("made_up/", "made_up/src/"), "a folder meets one it holds")
	check.ok(Inspector.folders_meet("made_up/src/", "made_up/"), "and one it is in")
	check.ok(Inspector.folders_meet("", "src/"), "and the project's top holds them all")
	check.ok(not Inspector.folders_meet("made_up/", "made_up_2/"), "but not one beside it")
	for home: String in HELD:
		check.same(Inspector.homes_refusal([home]), "folder %s: is one the game already has" % home,
				"%s is a folder the game has" % home)
	check.same(Inspector.homes_refusal(["assets/audio/weapons/"]), "",
			"a folder the game lacks may be inside one it has")
	for home: String in MALFORMED:
		check.ok(_refusal({HULL + "thing.gd": _bytes}, [HULL, home]) != "",
				"%s is not a folder's path" % home.c_escape())
	for home: Variant in NOT_FOLDERS:
		check.ok(_refusal({HULL + "thing.gd": _bytes}, [HULL, home]) != "",
				"%s is not a folder" % [home])
	for homes: Variant in NOT_LISTS:
		check.ok(_refusal({"galaxy/thing.gd": _bytes}, homes) != "", "%s is no list" % [homes])
	check.ok(_refusal({HULL + "thing.gd": _bytes}, []) != "", "a pack must name its folders")
	_pack({HULL + "thing.gd": _bytes})
	check.ok(Inspector.refusal(PACK, ID, VISITOR) != "", "even when none were given")


# Folders given for a pack of another kind change nothing about what it may hold.
func _leaves_other_kinds_alone() -> void:
	var cases := {
		"plugins/ships/thing.gd": Inspector.KIND_CODE,
		"content/ships/thing.txt": Inspector.KIND_DATA,
		"src/planet/thing.gd": Inspector.KIND_GUEST,
		HULL + "thing.gd": Inspector.KIND_CODE,
		HULL + "thing.txt": Inspector.KIND_DATA,
		SOUNDS + "thing.gd": Inspector.KIND_GUEST,
		HULL + "thing.json": "unheard_of",
	}
	for path: String in cases:
		_pack({path: _bytes})
		var plain := Inspector.refusal(PACK, ID, cases[path])
		check.same(Inspector.refusal(PACK, ID, cases[path], HOMES), plain,
				"a %s pack holding %s is judged as before" % [cases[path], path])
		check.same(plain == "", not path.begins_with("visitor_test"),
				"and is held to its own folder")


# The call that mounts a pack leaves a file the game has as it is, and so a visitor's as well.
func _mounts_without_replacing() -> void:
	var first := HULL + "first.txt"
	check.same(_refusal({first: _bytes}, [HULL]), "", "a pack of new files is let in")
	check.ok(ProjectSettings.load_resource_pack(PACK, false), "and mounted")
	check.same(_read(first), "a visitor's", "its file is read at the other game's own path")
	check.ok(Inspector.has_file(first), "which is now a file the game has")
	var own := _read(GAMES_OWN_FILE)
	var later := "a later pack's".to_utf8_buffer()
	var held := {GAMES_OWN_FILE: later, first: later, HULL + "second.txt": later}
	check.ok(Inspector.refusal(_pack(held, LATER_PACK), ID, VISITOR, [HULL]) != "",
			"a later pack that names the same folder is refused")
	check.ok(ProjectSettings.load_resource_pack(LATER_PACK, false), "were it mounted all the same")
	check.same(_read(HULL + "second.txt"), "a later pack's", "its new file would be read")
	check.same(_read(first), "a visitor's", "the first pack's file would stay")
	check.ok(own != "" and _read(GAMES_OWN_FILE) == own, "and the game's own file would stay")


# Two packs of one other game may keep files in the same folder when the server's signed list
# names each beside the other; the loader refuses the later one otherwise, whichever comes first.
func _is_let_in_only_beside() -> void:
	var shared := "visitor_test_shared/"
	var ships := {"kind": VISITOR, "homes": [shared, "visitor_test_ships/"]}
	var bodies := {"kind": VISITOR, "homes": [shared, "visitor_test_bodies/"]}
	var apart := {"kind": VISITOR, "homes": ["visitor_test_apart/"]}
	var code := {"kind": Inspector.KIND_CODE}
	var listed := {"ships": ships, "bodies": bodies, "apart": apart, "gate": code}
	var mounted := {"ships": true, "gate": true, "apart": true}
	var refused: Dictionary = Inspector.mounted_beside("bodies", bodies, listed, mounted)
	check.ok(refused["refusal"].contains("ships"), "a pack sharing a folder unlisted is refused")
	bodies["beside"] = ["ships"]
	refused = Inspector.mounted_beside("bodies", bodies, listed, mounted)
	check.ok(refused["refusal"] != "", "also when only one of the two names the other")
	ships["beside"] = ["bodies"]
	var let_in: Dictionary = Inspector.mounted_beside("bodies", bodies, listed, mounted)
	check.same(let_in, {"refusal": "", "homes": ships["homes"]},
			"two that name each other share the first one's folders")
	check.same(Inspector.mounted_beside("ships", ships, listed, {"bodies": true}),
			{"refusal": "", "homes": bodies["homes"]}, "whichever of them came first")
	check.same(Inspector.mounted_beside("bodies", bodies, listed, {"gate": true, "apart": true}),
			{"refusal": "", "homes": []}, "a pack not yet mounted lends no folder")
	var alone := {"refusal": "", "homes": []}
	check.same(Inspector.mounted_beside("apart", apart, listed, mounted), alone,
			"a pack with folders of its own needs nobody beside it")
	check.same(Inspector.mounted_beside("gate", code, listed, mounted), alone,
			"and no other kind of pack is asked")


func _shares_a_folder_only_beside() -> void:
	var shared := "visitor_test_shared/"
	var first := shared + "first.txt"
	var second := {shared + "second.txt": _bytes}
	check.same(_refusal({first: _bytes}, [shared]), "", "the first pack takes a new folder")
	check.ok(ProjectSettings.load_resource_pack(PACK, false), "and is mounted")
	var beside := Inspector.refusal(_pack(second, BESIDE_PACK), ID, VISITOR, [shared], [shared])
	check.same(beside, "", "a pack beside it may keep a new file in that folder")
	var same_file := {first: _bytes}
	beside = Inspector.refusal(_pack(same_file, BESIDE_PACK), ID, VISITOR, [shared], [shared])
	check.ok(beside.contains("already has"), "but never a file the first one brought")
	for own: String in ["src/", "plugins/gate/", "assets/fonts/"]:
		var taken := Inspector.refusal(_pack({own + "visitor_test.gd": _bytes}, BESIDE_PACK),
				ID, VISITOR, [own], [shared])
		check.ok(taken != "", "nor does standing beside a pack open the game's own %s" % own)
	check.ok(Inspector.homes_refusal(["src/"], ["src/"]) != "",
			"not even were the game's own folder named as the other pack's")


# Judged a few files at a time, a pack is judged as it is judged whole.
func _judges_in_parts_as_whole() -> void:
	var fit := {}
	for number in 7:
		fit[HULL + "part_%d.gd" % number] = _bytes
	_pack(fit)
	var at := 0
	var parts := 0
	while at >= 0:
		var part: Dictionary = Inspector.part_refusal(PACK, ID, VISITOR, HOMES, [], at, 3)
		check.same(part["why"], "", "part %d of a fit pack is let in" % parts)
		at = part["next"]
		parts += 1
	check.same(parts, 3, "seven files, three at a time, are three parts")
	var unfit := fit.duplicate()
	unfit["elsewhere/last.gd"] = _bytes
	_pack(unfit)
	var whole := Inspector.refusal(PACK, ID, VISITOR, HOMES)
	check.ok(whole.begins_with("elsewhere/last.gd"), "a pack with one unfit file is refused whole")
	var said := ""
	at = 0
	while at >= 0 and said == "":
		var part: Dictionary = Inspector.part_refusal(PACK, ID, VISITOR, HOMES, [], at, 3)
		said = part["why"]
		at = part["next"]
	check.same(said, whole, "and in parts, for the same reason")
	var part: Dictionary = Inspector.part_refusal(PACK, ID, VISITOR, ["src/"], [], 0, 3)
	check.ok(part["why"] != "" and part["next"] == -1, "its folders are judged with the first part")


# A saved shape is let in, as the other game's scripts load it; one that carries a script is not.
func _keeps_scripts_out_of_saved_shapes() -> void:
	var shape := HULL + "shape.res"
	var plain := "RSRC a mesh and nothing else".to_utf8_buffer()
	check.same(_refusal({shape: plain}, HOMES), "", "a saved shape with no script is let in")
	var scripted := "RSRC script/source = extends Node".to_utf8_buffer()
	check.same(_refusal({shape: scripted}, HOMES), "%s: holds a script" % shape,
			"one that holds a script is refused")


# Every visitor's pack the last build took, and one named after "--", with its own folders.
func _checks_real_packs() -> int:
	var found := {}
	var listed: Variant = JsonFile.read(LISTING).get("packs")
	for entry: Dictionary in listed.values() if listed is Dictionary else []:
		if entry.get("kind") == VISITOR and FileAccess.file_exists(BLOB % entry["sha256"]):
			found[BLOB % entry["sha256"]] = entry.get("homes")
	var named := _argument(PACK_ARGUMENT)
	if named != "" and FileAccess.file_exists(named):
		found[named] = Array(_argument(HOMES_ARGUMENT).split(",", false))
	for path: String in found:
		check.same(Inspector.refusal(path, ID, VISITOR, found[path]), "",
				"%s is let in at %s" % [path.get_file(), found[path]])
		print("%s: %d files in %s" % [TITLE, Inspector.files(path).size(), path])
	if found.is_empty():
		print("%s: no pack another game built is here, so only made-up ones were checked" % TITLE)
	return found.size()


func _argument(prefix: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefix):
			return argument.trim_prefix(prefix)
	return ""


func _read(path: String) -> String:
	return FileAccess.get_file_as_string("res://" + path)


# What the inspector says of a visitor's pack holding these files, path -> bytes.
func _refusal(files: Dictionary, homes: Variant) -> String:
	return Inspector.refusal(_pack(files), ID, VISITOR, homes)


# Writes a pack of these files, path -> bytes, each encrypted or none, and returns its path.
func _pack(files: Dictionary, path := PACK, is_encrypted := false) -> String:
	var packer := PCKPacker.new()
	packer.pck_start(path, ALIGNMENT, KEY)
	for file: String in files:
		var source := SOURCE % files.keys().find(file)
		FileAccess.open(source, FileAccess.WRITE).store_buffer(files[file])
		packer.add_file("res://" + file, source, is_encrypted)
	packer.flush()
	for number in files.size():
		DirAccess.remove_absolute(SOURCE % number)
	return path


func _encrypted_refusal(file: String) -> String:
	return Inspector.refusal(_pack({file: _bytes}, PACK, true), ID, VISITOR, HOMES)
