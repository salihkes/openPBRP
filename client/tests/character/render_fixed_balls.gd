# Renders countryballs in sun, shade, under a roof, in rain and at night, for comparing renderers.
extends SceneTree

const Rig := preload("res://tests/sky/rig.gd")
const Town := preload("res://tests/weather/stand_in_town.gd")
const EarthWeather := preload("res://tests/weather/earth_weather.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const Awake := preload("res://tests/support/window.gd")
const BALL := "res://src/character/countryball.gd"
const FLAGS := "res://src/character/flags.gd"
const GAME := "res://tests/character/still_game.gd"
const FLAG_FILES := "res://../server/assets/"
const MORPHS := "res://../server/assets/worlds/heritage/manifest.json"
const SIZE := Vector2i(960, 600)
const PLACE := Vector2(38.0, 27.0)
const SHOT_FRAMES := 30
const WARM_UP_FRAMES := 8
const FIT_FRAMES := 900
const FLAG_FRAMES := 20
const SPACING := 1.15
const CAMERA_BACK := 3.3
const CAMERA_HEIGHT := 1.25
const CAMERA_PITCH := -5.0
const OPEN_SPOT := Vector2(-8.0, -7.0)
const SHADE_SPOT := Vector2(9.0, 15.4)
const ROOF_SPOT := Vector2(0.0, 0.7)
const SLAB := 0.1
const LAMP_AT := Vector3(1.6, 2.4, 1.2)
const LAMP_COLOR := Color(1.0, 0.82, 0.55)
const STILL_CLOCK := 1798286400.0
const HOST_TURN := Vector3(0.3, 1.0, 0.2)
const HOST_ANGLE := 1.1
const HOST_UNIT := 0.564711
const HOST_CENTRE := Vector3(0.0, -722.8, 0.0)
# Each ball: the file of its flag, its look, and what it is called and says.
const CAST := [
	{"file": "flags/germany", "look": {"flag": "germany"}, "label": "Guest2",
		"say": "Hi there! Welcome."},
	{"file": "flags/japan", "look": {"flag": "japan", "mood": "happy",
		"items": ["gentleman_hat", "scarf"]}},
	{"file": "flags/israel", "look": {"flag": "israel", "shape": "tesseract"}, "label": "Cube"},
	{"file": "worlds/heritage/flags/pbrp_g1_unitedkingdom",
		"look": {"flag": "pbrp_g1_unitedkingdom"}},
	{"file": "flags/italy", "look": {"flag": "italy", "shape": "rectangle_horizontal",
		"mood": "angry", "items": ["glasses"]}, "say": "Rain again."},
]

var _rig := Rig.new()
var _town := Town.new()
var _site := Vector3.BACK
var _out := ""
var _only := ""
var _has_balls := true
var _place := Transform3D.IDENTITY
var _balls: Array[Node3D] = []
var _lamp := OmniLight3D.new()


# Run with a window and --fixed-fps 60. After "--": out=<folder> for the pictures, place=host
# to stand the planet where a host scene would, balls=no for the views alone, only=<name start>.
func _initialize() -> void:
	for word: String in OS.get_cmdline_user_args():
		if word.begins_with("out="):
			_out = word.trim_prefix("out=")
		elif word.begins_with("only="):
			_only = word.trim_prefix("only=")
		elif word == "balls=no":
			_has_balls = false
		elif word == "place=host":
			var turn := Basis(HOST_TURN.normalized(), HOST_ANGLE)
			_place = Transform3D(turn.scaled(Vector3.ONE * HOST_UNIT), HOST_CENTRE)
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
	await _stand_in_services()
	_rig.transform = _place
	_rig.planet.focus = Frame.direction(PLACE.x, PLACE.y)
	_site = _dry_site()
	_town.build(_rig.planet, _site)
	root.add_child(_rig)
	_rig.stand(_site, Rig.EYE_HEIGHT, 200.0, 8.0)
	Engine.time_scale = 0.0
	for i in WARM_UP_FRAMES:
		await process_frame
	_rig.weather.use_field(EarthWeather.new(Rig.SEED, _rig.planet.radius))
	_rig.stand(_site, Rig.EYE_HEIGHT, 200.0, 8.0)
	var fair := _rig.find_clock(func(wx: Dictionary) -> bool:
		return wx.cover > 0.3 and wx.cover < 0.45 and wx.fog < 0.05)
	var rainy := _rig.find_clock(func(wx: Dictionary) -> bool: return wx.rain > 0.6)
	if _has_balls:
		await _cast()
	_add_lamp()
	for tier: int in Rig.TIER_NAMES:
		_rig.set_quality(tier)
		await _shots(fair, rainy, Rig.TIER_NAMES[tier])
	quit(0)


# The game's clock stands still, and the catalog knows a server's flags drawn on paper.
func _stand_in_services() -> void:
	var game: Node = root.get_node("Game")
	root.remove_child(game)
	game.free()
	game = load(GAME).new()
	game.name = "Game"
	game.now = STILL_CLOCK
	root.add_child(game)
	var packs := root.get_node("Packs")
	await packs.prepare()
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MORPHS))
	var catalog: Dictionary = packs.catalog().duplicate()
	catalog["morphs"] = manifest["catalog"]["morphs"]
	packs.set("_manifest", {"packs": {}, "catalog": catalog})


