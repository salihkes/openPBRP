# Draws one visit as on the web and in another game's scene; run it without --headless.
extends "res://tests/core/test_guest_scene.gd"

const TestWindow := preload("res://tests/support/window.gd")
const OUT := "res://../output/guest/"
const SUN_FROM := Vector3(3.0, -4.0, 5.0)
const SAME := 0.03
const APART := 0.1
const DRAWN_FRAMES := 4
const NEAR := 0.05

var _pictures := {}


func _run() -> void:
	TestWindow.stay_awake(self)
	DirAccess.make_dir_recursive_absolute(OUT)
	await process_frame
	_services = load(SERVICES)
	ProjectSettings.set_setting(THEME_FONT, "")
	await _draw("web", Transform3D.IDENTITY, WEB_LAYER)
	await _draw("host", host_place(), HOST_LAYER)
	var differing := _share_differing(_pictures["web"], _pictures["host"])
	print("the pictures differ in %.2f%% of what they show" % (differing * 100.0))
	check.ok(differing < SAME, "the two pictures show the same")
	check.finish(self, "render_guest_scene.gd", 1)


func _draw(title: String, place: Transform3D, layer: int) -> void:
	seed(7)
	_replace_autoloads()
	await load(COVERAGE).forget()
	_services.world_layer = layer
	_build(place, layer, true)
	_camera.near = NEAR * place.basis.get_scale().x
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-SUN_FROM, Vector3.BACK)
	_stage.add_child(sun)
	await physics_frame
	await physics_frame
	await _plugins.start({"planet": _planet, "players": _players, "sounds": _sounds})
	_arrive()
	await _wait(SETTLE)
	_change_and_speak()
	await _wait(SETTLE)
	for i in DRAWN_FRAMES:
		await process_frame
	RenderingServer.force_draw()
	var picture := root.get_texture().get_image()
	picture.save_png(OUT + title + ".png")
	_pictures[title] = picture
	await _strike()


# Of the points where either picture shows something, the share whose colours are clearly apart.
static func _share_differing(one: Image, other: Image) -> float:
	var empty := one.get_pixel(0, 0)
	var drawn := 0
	var apart := 0
	for y in one.get_height():
		for x in one.get_width():
			var a := one.get_pixel(x, y)
			var b := other.get_pixel(x, y)
			drawn += int(_is_apart(a, empty) or _is_apart(b, empty))
			apart += int(_is_apart(a, b))
	return float(apart) / maxi(drawn, 1)


static func _is_apart(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > APART
