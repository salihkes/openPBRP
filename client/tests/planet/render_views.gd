# Renders the Earth from space and from the ground into output/planet for a human to look at.
extends SceneTree

const Frame := preload("res://src/planet/surface_frame.gd")
const StandInWater := preload("res://tests/planet/stand_in_water.gd")
const EARTH := "res://content/earth/earth.tscn"
const OUTPUT := "res://../output/planet/"
const SETTLE_FRAMES := 12
const STREET_LENGTH := 220.0
const ORBIT := 1900.0
const FAR_ABOVE := 700.0

var _planet: Node3D
var _camera: Camera3D
var _sun := DirectionalLight3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_set_stage()
	await _shoot("space_europe", Frame.direction(30.0, 20.0) * ORBIT, Vector3.ZERO, Vector3.UP)
	await _shoot("space_americas", Frame.direction(10.0, -80.0) * ORBIT, Vector3.ZERO, Vector3.UP)
	await _shoot("space_pole", Frame.direction(80.0, 0.0) * 1500.0, Vector3.ZERO, Vector3.BACK)
	await _ground_shot("coast_walking", 40.99, 28.9, 60.0, 1.6, 6.0)
	await _ground_shot("meadow_walking", 49.5, 3.0, 300.0, 1.6, 8.0)
	await _ground_shot("coast_low_air", 40.9, 28.9, 20.0, 40.0, 150.0)
	await _ground_shot("alps_walking", 46.3, 9.0, 150.0, 2.0, 30.0)
	await _ground_shot("alps_air", 45.0, 8.0, 10.0, 80.0, 250.0)
	await _ground_shot("lake_victoria", -2.6, 32.5, 20.0, 3.0, 12.0)
	await _cube_corner_shot()
	await _building_shots()
	quit(0)


# The Earth with stand-in water, a camera and a sun, and the folder the pictures go to.
func _set_stage() -> void:
	_planet = load(EARTH).instantiate()
	root.add_child(_planet)
	_planet.water_surface_added.connect(StandInWater.tint)
	_camera = Camera3D.new()
	root.add_child(_camera)
	_add_light()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))


func _ground_shot(title: String, latitude: float, longitude: float, heading: float,
		eye_height: float, look_ahead: float) -> void:
	var direction := Frame.direction(latitude, longitude)
	_planet.set_viewer(direction * _planet.radius)
	await _settle()
	var feet: float = maxf(_planet.surface_radius(direction), _planet.water_radius(direction))
	var eye := direction * (feet + eye_height)
	var forward := Frame.basis(direction, deg_to_rad(heading)) * Vector3.FORWARD
	var target := Frame.walk(direction, forward, look_ahead, _planet.radius) * feet
	await _shoot(title, eye, target, direction)


func _shoot(title: String, eye: Vector3, target: Vector3, up: Vector3) -> void:
	var altitude: float = eye.length() - _planet.radius
	_camera.near = clampf(altitude * 0.2, 0.05, 400.0)
	_camera.far = eye.length() + _planet.radius * 2.0
	_camera.look_at_from_position(eye, target, up)
	var noon := eye.normalized()
	var sunward := noon + Frame.east(noon) * 0.6 + Frame.north(noon) * 0.3
	_sun.look_at_from_position(sunward, Vector3.ZERO, Vector3.UP)
	_planet.set_viewer(eye)
	await _settle()
	# A window hidden behind others stops drawing by itself; this draws it regardless.
	RenderingServer.force_draw()
	var image := root.get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path(OUTPUT) + title + ".png")
	print("saved ", title, " patches=", _planet.get_node("Terrain").patch_count())


# Looks straight down a corner where three cube faces meet: any seam would show as a line.
func _cube_corner_shot() -> void:
	var corner := Vector3(1, 1, 1).normalized()
	await _shoot("cube_corner_space", corner * 1500.0, Vector3.ZERO, Vector3.UP)
	var eye: Vector3 = corner * (_planet.radius + 45.0)
	_planet.set_viewer(eye)
	await _settle()
	await _shoot("cube_corner_low", eye, Vector3.ZERO, Vector3.UP)


# The same long flat-authored street twice on a plain: one bent round the planet, one left flat.
func _building_shots() -> void:
	var site := Frame.direction(-24.5, 133.5)
	var beside := Frame.walk(site, Frame.north(site), 60.0, _planet.radius)
	_planet.load_detail_at(site)
	var placements: Node3D = _planet.get_node("Placements")
	var bent := _street(Color(0.85, 0.45, 0.3))
	bent.set_meta("curve", true)
	var flat := _street(Color(0.3, 0.5, 0.85))
	for pair in [[bent, site], [flat, beside]]:
		var street: Node3D = pair[0]
		street.set_meta("pad", 0.0)
		street.position = pair[1] * FAR_ABOVE
		placements.add_child(street)
		placements.seat(street)
		street.transform = Transform3D(Frame.basis(pair[1], 0.0), street.position)
	while not placements.is_settled():
		await process_frame
	await _street_shots(site, beside)
	bent.queue_free()
	flat.queue_free()


# Both streets from a hill behind them, then from beyond their far ends.
func _street_shots(site: Vector3, beside: Vector3) -> void:
	var back := Frame.walk(site, Frame.north(site), -190.0, _planet.radius)
	var ground: float = _planet.surface_radius(site)
	var between := (site + beside).normalized() * ground
	await _shoot("street_bent_and_flat", back * (ground + 55.0), between, site)
	var end := Frame.walk(site, Frame.east(site), STREET_LENGTH * 0.5 + 40.0, _planet.radius)
	end = Frame.walk(end, Frame.north(end), 30.0, _planet.radius)
	var middle := Frame.walk(site, Frame.north(site), 30.0, _planet.radius) * (ground + 4.0)
	await _shoot("street_ends", end * (ground + 6.0), middle, end)


func _street(colour: Color) -> Node3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	var street := Node3D.new()
	var road := MeshInstance3D.new()
	road.mesh = PlaneMesh.new()
	road.mesh.size = Vector2(STREET_LENGTH, 16.0)
	road.position = Vector3(0, 0.1, 0)
	road.material_override = paint
	street.add_child(road)
	for i in range(-5, 6):
		var house := MeshInstance3D.new()
		house.mesh = BoxMesh.new()
		house.mesh.size = Vector3(12, 8 + 3 * (absi(i) % 3), 8)
		house.position = Vector3(i * 20.0, house.mesh.size.y * 0.5, -3.0)
		house.material_override = paint
		street.add_child(house)
	return street


func _settle() -> void:
	var calm := 0
	while calm < SETTLE_FRAMES:
		await process_frame
		var tiles: Node = _planet.get_node("Tiles")
		calm = calm + 1 if _planet.is_surface_ready() and tiles.is_idle() else 0


func _add_light() -> void:
	root.add_child(_sun)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color(0.02, 0.03, 0.06)
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color(0.55, 0.62, 0.75)
	sky.environment.ambient_light_energy = 0.5
	root.add_child(sky)
