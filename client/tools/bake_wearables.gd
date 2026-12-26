# Bakes wearable meshes for all packs or just those named after -- on the command line.
extends SceneTree

const JsonFile := preload("res://src/core/json_file.gd")
const CATALOG := "res://content/catalog.json"
const STARTER := ["hats", "neckwear", "eyewear", "medals"]
const COLLECTIONS := [
	"gentleman", "civilian_hats", "military_hats", "uniforms",
	"imperial_hats", "turbans", "court_crowns", "court_dress",
	"facewear", "formalwear", "regalia", "service_hats", "service_coats",
	"heritage", "headwraps", "traditional", "overcoats",
]


func _initialize() -> void:
	var packs := Array(OS.get_cmdline_user_args())
	if packs.is_empty():
		packs = STARTER + COLLECTIONS
	var groups := _by_pack()
	for pack: String in packs:
		if pack in groups and _bake(pack, groups[pack]):
			continue
		push_error("Cannot build wearable pack " + pack)
		quit(1)
		return
	quit()


func _bake(pack: String, items: Array) -> bool:
	if pack not in STARTER and pack not in COLLECTIONS:
		return false
	var source := "starter_wearables" if pack in STARTER else pack
	var model: Script = load("res://tools/%s.gd" % source)
	return model != null and model.can_instantiate() and model.new().bake(pack, items)


func _by_pack() -> Dictionary:
	var items: Dictionary = JsonFile.read(CATALOG).get("items", {})
	var groups := {}
	for entry: Dictionary in items.values():
		var pack: String = entry["pack"]
		if pack not in groups:
			groups[pack] = []
		groups[pack].append(entry["scene"].get_file().get_basename())
	return groups
