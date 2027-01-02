# A data pack holding a script is refused however a text resource spells the script's source.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const Inspector := preload("res://src/packs/pack_inspector.gd")
const ID := "sample"
const PACK := "user://test_pack_inspector.pck"
const SOURCE := "user://test_pack_inspector.txt"
const RESOURCE := """[gd_resource type="Resource" load_steps=2 format=3]

[sub_resource type="GDScript" id="1"]
%s = "extends Resource"

[resource]
%s
"""
const ATTACHED := "script = SubResource(\"1\")"
const SPELLINGS := {
	"plain": "script/source",
	"blanks": "scr ipt /\tsource",
	"comment": "scr;a comment\nipt/source",
	"quoted": "\"script/source\"",
	"part quoted": "\"scr\"ipt/source",
	"backslash": "\"scr\\ipt/source\"",
	"code point": "\"script/sou\\u0072ce\"",
}
const NULL_INSIDE: Array[int] = [0x61, 0x00, 0x62]
const HARMLESS := {
	"no script": "metadata/note = \"a script; or its source\"",
	"apart": "metadata/script = 1\nmetadata/source = 2",
}


func _initialize() -> void:
	var check := Checks.new()
	for name: String in SPELLINGS:
		var text := RESOURCE % [SPELLINGS[name], ATTACHED]
		check.ok(_refusal("thing.tres", text) != "", "%s spelling is refused" % name)
		check.ok(_refusal("thing.tscn", text) != "", "%s spelling is refused in a scene" % name)
	for name: String in HARMLESS:
		var text := RESOURCE % ["metadata/kept", HARMLESS[name]]
		check.same(_refusal("thing.tres", text), "", "%s is let through" % name)
	check.ok(_bytes_refusal("thing.tres", NULL_INSIDE) != "", "a null byte is refused")
	check.same(_refusal("thing.txt", SPELLINGS["plain"]), "", "plain text is not scanned")
	check.ok(_refusal("thing.gd", "extends Node") != "", "a script file is refused")
	check.same(_refusal("thing.gd", "extends Node", Inspector.KIND_CODE), "", "code may hold one")
	var script := "extends Node".to_utf8_buffer()
	var guest := Inspector.KIND_GUEST
	check.same(_path_refusal("src/planet/thing.gd", script, guest), "",
			"guest code may hold a script of the game's own sources")
	check.same(_path_refusal("src/planet/thing.gd.uid", script, guest), "", "and its id file")
	check.ok(_path_refusal("plugins/sample/thing.gd", script, guest) != "",
			"guest code outside the game's sources is refused")
	check.ok(_path_refusal("src/planet/thing.exe", script, guest) != "",
			"guest code may hold no other kind of file")
	check.same(_path_refusal("assets/fonts/thing.import", script, guest), "",
			"guest code may bring the font its text is drawn in")
	check.ok(_path_refusal("assets/ui/thing.import", script, guest) != "",
			"and nothing else of the game's own assets")
	check.ok(_path_refusal("assets/fonts/thing.import", script, Inspector.KIND_CODE) != "",
			"a plugin may not bring a font of the game's")
	var listed := Inspector.files(PACK).map(func(entry: Dictionary) -> String:
		return entry["path"])
	check.same(listed, ["assets/fonts/thing.import"], "a pack's files can be listed")
	DirAccess.remove_absolute(PACK)
	DirAccess.remove_absolute(SOURCE)
	check.finish(self, "test_pack_inspector.gd", SPELLINGS.size() * 2 + HARMLESS.size() + 12)


func _refusal(file_name: String, text: String, kind := Inspector.KIND_DATA) -> String:
	return _bytes_refusal(file_name, text.to_utf8_buffer(), kind)


# What the inspector says of a pack of the given kind holding one file with these bytes.
func _bytes_refusal(file: String, bytes: PackedByteArray, kind := Inspector.KIND_DATA) -> String:
	return _path_refusal("%s%s" % [Inspector.HOME_BY_KIND[kind] % ID, file], bytes, kind)


# The same for a file at any path of the project.
func _path_refusal(path: String, bytes: PackedByteArray, kind: String) -> String:
	FileAccess.open(SOURCE, FileAccess.WRITE).store_buffer(bytes)
	var packer := PCKPacker.new()
	packer.pck_start(PACK)
	packer.add_file("res://" + path, SOURCE)
	packer.flush()
	return Inspector.refusal(PACK, ID, kind)
