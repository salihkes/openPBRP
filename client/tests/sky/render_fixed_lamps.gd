# Renders lamplight at night in the stand-in town, kind by kind, for comparing renderers.
extends SceneTree

const Rig := preload("res://tests/sky/rig.gd")
const Town := preload("res://tests/weather/stand_in_town.gd")
const EarthWeather := preload("res://tests/weather/earth_weather.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const Awake := preload("res://tests/support/window.gd")
const SIZE := Vector2i(960, 600)
const PLACE := Vector2(38.0, 27.0)
const SHOT_FRAMES := 30
const WARM_UP_FRAMES := 8
const SPOT := Vector2(-8.0, -7.0)
const CAMERA_AT := Vector3(0.0, 3.4, 8.0)
const CAMERA_PITCH := -20.0
const WARM := Color(1.0, 0.82, 0.55)
const COOL := Color(0.6, 0.75, 1.0)
# Each lamp: the set it is lit with, its kind, where it hangs (east, up, north of the spot in
# metres), its colour, energy and range, and whether it casts shadows.
const LAMPS := [
	["omni", "omni", Vector3(-2.5, 2.2, 0.5), WARM, 0.28, 9.0, false],
	["omni", "omni", Vector3(2.0, 1.2, -1.5), COOL, 1.12, 4.5, false],
	["spot", "spot", Vector3(-3.0, 3.5, -2.0), WARM, 1.5, 12.0, false],
	["spot", "spot", Vector3(3.0, 3.0, 1.0), COOL, 1.0, 9.0, false],
	["shadowed", "omni", Vector3(0.0, 2.4, 1.5), WARM, 0.8, 9.0, true],
	["shadowed", "spot", Vector3(-3.5, 3.2, 2.5), COOL, 1.5, 12.0, true],
]
const SETS := ["omni", "spot", "shadowed", "all"]

var _rig := Rig.new()
var _town := Town.new()
var _site := Vector3.BACK
var _out := ""
var _only := ""
var _lamps := []


# Run with a window and --fixed-fps 60. After "--": out=<folder> for the pictures,
# only=<start of a shot's name>.
func _initialize() -> void:
	for word: String in OS.get_cmdline_user_args():
		if word.begins_with("out="):
			_out = word.trim_prefix("out=")
		elif word.begins_with("only="):
			_only = word.trim_prefix("only=")
	if _out == "":
		push_error("name a folder: -- out=<folder>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	Awake.stay_awake(self)
	root.size = SIZE
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_rig.planet.focus = Frame.direction(PLACE.x, PLACE.y)
	_site = _dry_site()
	_town.build(_rig.planet, _site)
	root.add_child(_rig)
	_rig.stand(_site, Rig.EYE_HEIGHT, 200.0, 8.0)
	Engine.time_scale = 0.0
	for i in WARM_UP_FRAMES:
		await process_frame
	_rig.weather.use_field(EarthWeather.new(Rig.SEED, _rig.planet.radius))
	_rig.clock = _rig.find_clock(func(wx: Dictionary) -> bool:
		return wx.cover > 0.3 and wx.cover < 0.45 and wx.fog < 0.05)
	_furnish()
	var eye := _standing(SPOT + Vector2(CAMERA_AT.x, -CAMERA_AT.z), CAMERA_AT.y)
	_rig.up = eye.origin.normalized()
	_rig.look_from(eye.origin, eye.basis.rotated(eye.basis.x, deg_to_rad(CAMERA_PITCH)))
	_rig.place_sun(-32.0, 320.0)
	_rig.sky.set_bodies([])
	for tier: int in Rig.TIER_NAMES:
		_rig.set_quality(tier)
		for lit: String in SETS:
			_light(lit)
			await _shoot("lamp_%s_%s" % [lit, Rig.TIER_NAMES[tier]])
	quit(0)


# Lights the lamps of one set, or all of them.
func _light(lit: String) -> void:
	for lamp: Array in _lamps:
		lamp[0].visible = lit == "all" or lamp[1] == lit


# Things for the lamps to shine on: a wall, a polished block, a metal ball and a rough one.
func _furnish() -> void:
	var wall := Vector3(7.0, 2.6, 0.3)
	var block := Vector3(1.2, 1.2, 1.2)
	_solid(BoxMesh.new(), wall, Vector3(0.0, 1.3, 3.2), Color(0.62, 0.5, 0.4), 0.85, 0.0)
	_solid(BoxMesh.new(), block, Vector3(-1.2, 0.6, 0.0), Color(0.2, 0.4, 0.7), 0.2, 0.0)
	_solid(SphereMesh.new(), Vector3.ONE, Vector3(1.0, 0.5, 0.0), Color(0.8, 0.8, 0.8), 0.25, 1.0)
	_solid(SphereMesh.new(), Vector3.ONE, Vector3(2.6, 0.5, 0.8), Color(0.75, 0.2, 0.15), 0.8, 0.0)
	for lamp: Array in LAMPS:
		var light: Light3D = SpotLight3D.new() if lamp[1] == "spot" else OmniLight3D.new()
		light.light_color = lamp[3]
		light.light_energy = lamp[4]
		light.shadow_enabled = lamp[6]
		light.set("spot_range" if lamp[1] == "spot" else "omni_range", lamp[5])
		light.set("spot_attenuation" if lamp[1] == "spot" else "omni_attenuation", 1.15)
		var at: Vector3 = lamp[2]
		light.transform = _standing(SPOT + Vector2(at.x, at.z), at.y)
		if lamp[1] == "spot":
			light.spot_angle = 38.0
			# A spot shines along its own -z: turned to look down at the middle of the spot.
			var target := _standing(SPOT, 0.3).origin
			var up := light.transform.origin.normalized()
			light.transform = light.transform.looking_at(target, up)
		_rig.add_child(light)
		_lamps.append([light, lamp[0]])


func _solid(mesh: PrimitiveMesh, size: Vector3, at: Vector3, color: Color, roughness: float,
		metallic: float) -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = roughness
	paint.metallic = metallic
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.scale = size
	node.material_override = load("res://src/sky/web_surface.gd").of(paint)
	var stood := _standing(SPOT + Vector2(at.x, at.z), at.y)
	node.transform = stood * Transform3D(Basis.from_scale(size))
	_rig.add_child(node)


# Upright on the ground at an offset (east, north) from the town's site, facing north.
func _standing(at: Vector2, rise: float) -> Transform3D:
	var planet := _rig.planet
	var up := Rig.offset(_site, planet.radius, at)
	var basis := Basis(Frame.east(up), up, -Frame.north(up))
	return Transform3D(basis.orthonormalized(), up * (planet.surface_radius(up) + rise))


func _shoot(title: String) -> void:
	if not title.begins_with(_only):
		return
	Engine.time_scale = 1.0
	for i in SHOT_FRAMES:
		await process_frame
	Engine.time_scale = 0.0
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(title + ".png"))
	print("saved ", title)


# The highest ground near the focus, so the town stands clear of the sea.
func _dry_site() -> Vector3:
	var planet := _rig.planet
	var best := planet.focus
	for here: Vector3 in _rig.nearby(40.0, 4.0):
		if planet.surface_radius(here) > planet.surface_radius(best):
			best = here
	return best
