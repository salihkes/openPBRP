# Shared stage for the character tests: autoloads ready, a stand-in planet, colliders, a player.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const SurfaceFrame := preload("res://src/planet/surface_frame.gd")
const MODULE := "res://src/character/"
const PLANET := "res://tests/character/planet_stub.gd"
const FLAGS := "res://../server/assets/flags/"
const STEP := 1.0 / 60.0
const FIT_FRAMES := 600

var check := Checks.new()
# The fewest checks a full run makes; a test sets it so that stopping early cannot pass.
var at_least := 1


func _initialize() -> void:
	_begin.call_deferred()


# The test itself; override it.
func run() -> void:
	pass


# The supplied files a test cannot run without; override it. A copy that lacks one skips.
func needs() -> Array:
	return []


# A script of the character module, loaded once the autoloads it names exist.
func part(file: String) -> Script:
	return load(MODULE + file + ".gd")


func add_planet() -> Node3D:
	var planet: Node3D = load(PLANET).new()
	root.add_child(planet)
	return planet


# A box standing on the ground at a point, turned to the local frame.
func add_box(planet: Node3D, up: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	root.add_child(body)
	var centre: Vector3 = up * (planet.surface_radius(up) + size.y * 0.5)
	var turn := SurfaceFrame.basis_along(up, SurfaceFrame.true_north(up))
	body.global_transform = Transform3D(turn, centre)
	return body


func settle_physics() -> void:
	await physics_frame
	await physics_frame


# A player stepped by the test, not by the engine.
func add_player(planet: Node3D) -> Node3D:
	var player: Node3D = part("player").new()
	root.add_child(player)
	player.setup(planet)
	player.set_process(false)
	return player


func advance(player: Node3D, seconds: float) -> void:
	for i in roundi(seconds / STEP):
		player.advance(STEP)


# One of the flag images the server ships.
func flag_image(flag: String) -> Image:
	var image := Image.load_from_file(ProjectSettings.globalize_path(FLAGS + flag + ".png"))
	image.convert(Image.FORMAT_RGBA8)
	return image


# An image of level bands, top to bottom.
func banded(size: Vector2i, bands: Array) -> Image:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for i in bands.size():
		var top := size.y * i / bands.size()
		image.fill_rect(Rect2i(0, top, size.x, size.y / bands.size() + 1), bands[i])
	return image


# A countryball in the scene wearing a look, once every item of it has been fitted.
func dressed(look: Dictionary) -> Node3D:
	var ball: Node3D = part("countryball").new()
	root.add_child(ball)
	ball.apply_look(look)
	await fitted(ball)
	return ball


func fitted(ball: Node3D) -> void:
	for i in FIT_FRAMES:
		if ball.is_dressed():
			return
		await process_frame


func tag_of(ball: Node3D) -> Label3D:
	return ball.get_children().filter(func(child): return child is Label3D)[0]


func speech_of(ball: Node3D) -> Node3D:
	return ball.get_children().filter(func(child): return child.has_method("say"))[0]


# The mesh that carries the flag.
func skin_of(ball: Node3D) -> MeshInstance3D:
	for mesh: MeshInstance3D in ball.find_children("*", "MeshInstance3D", true, false):
		if mesh.material_override is ShaderMaterial:
			return mesh
	return null


# The file of the eye art now shown.
func eye_art(ball: Node3D) -> String:
	for mesh: MeshInstance3D in ball.find_children("*", "MeshInstance3D", true, false):
		var paint := mesh.material_override as StandardMaterial3D
		if paint != null and paint.albedo_texture != null:
			return paint.albedo_texture.resource_path.get_file()
	return ""


func _begin() -> void:
	await process_frame
	await root.get_node("Packs").prepare()
	load("res://src/core/controls.gd").install()
	var title: String = get_script().resource_path.get_file()
	var missing := needs().filter(_is_missing)
	if not missing.is_empty():
		check.skip(self, title, missing[0])
		return
	await run()
	check.finish(self, title, at_least)


func _is_missing(path: String) -> bool:
	return not FileAccess.file_exists(ProjectSettings.globalize_path(path))
