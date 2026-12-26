# The materials parts are drawn with, one for every part of the same finish.
extends RefCounted

# Roughness, metallic and specular of each finish; none needs a texture.
const LOOKS := {
	"smooth_plastic": [0.32, 0.0, 0.5],
	"plastic": [0.72, 0.0, 0.4],
	"metal": [0.4, 0.5, 0.6],
	"foil": [0.18, 0.45, 1.0],
	"glass": [0.04, 0.0, 0.95],
	"neon": [1.0, 0.0, 0.0],
	"ice": [0.1, 0.1, 0.9],
}
const UNLIT := "neon"
const RIMMED := ["ice", "glass"]
const RIM := 0.45
const REFLECT_STEPS := 4
# How much a fully reflective part loses of its finish's roughness.
const POLISH := 0.85
# Clear parts are drawn after the sea, which would otherwise paint over those near it: a
# batch holds parts from all over the planet and so cannot be sorted by distance.
const CLEAR_DRAW_ORDER := 1

static var _made := {}


# What separates parts that cannot share a material.
static func key(part: Dictionary) -> String:
	var clear: bool = part["transparency"] > 0.0
	var shine := roundi(part["reflectance"] * REFLECT_STEPS)
	return "%s|%d|%d" % [part["material"], int(clear), shine]


static func material(finish_key: String) -> StandardMaterial3D:
	if not _made.has(finish_key):
		_made[finish_key] = _make(finish_key)
	return _made[finish_key]


# A part's colour and transparency ride on its instance, so the material holds neither.
static func _make(finish_key: String) -> StandardMaterial3D:
	var fields := finish_key.split("|")
	var look: Array = LOOKS[fields[0]]
	var shine := float(fields[2]) / REFLECT_STEPS
	var made := StandardMaterial3D.new()
	made.vertex_color_use_as_albedo = true
	made.vertex_color_is_srgb = true
	made.roughness = look[0] * (1.0 - POLISH * shine)
	made.metallic = maxf(look[1], shine)
	made.metallic_specular = look[2]
	if fields[0] == UNLIT:
		made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if fields[0] in RIMMED:
		made.rim_enabled = true
		made.rim = RIM
	if fields[1] == "1":
		made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		made.render_priority = CLEAR_DRAW_ORDER
	return made