func _cast() -> void:
	var flags: Script = load(FLAGS)
	for part: Dictionary in CAST:
		var ball: Node3D = load(BALL).new()
		_rig.add_child(ball)
		ball.apply_look(part["look"])
		_balls.append(ball)
	for i in FLAG_FRAMES:
		await process_frame
	for i in CAST.size():
		var file := ProjectSettings.globalize_path(FLAG_FILES + CAST[i]["file"] + ".png")
		var image := Image.load_from_file(file)
		image.convert(Image.FORMAT_RGBA8)
		_balls[i].set_flag_texture(flags.texture_from(image))
		_balls[i].set_label(CAST[i].get("label", ""))
	for i in FIT_FRAMES:
		if _balls.all(func(ball: Node3D) -> bool: return ball.is_dressed()):
			break
		await process_frame
	for ball in _balls:
		print("dressed %s: %s" % [ball.look()["flag"], ball.is_dressed()])


func _add_lamp() -> void:
	_lamp.light_color = LAMP_COLOR
	_lamp.light_energy = 2.0
	_lamp.omni_range = 9.0
	_lamp.omni_attenuation = 1.15
	_lamp.visible = false
	_rig.add_child(_lamp)


func _shots(fair: float, rainy: float, tag: String) -> void:
	_rig.clock = fair
	_line_up(OPEN_SPOT, 0.0, 180.0)
	_rig.place_sun(40.0, 150.0)
	_rig.sky.set_bodies([])
	await _shoot("ball_sun_" + tag)
	_line_up(SHADE_SPOT, 0.0, 0.0)
	_rig.place_sun(30.0, 180.0)
	await _shoot("ball_shade_" + tag)
	_line_up(ROOF_SPOT, SLAB, 180.0)
	_rig.place_sun(40.0, 150.0)
	await _shoot("ball_roof_" + tag)
	_line_up(OPEN_SPOT, 0.0, 180.0)
	_rig.clock = rainy
	await _shoot("ball_rain_" + tag)
	_rig.clock = fair
	_rig.place_sun(-32.0, 320.0)
	_rig.sky.set_bodies([{"name": "Moon", "direction": _rig.local_direction(34.0, 160.0),
		"angular_radius": deg_to_rad(0.26) * 4.0, "color": Color(0.82, 0.80, 0.74),
		"phase": 0.7, "sun_side": Vector3.ZERO}])
	await _shoot("ball_night_" + tag)
	_lamp.visible = true
	await _shoot("ball_lamp_" + tag)
	_lamp.visible = false


# Stands the balls in a row at a spot of the town, facing a heading, with the camera before them.
func _line_up(spot: Vector2, rise: float, heading: float) -> void:
	var turn := deg_to_rad(heading)
	var ahead := Vector2(sin(turn), cos(turn))
	var along := Vector2(ahead.y, -ahead.x)
	for i in _balls.size():
		var at := spot + along * (i - (_balls.size() - 1) * 0.5) * SPACING
		_balls[i].transform = _standing(at, rise, ahead)
	var eye := _standing(spot + ahead * CAMERA_BACK, rise + CAMERA_HEIGHT, -ahead)
	_rig.up = eye.origin.normalized()
	_rig.look_from(eye.origin, eye.basis.rotated(eye.basis.x, deg_to_rad(CAMERA_PITCH)))
	var lamp := spot + along * LAMP_AT.x + ahead * LAMP_AT.z
	_lamp.transform = _standing(lamp, rise + LAMP_AT.y, ahead)


# Upright on the ground at an offset (east, north) from the town's site, facing a level way.
func _standing(at: Vector2, rise: float, ahead: Vector2) -> Transform3D:
	var planet := _rig.planet
	var up := Rig.offset(_site, planet.radius, at)
	var facing := Frame.east(up) * ahead.x + Frame.north(up) * ahead.y
	var basis := Basis(facing.cross(up).normalized() * -1.0, up, -facing.normalized())
	return Transform3D(basis.orthonormalized(), up * (planet.surface_radius(up) + rise))


func _frames(count: int) -> void:
	Engine.time_scale = 1.0
	for i in count:
		await process_frame
	Engine.time_scale = 0.0


func _shoot(title: String) -> void:
	if not title.begins_with(_only):
		return
	for i in _balls.size():
		_balls[i].say(CAST[i].get("say", ""))
	await _frames(SHOT_FRAMES)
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
