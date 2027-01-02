# Reads the catalog of shapes, moods and wearable items, and makes any look safe to apply.
extends RefCounted

const Services := preload("res://src/core/services.gd")
const MAX_ITEMS := 6
const MAX_KEY_LENGTH := 32
const KEY_CHARACTERS := "abcdefghijklmnopqrstuvwxyz0123456789_"
const KIND_AUTO := "auto"
const CONTENT_ROOT := "res://content/"
const PLAIN_BALL := {"label": "Countryball", "kind": "round", "size": [1.0, 1.0, 1.0]}
const PLAIN_LOOK := {"flag": "", "shape": "ball", "mood": "neutral", "items": []}


static func shapes() -> Dictionary:
	return _section("shapes")


static func moods() -> Dictionary:
	return _section("moods")


# The items whose pack the player has: accessory packs are optional.
static func items() -> Dictionary:
	var offered := {}
	var listed := _section("items")
	for id: String in listed:
		if _is_offered(listed[id]):
			offered[id] = listed[id]
	return offered


static func shape(id: String) -> Dictionary:
	var spec: Variant = shapes().get(id)
	if not spec is Dictionary or spec.get("kind") == KIND_AUTO:
		return PLAIN_BALL
	var size: Variant = spec.get("size")
	return spec if size is Array and size.size() == 3 else PLAIN_BALL


static func mood(id: String) -> Dictionary:
	var spec: Variant = moods().get(id)
	return spec if spec is Dictionary else {}


static func item(id: String) -> Dictionary:
	var spec: Variant = _section("items").get(id)
	return spec if _is_offered(spec) else {}


static func default_look() -> Dictionary:
	var stated: Variant = _catalog().get("default_look")
	return _clean(stated if stated is Dictionary else {}, PLAIN_LOOK)


# Every key present and usable: unknown or malformed values become the default look's.
static func clean_look(look: Dictionary) -> Dictionary:
	return _clean(look, default_look())


# How this server wants a flag shown: its label, shape, whether it has eyes or is flat paper.
static func morph(flag: String) -> Dictionary:
	var spec: Variant = _section("morphs").get(flag)
	return spec if spec is Dictionary else {}


static func morph_ids() -> Array:
	return _section("morphs").keys()


# The shape a look shows; "auto" picks the one the catalog lists the flag under.
static func resolve_shape(shape_id: String, flag: String) -> String:
	var drawn := morph(flag)
	if drawn.get("paper", false):
		return PLAIN_LOOK["shape"]
	var chosen: Variant = shapes().get(shape_id)
	if not chosen is Dictionary or chosen.get("kind") != KIND_AUTO:
		return shape_id
	if shapes().has(drawn.get("shape")):
		return drawn["shape"]
	for id: String in shapes():
		if _lists_flag(shapes()[id], flag):
			return id
	return PLAIN_LOOK["shape"]


# The item's scene path, or "" unless it lies inside the item's own pack.
static func item_scene(id: String) -> String:
	var spec := item(id)
	var pack: Variant = spec.get("pack")
	var scene: Variant = spec.get("scene")
	if not is_key(pack) or not scene is String or scene.contains(".."):
		return ""
	return scene if scene.begins_with("%s%s/" % [CONTENT_ROOT, pack]) else ""


static func is_key(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > MAX_KEY_LENGTH:
		return false
	return is_spelled_with(value, KEY_CHARACTERS)


# True when every character of the text is one of those allowed.
static func is_spelled_with(text: String, allowed: String) -> bool:
	for character in text:
		if not allowed.contains(character):
			return false
	return true


static func _is_offered(spec: Variant) -> bool:
	if not spec is Dictionary or not is_key(spec.get("pack")):
		return false
	return Services.packs().has_pack(spec["pack"])


static func _section(name: String) -> Dictionary:
	var section: Variant = _catalog().get(name)
	return section if section is Dictionary else {}


static func _catalog() -> Dictionary:
	return Services.packs().catalog()


static func _clean(look: Dictionary, base: Dictionary) -> Dictionary:
	var flag: Variant = look.get("flag")
	return {
		"flag": flag if is_key(flag) else base["flag"],
		"shape": _known(look.get("shape"), shapes(), base["shape"]),
		"mood": _known(look.get("mood"), moods(), base["mood"]),
		"items": _wearable(look.get("items")),
	}


static func _known(value: Variant, section: Dictionary, fallback: String) -> String:
	return value if value is String and section.has(value) else fallback


# Known items only, one to a slot, in the order given.
static func _wearable(wanted: Variant) -> Array:
	var worn := []
	var slots := {}
	if not wanted is Array:
		return worn
	for id: Variant in wanted:
		if not id is String or worn.has(id) or worn.size() >= MAX_ITEMS:
			continue
		var slot: Variant = item(id).get("slot")
		if slot is String and not slots.has(slot) and item_scene(id) != "":
			slots[slot] = true
			worn.append(id)
	return worn


static func _lists_flag(spec: Variant, flag: String) -> bool:
	if not spec is Dictionary or not spec.get("flags") is Array:
		return false
	for alias: Variant in spec["flags"]:
		if alias is String and (flag == alias or flag.begins_with(alias + "_")):
			return true
	return false
