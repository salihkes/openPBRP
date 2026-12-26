# Checks the baked Earth: every tile the index names exists and matches its hash.
extends "res://tests/planet/planet_test.gd"

const JsonFile := preload("res://src/core/json_file.gd")
const FOLDER := "res://content/earth/"
const BLOBS := "res://../server/assets/blobs/"
const FACES := 6
const GLOBE_SIZE := Vector2i(1024, 512)

var _bytes := 0
var _broken := 0


func run() -> void:
	at_least = 500
	var listing := JsonFile.read(FOLDER + "tiles.json")
	var expected := 0
	for level in int(listing.levels):
		expected += FACES * (1 << level) * (1 << level)
	check.same(listing.tiles.size(), expected, "tiles in the pyramid")
	for name: String in listing.tiles:
		var entry: Array = listing.tiles[name]
		_verify(entry[0], listing.height.extension)
		_verify(entry[1], listing.colour.extension)
		check.ok(entry[2] <= entry[3], "tile %s lists its lowest below its highest" % name)
	check.same(_broken, 0, "blobs missing or not matching their hash")
	print("tile index: %d tiles, %d blobs verified, %d bytes"
			% [listing.tiles.size(), listing.tiles.size() * 2, _bytes])
	_check_side_files()


func _verify(sha: String, extension: String) -> void:
	var path := ProjectSettings.globalize_path(BLOBS) + "%s.%s" % [sha, extension]
	if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != sha:
		_broken += 1
		return
	_bytes += FileAccess.get_file_as_bytes(path).size()


func _check_side_files() -> void:
	var water := JsonFile.read(FOLDER + "water.json")
	check.same(water.sea.size(), FACES, "faces of sea in water.json")
	check.same(water.lakes.size(), FACES, "faces of lakes in water.json")
	check.ok(FileAccess.file_exists(FOLDER + "ATTRIBUTION.txt"), "the attribution is there")
	var globe := Image.load_from_file(ProjectSettings.globalize_path(FOLDER + "globe.jpg"))
	check.ok(globe != null and globe.get_size() == GLOBE_SIZE, "globe.jpg is 1024 by 512")
