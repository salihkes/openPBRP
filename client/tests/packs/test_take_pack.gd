# A pack another game built is taken in unchanged, listed as a visitor's, and kept by later builds.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const Inspector := preload("res://src/packs/pack_inspector.gd")
const Builder := preload("res://tools/build_packs.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const TITLE := "test_take_pack.gd"
const ID := "p8_ships"
const HOMES := ["visitor_test_hull/", "visitor_test_sounds/"]
const HOMES_ARGUMENT := "--homes=visitor_test_hull/,visitor_test_sounds/"
const SCRATCH := "user://test_take_pack"
const BLOBS := SCRATCH + "/blobs"
const PACK := SCRATCH + "/ships.pck"
const SOURCE := SCRATCH + "/source.txt"
# A project with one pack of each kind built here, beside a server folder of its own.
const SITE := SCRATCH + "/site"
const CLIENT := SITE + "/client/"
const SITE_BLOBS := SITE + "/server/assets/blobs"
const LISTING := SITE + "/output/all_packs.json"
# The site's name, which also names the folder its runs keep their own files in.
const SITE_NAME := "Pack taking test site"
const BUILD := "res://tools/build_packs.gd"
const COPIED := [BUILD, "res://src/packs/pack_inspector.gd", "res://src/core/json_file.gd"]
const WRITTEN := {
	"client/project.godot": "config_version=5\n\n[application]\n\nconfig/name=\"%s\"\n" % SITE_NAME,
	"client/content/packs.json": "{\"required\": [\"tiny\"]}",
	"client/content/catalog.json": "{\"items\": {}}",
	"client/content/tiny/note.txt": "a note",
	"client/plugins/helper/plugin.gd": "extends Node\n",
	"server/config/servers.json": "[{\"id\": \"main\"}]",
}
const CODE := "extends Node\n"
const CODE_FILE := "code.gd"
const ERROR := "ERROR"
const ENDED_WELL := 0
const SAID_AN_ERROR := -1
const BUILT_HERE := ["tiny", "helper", Builder.GUEST_PACK]
const BAD_IDS := ["", "P8", "p8-ships", "p8 ships", "p8_ships\n", "p8/ships", "../p8"]
const DATA_ENTRY := {"sha256": "00", "size": 1, "kind": Inspector.KIND_DATA, "required": false}

var check := Checks.new()
var _said := ""


func _initialize() -> void:
	_remove(SCRATCH)
	DirAccess.make_dir_recursive_absolute(SCRATCH)
	_names_a_pack_of_its_own()
	_takes_a_pack_unchanged()
	_takes_nothing_unfit()
	_keeps_what_is_still_there()
	_takes_a_pack_beside_another()
	_make_site()
	_builds_around_a_taken_pack()
	_build_refuses_what_it_cannot_take()
	_build_drops_a_pack_whose_file_is_gone()
	_remove(SCRATCH)
	_remove(OS.get_user_data_dir().get_base_dir().path_join(SITE_NAME))
	check.finish(self, TITLE, BAD_IDS.size() + 78)


func _names_a_pack_of_its_own() -> void:
	check.same(Builder.take_id_refusal(ID, {}), "", "a new id may be taken")
	for id: String in BAD_IDS:
		check.ok(Builder.take_id_refusal(id, {}) != "", "%s is no pack's id" % id.c_escape())
	check.ok(Builder.take_id_refusal(Builder.GUEST_PACK, {}) != "", "the guest pack keeps its name")
	for folder: String in Builder.FOLDER_BY_KIND.values():
		for id: String in Array(DirAccess.get_directories_at(folder)).slice(0, 1):
			check.ok(Builder.take_id_refusal(id, {}) != "", "%s is a pack built here" % id)
	check.ok(Builder.take_id_refusal(ID, {ID: DATA_ENTRY}) != "",
			"a pack listed as built here keeps its name")
	var taken := {ID: {"kind": Inspector.KIND_VISITOR}}
	check.same(Builder.take_id_refusal(ID, taken), "", "a pack taken before may be taken again")


func _takes_a_pack_unchanged() -> void:
	var source := _pack({HOMES[0] + "hull.gd": "extends Node", HOMES[1] + "bolt.wav": "RIFF"})
	var packs := {"other": DATA_ENTRY}
	check.same(Builder.take(ID, source, HOMES, BLOBS, packs), "", "a fit pack is taken")
	var sha := FileAccess.get_sha256(source)
	var wanted := {
		"sha256": sha, "size": FileAccess.get_file_as_bytes(source).size(),
		"kind": "visitor", "required": false, "homes": HOMES,
	}
	check.same(packs, {"other": DATA_ENTRY, ID: wanted}, "it is listed beside the others")
	check.same(packs[ID].keys(), ["sha256", "size", "kind", "required", "homes"], "in this order")
	check.same(Array(DirAccess.get_files_at(BLOBS)), [sha + ".pck"], "one file is stored")
	check.same(FileAccess.get_file_as_bytes("%s/%s.pck" % [BLOBS, sha]),
			FileAccess.get_file_as_bytes(source), "byte for byte as it came")
	check.ok(not FileAccess.file_exists(Builder.TAKE_SCRATCH), "and no working copy is left")
	source = _pack({HOMES[0] + "hull.gd": "extends Node3D"})
	check.same(Builder.take(ID, source, HOMES, BLOBS, packs), "", "a newer build of it is taken")
	check.same(packs[ID]["sha256"], FileAccess.get_sha256(source), "and takes the entry")
	check.ok(packs[ID]["sha256"] != sha and packs.size() == 2, "which is the only change")


func _takes_nothing_unfit() -> void:
	var fit := _pack({HOMES[0] + "hull.gd": "extends Node"})
	var text := ProjectSettings.globalize_path(SOURCE)
	var unfit := {
		"a path from the working folder": [ID, "ships.pck", HOMES],
		"a path that is not a file's own": [ID, PACK, HOMES],
		"a file that is not there": [ID, fit + ".absent", HOMES],
		"a file that is no pack": [ID, text, HOMES],
		"a pack that names no folders": [ID, fit, []],
		"a pack that names the game's own folder": [ID, fit, HOMES + ["src/"]],
		"a pack with a file outside its folders": [ID, fit, [HOMES[1]]],
		"an id of a pack built here": [Builder.GUEST_PACK, fit, HOMES],
	}
	var stored := DirAccess.get_files_at(BLOBS)
	for title: String in unfit:
		var packs := {"other": DATA_ENTRY}
		var why := Builder.take(unfit[title][0], unfit[title][1], unfit[title][2], BLOBS, packs)
		check.ok(why != "", "%s is not taken" % title)
		check.ok(packs == {"other": DATA_ENTRY} and DirAccess.get_files_at(BLOBS) == stored,
				"and nothing is listed or stored for it")


func _keeps_what_is_still_there() -> void:
	var here := DirAccess.get_files_at(BLOBS)[0].get_basename()
	var last := {
		"built": DATA_ENTRY,
		"still_here": {"sha256": here, "kind": "visitor", "homes": HOMES},
		"gone": {"sha256": "ff", "kind": "visitor", "homes": HOMES},
	}
	check.same(Builder.kept_visitors(last, BLOBS), {"still_here": last["still_here"]},
			"only a visitor's pack whose file is stored is kept")
	check.same(Builder.kept_visitors({"built": DATA_ENTRY}, BLOBS), {}, "and none where none was")


# Two packs of one other game share a folder only when each is listed beside the other.
func _takes_a_pack_beside_another() -> void:
	var shared: String = HOMES[0]
	var ships := _pack({shared + "hull.gd": "extends Node"})
	var packs := {"other": DATA_ENTRY}
	check.same(Builder.take(ID, ships, HOMES, BLOBS, packs), "", "the first pack is taken")
	var bodies := _pack({shared + "body.gd": "extends Node"})
	var why := Builder.take("bodies", bodies, [shared], BLOBS, packs)
	check.ok(why.contains("--beside"), "a second in its folder is not taken unasked")
	check.ok(not packs.has("bodies"), "and is not listed")
	for unfit: String in ["other", "absent", "bodies"]:
		why = Builder.take("bodies", bodies, [shared], BLOBS, packs, [unfit])
		check.ok(why != "" and not packs.has("bodies"), "nor beside %s, no visitor's pack" % unfit)
	var clash := _pack({shared + "hull.gd": "extends Node3D", shared + "body.gd": "extends Node"})
	why = Builder.take("bodies", clash, [shared], BLOBS, packs, [ID])
	check.same(why, "%shull.gd is also in pack %s" % [shared, ID], "nor with a file the first has")
	bodies = _pack({shared + "body.gd": "extends Node"})
	check.same(Builder.take("bodies", bodies, [shared], BLOBS, packs, [ID]), "",
			"beside the first, with files of its own, it is taken")
	check.same([packs[ID].get("beside"), packs["bodies"].get("beside")], [["bodies"], [ID]],
			"and each is listed beside the other")
	check.ok(not packs["other"].has("beside"), "no other pack is touched")
	var newer := _pack({shared + "body.gd": "extends Node3D"})
	check.same(Builder.take("bodies", newer, [shared], BLOBS, packs), "",
			"taken again with nothing said, it stands beside whom it stood")
	check.same([packs[ID].get("beside"), packs["bodies"].get("beside")], [["bodies"], [ID]],
			"and the list says so still")
	check.same(Builder.take("bodies", newer, ["visitor_test_apart/"], BLOBS, packs, []),
			"%sbody.gd: path is outside this pack's folders" % shared,
			"its folders are checked as any pack's")
	var apart := _pack({"visitor_test_apart/body.gd": "extends Node"})
	check.same(Builder.take("bodies", apart, ["visitor_test_apart/"], BLOBS, packs, []), "",
			"taken apart from the first")
	check.ok(not packs[ID].has("beside") and not packs["bodies"].has("beside"),
			"neither is listed beside the other any more")


# The build as it stands here, and something at each place the guest pack is gathered from.
func _make_site() -> void:
	for path: String in COPIED:
		_write(CLIENT + path.trim_prefix("res://"), FileAccess.get_file_as_string(path))
	for path: String in WRITTEN:
		_write(SITE.path_join(path), WRITTEN[path])
	for root: String in Builder.GUEST_ROOTS:
		var path := root if root.get_extension() != "" else root.path_join(CODE_FILE)
		_write(CLIENT + path.trim_prefix("res://"), CODE)


func _builds_around_a_taken_pack() -> void:
	var source := _pack({HOMES[0] + "hull.gd": "extends Node", HOMES[1] + "bolt.wav": "RIFF"})
	check.same(_build([]), 0, "the site's own packs are built")
	var first := _listed()
	check.same(first.keys(), BUILT_HERE, "one of each kind")
	check.same(_build(["--take=%s=%s" % [ID, source], HOMES_ARGUMENT]), 0, "a pack is taken")
	var entry: Dictionary = _listed().get(ID, {})
	check.same(_listed().keys(), BUILT_HERE + [ID], "it is listed after the site's own")
	check.same(_without(_listed(), ID), first, "which are as they were")
	check.same([entry.get("kind"), entry.get("homes"), entry.get("required")],
			["visitor", HOMES, false], "as a visitor's pack with its folders, not required")
	check.same(FileAccess.get_file_as_bytes("%s/%s.pck" % [SITE_BLOBS, entry.get("sha256")]),
			FileAccess.get_file_as_bytes(source), "and stored byte for byte")
	var written := FileAccess.get_file_as_string(LISTING)
	check.same(_build([]), 0, "everything is built again")
	check.same(_listed(), first.merged({ID: entry}), "and the taken pack is still listed")
	check.same(FileAccess.get_file_as_string(LISTING), written, "in the same listing to the letter")
	_write(SITE + "/client/content/tiny/note.txt", "another note")
	source = _pack({HOMES[0] + "hull.gd": "extends Node3D"})
	var both := ["--only=tiny", "--take=%s=%s" % [ID, source], HOMES_ARGUMENT]
	check.same(_build(both), 0, "a pack is built and one taken in one run")
	var now := _listed()
	check.ok(now["tiny"]["sha256"] != first["tiny"]["sha256"], "the one named is built again")
	check.same(now[ID]["sha256"], FileAccess.get_sha256(source), "the one taken is the newer")
	check.same([now["helper"], now[Builder.GUEST_PACK]], [first["helper"],
			first[Builder.GUEST_PACK]], "and the others stay")
	written = FileAccess.get_file_as_string(LISTING)
	check.same(_build(["--only=helper"]), 0, "a run that only builds a pack")
	check.same(FileAccess.get_file_as_string(LISTING), written, "leaves the listing to the letter")


func _build_refuses_what_it_cannot_take() -> void:
	var source := ProjectSettings.globalize_path(PACK)
	var other := "--take=other=" + source
	var unfit := {
		"a pack built here has that name": ["--take=tiny=" + source, HOMES_ARGUMENT],
		"names no folder of its own": [other],
		"folder src/: is the game's own": [other, "--homes=src/"],
		"folder assets/: is one the game already has": [other, "--homes=assets/"],
		"path is outside this pack's folders": [other, "--homes=visitor_test_sounds/"],
		"is not there": [other + ".absent", HOMES_ARGUMENT],
		"is not a file's whole path": ["--take=other=ships.pck", HOMES_ARGUMENT],
		"--take names one pack": ["--take=other", HOMES_ARGUMENT],
		"--take names one pack, as": [other, "--take=more=" + source, HOMES_ARGUMENT],
		"--homes names the folders of the pack": [HOMES_ARGUMENT],
		"--only names a pack that does not exist": ["--only=absent", other, HOMES_ARGUMENT],
	}
	_write(CLIENT + "assets/held.txt", "a file of the site's own")
	var before := FileAccess.get_file_as_string(LISTING)
	var stored := DirAccess.get_files_at(SITE_BLOBS)
	for why: String in unfit:
		check.same(_build(unfit[why]), 1, "%s stops the build" % [unfit[why]])
		check.ok(_said.contains(why), "which says: %s" % why)
	_write(CLIENT + "content/%s/note.txt" % ID, "a pack of the site's own")
	check.same(_build([]), 1, "a pack built here may not have a taken pack's name")
	check.ok(_said.contains("two packs are named " + ID), "and the build says so")
	_remove(CLIENT + "content/" + ID)
	check.same(FileAccess.get_file_as_string(LISTING), before, "none of them changes the listing")
	check.same(DirAccess.get_files_at(SITE_BLOBS), stored, "or stores a file")


func _build_drops_a_pack_whose_file_is_gone() -> void:
	var listed := _listed()
	DirAccess.remove_absolute("%s/%s.pck" % [SITE_BLOBS, listed[ID]["sha256"]])
	check.same(_build(["--only=helper"]), 0, "with its file gone, a run that names packs")
	check.same(_listed()[ID], listed[ID], "leaves it as the last build did")
	check.same(_build([]), 0, "a build of everything")
	check.same(_listed().keys(), BUILT_HERE, "lists it no longer")
	check.ok(_said.contains("%s  visitor pack dropped" % ID), "and says so")


# Runs the site's build with these arguments after "--" and returns how it ended. A run that
# ended well and yet reported an error did not end well.
func _build(arguments: Array) -> int:
	var said := []
	var site := ProjectSettings.globalize_path(CLIENT)
	var run := ["--headless", "--path", site, "--script", BUILD, "--"] + arguments
	var ended := OS.execute(OS.get_executable_path(), run, said, true)
	_said = "\n".join(said)
	return SAID_AN_ERROR if ended == ENDED_WELL and _said.contains(ERROR) else ended


func _listed() -> Dictionary:
	return JsonFile.read(LISTING).get("packs", {})


func _without(packs: Dictionary, id: String) -> Dictionary:
	var others := packs.duplicate()
	others.erase(id)
	return others


# Writes a pack of these files, path -> text, and returns its whole path.
func _pack(files: Dictionary) -> String:
	var packer := PCKPacker.new()
	packer.pck_start(PACK)
	for file: String in files:
		var source := "%s.%d" % [SOURCE, files.keys().find(file)]
		_write(source, files[file])
		packer.add_file("res://" + file, source)
	packer.flush()
	_write(SOURCE, "not a pack")
	return ProjectSettings.globalize_path(PACK)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileAccess.open(path, FileAccess.WRITE).store_string(text)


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
