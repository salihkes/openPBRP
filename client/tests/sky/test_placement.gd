# Checks that sky, weather and water answer the same wherever a scene puts the planet.
extends SceneTree

const Rig := preload("res://tests/sky/rig.gd")
const Town := preload("res://tests/weather/stand_in_town.gd")
const Scripted := preload("res://tests/weather/scripted_weather.gd")
const Water := preload("res://src/water/water.gd")
const Quality := preload("res://src/sky/quality.gd")
const Place := preload("res://src/sky/place.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const Checks := preload("res://tests/support/checks.gd")
const HOST_UNIT := 0.564711
const SITE := Vector2(38.0, 27.0)
const CLOCK := 1798286400.0
const CLOCK_STEP := 0.5
const FRAME_LIMIT := 4000
const SETTLE_FRAMES := 12
# Metres and shares that two placements may differ by: the scene's numbers are single floats.
const NEAR_METRES := 0.01
const NEAR_SHARE := 1e-3
const ROOF_CELL_SLACK := 0.05
const EXPECTED_CHECKS := 72

var _check := Checks.new()
var _home := Rig.new()
var _away := Rig.new()
var _host := Transform3D(
	Basis(Vector3(0.3, 1.0, 0.2).normalized(), 1.1).scaled(Vector3.ONE * HOST_UNIT),
	Vector3(0.0, -722.8, 0.0))
var _site := Vector3.BACK


func _initialize() -> void:
	_away.transform = _host
	var focus := Frame.direction(SITE.x, SITE.y)
	for rig: Rig in [_home, _away]:
		rig.planet.focus = focus
	_site = _dry_site(_home)
	for rig: Rig in [_home, _away]:
		Town.new().build(rig.planet, _site)
		root.add_child(rig)
	_run.call_deferred()


func _run() -> void:
	for rig: Rig in [_home, _away]:
		rig.set_quality(Quality.MEDIUM)
		rig.clock = CLOCK
		rig.weather.use_field(_storm())
	await _test_frames_told()
	await _test_weather_here()
	await _test_shelter_and_roofs()
	await _test_lightning()
	await _test_sky()
	await _test_under_water()
	_test_wakes()
	await _test_sea()
	_check.finish(self, "placement", EXPECTED_CHECKS)


# Steady rain under a thunderstorm, the same everywhere.
func _storm() -> Scripted:
	var storm := Scripted.new()
	storm.add(INF, Vector4(0.8, 0.0, 10.0, 0.9), {"thunder": 1.0, "wind": 6.0})
	return storm


# Stands both cameras at the same place of the planet and gives both the same sun.
func _stand(at: Vector2, height: float, heading: float, pitch: float) -> void:
	for rig: Rig in [_home, _away]:
		rig.stand(Rig.offset(_site, rig.planet.radius, at), height, heading, pitch)
		rig.place_sun(34.0, 200.0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


# Runs on until something holds for both, and reports whether it came to.
func _until(is_so: Callable) -> bool:
	for i in FRAME_LIMIT:
		if is_so.call(_home) and is_so.call(_away):
			return true
		await process_frame
	return false


# A position of the away scene, back in its planet's frame.
func _back(position: Vector3) -> Vector3:
	return _host.affine_inverse() * position


func _test_frames_told() -> void:
	_stand(Vector2(15.0, -8.0), 7.0, 318.0, -17.0)
	await _frames(SETTLE_FRAMES)
	var turn := _host.basis.orthonormalized()
	_check.near(Place.unit(_host), HOST_UNIT, "a placement's unit is its scale", 1e-6)
	_check.ok(Place.turn(_host).is_equal_approx(turn), "and its turn is its rotation alone")
	var materials := {
		"the dome": (_away.sky.get_node("Dome") as MeshInstance3D).material_override,
		"the aerial pass": (_away.sky.get_node("Aerial") as MeshInstance3D).material_override,
		"the rain": _falling(_away).material_override,
		"the bolt": (_away.weather.find_child("Bolt", true, false) as Node3D).material_override,
		"the sea": (_away.water.get_node("Sea") as MeshInstance3D).material_override,
		"the veil": (_away.water.get_node("Veil") as MeshInstance3D).material_override,
	}
	for title: String in materials:
		var material: ShaderMaterial = materials[title]
		var told: Variant = material.get_shader_parameter(Place.TO_WORLD)
		_check.ok(told is Transform3D and (told as Transform3D).is_equal_approx(_host),
			"%s is told where the planet sits" % title)
		_check.near(material.get_shader_parameter(Place.UNIT), HOST_UNIT,
			"%s is told the scene's units" % title, 1e-6)
	var at_home: ShaderMaterial = (_home.sky.get_node("Dome") as MeshInstance3D).material_override
	_check.same(at_home.get_shader_parameter(Place.TO_WORLD), null,
		"a planet at the origin leaves the shaders as they are")


# One of the meshes that draw what falls; a change of quality tier replaces them all.
func _falling(rig: Rig) -> MultiMeshInstance3D:
	for node in rig.weather.get_node("Precipitation").get_children():
		if node is MultiMeshInstance3D and not node.is_queued_for_deletion():
			return node
	return null


func _test_weather_here() -> void:
	var ok := await _until(func(rig: Rig) -> bool: return rig.weather.is_ground_known())
	_check.ok(ok, "both know the ground's state")
	await _frames(SETTLE_FRAMES)
	var a: Dictionary = _home.weather.here
	var b: Dictionary = _away.weather.here
	_check.same(a.keys(), b.keys(), "the weather here has the same entries")
	for key: String in a:
		if a[key] is Vector3:
			_check.ok((a[key] as Vector3).distance_to(b[key]) < NEAR_METRES,
				"%s is the same in the planet's frame" % key)
		else:
			_check.near(b[key], a[key], "%s is the same" % key, NEAR_SHARE)
	_check.ok(a.rain > 0.5 and a.wetness > 0.1, "and it is raining on wet ground")


func _test_shelter_and_roofs() -> void:
	# Under the shed's roof, then out in the open beside it.
	_stand(Vector2(0.0, 0.5), 1.7, 355.0, 2.0)
	var ok := await _until(func(rig: Rig) -> bool:
		return rig.weather.shelter > 0.9 and _is_mapped_here(rig))
	_check.ok(ok, "both find the roof overhead")
	_check.near(_away.weather.shelter, _home.weather.shelter, "by the same share", NEAR_SHARE)
	_check.near(_roofs(_away).roof_height(), _roofs(_home).roof_height(),
		"and at the same height over the viewer", NEAR_METRES)
	_check.ok(_roofs(_home).roof_height() > 1.0, "which is the shed's roof")
	var a: Dictionary = _roofs(_home).parameters
	var b: Dictionary = _roofs(_away).parameters
	for key: String in ["roof_origin", "roof_east", "roof_north", "roof_up"]:
		_check.ok((a[key] as Vector3).distance_to(b[key]) < NEAR_METRES,
			"the map's %s is the same in the planet's frame" % key)
	_check.ok(_share_of_equal_cells(a.roofs, b.roofs) > 0.99, "the maps of roofs agree")
	_stand(Vector2(0.0, 9.0), 1.7, 355.0, 2.0)
	ok = await _until(func(rig: Rig) -> bool: return rig.weather.shelter < 0.05)
	_check.ok(ok, "both find the open sky beside it")


func _roofs(rig: Rig) -> Node3D:
	return rig.weather.get_node("Overlay").roofs


# True once the map of roofs has been drawn whole around where the camera now stands.
func _is_mapped_here(rig: Rig) -> bool:
	var roofs := _roofs(rig)
	if not roofs.is_drawn() or roofs.parameters.is_empty():
		return false
	return (roofs.parameters.roof_origin as Vector3).distance_to(rig.camera.position) < 1.0


# The share of the cells of two roof maps that hold the same height.
func _share_of_equal_cells(a: Texture2D, b: Texture2D) -> float:
	var first := a.get_image()
	var second := b.get_image()
	var equal := 0
	for y in first.get_height():
		for x in first.get_width():
			var gap := absf(first.get_pixel(x, y).r - second.get_pixel(x, y).r)
			equal += 1 if gap < ROOF_CELL_SLACK else 0
	return float(equal) / (first.get_width() * first.get_height())


func _test_lightning() -> void:
	_stand(Vector2(15.0, -8.0), 7.0, 318.0, -17.0)
	var struck := false
	for i in FRAME_LIMIT:
		for rig: Rig in [_home, _away]:
			rig.clock += CLOCK_STEP
		await process_frame
		if _home.weather.flash.w > 0.0:
			struck = true
			break
	_check.ok(struck, "lightning strikes at home")
	_check.ok(_away.weather.flash.w > 0.0, "and away in the same frame")
	_check.ok(_home.weather.flash.distance_to(_away.weather.flash) < NEAR_SHARE,
		"at the same place in the cloud")
	for title: String in ["Bolt", "ReturnStroke", "Peal"]:
		var a: Node3D = _home.weather.find_child(title, true, false)
		var b: Node3D = _away.weather.find_child(title, true, false)
		_check.ok(a.global_position.length() > _home.planet.radius * 0.9
			and _back(b.global_position).distance_to(a.global_position) < NEAR_METRES * 10.0,
			"%s stands at the same place of the planet" % title)
	var glow: OmniLight3D = _home.weather.find_child("ReturnStroke", true, false)
	var far_glow: OmniLight3D = _away.weather.find_child("ReturnStroke", true, false)
	_check.near(far_glow.omni_range, glow.omni_range * HOST_UNIT,
		"the flash reaches as far in metres", NEAR_METRES)
	_check.near(far_glow.light_energy,
		glow.light_energy * pow(HOST_UNIT, glow.omni_attenuation),
		"and is as bright at the same distance in metres", NEAR_SHARE)
	var peal: AudioStreamPlayer3D = _home.weather.find_child("Peal", true, false)
	var far_peal: AudioStreamPlayer3D = _away.weather.find_child("Peal", true, false)
	_check.near(far_peal.unit_size, peal.unit_size * HOST_UNIT,
		"the thunder carries as far in metres", NEAR_METRES)
	_check.near(far_peal.max_distance, peal.max_distance * HOST_UNIT,
		"and dies away as far off", NEAR_METRES)


func _test_sky() -> void:
	await _frames(SETTLE_FRAMES)
	var turn := _host.basis.orthonormalized()
	var a := _home.sky
	var b := _away.sky
	_check.near(b.daylight, a.daylight, "daylight is the same", NEAR_SHARE)
	_check.ok(a.daylight > 0.9, "and it is day")
	var dome: Node3D = a.get_node("Dome")
	var far_dome: Node3D = b.get_node("Dome")
	_check.ok(dome.global_position.distance_to(_home.camera.global_position) < NEAR_METRES,
		"the dome is centred on the viewer at home")
	_check.ok(far_dome.global_position.distance_to(_away.camera.global_position) < NEAR_METRES,
		"and away")
	_check.ok(far_dome.global_basis.orthonormalized().is_equal_approx(turn),
		"where it is turned as the planet is")
	_check.ok((turn * a.sun.global_basis.z).distance_to(b.sun.global_basis.z) < NEAR_SHARE,
		"the sun shines from the same side of the planet")
	_check.ok((turn * a.moonlight.global_basis.z).distance_to(b.moonlight.global_basis.z)
		< NEAR_SHARE, "and so does the night's fill light")
	_check.near(b.sun.light_energy, a.sun.light_energy, "with the same strength", NEAR_SHARE)
	_check.near(b.sun.directional_shadow_max_distance,
		a.sun.directional_shadow_max_distance * HOST_UNIT,
		"shadows reach as far in metres", NEAR_METRES)
	_check.near(b.environment.fog_density * HOST_UNIT, a.environment.fog_density,
		"the fog is as thick to the metre", 1e-7)
	_check.near(b.environment.ambient_light_energy, a.environment.ambient_light_energy,
		"the ambient light is the same", NEAR_SHARE)
	var observer: Vector3 = (dome as MeshInstance3D).material_override.get_shader_parameter(
		"observer")
	var far_observer: Vector3 = (far_dome as MeshInstance3D).material_override \
		.get_shader_parameter("observer")
	_check.ok(observer.distance_to(far_observer) < NEAR_SHARE * 0.1,
		"the air is seen from the same place of the planet")


func _test_under_water() -> void:
	var shore := Rig.offset(_site, _home.planet.radius, Vector2(0.0, 9.0))
	var deep := _deepest(_home)
	var level: float = _home.planet.sea_radius
	for rig: Rig in [_home, _away]:
		rig.look_from(deep * (level - 1.5), Basis.looking_at(Frame.north(deep), deep))
	await _frames(SETTLE_FRAMES)
	var a := _home.water
	var b := _away.water
	var under := a.submersion(_home.camera.global_position)
	_check.near(under, 1.5, "the camera is a metre and a half under water at home", NEAR_METRES)
	_check.near(b.submersion(_away.camera.global_position), under, "and away", NEAR_METRES)
	_check.near(b.submersion(_host * (deep * (level + 2.0))), -2.0,
		"above the water away, a point is as far above it", NEAR_METRES)
	_check.same(b.submersion(_host * (shore * (level + 50.0))), Water.NO_WATER,
		"and there is no water over the land")
	_check.ok((a.get_node("Veil") as Node3D).visible and (b.get_node("Veil") as Node3D).visible,
		"both draw the veil of being under water")


func _test_wakes() -> void:
	var a := _home.water
	var b := _away.water
	var place := _deepest(_home) * _home.planet.sea_radius
	a.add_wake(place, 0.8)
	b.add_wake(_host * place, 0.8)
	var wake := a.wakes()[a.wakes().size() - 1]
	var far_wake := b.wakes()[b.wakes().size() - 1]
	_check.ok(Vector3(wake.x, wake.y, wake.z).distance_to(
		Vector3(far_wake.x, far_wake.y, far_wake.z)) < NEAR_METRES,
		"a wake lies at the same place of the planet")


func _test_sea() -> void:
	var sea: Node3D = _home.water.get_node("Sea")
	var far_sea: Node3D = _away.water.get_node("Sea")
	_check.ok(sea.basis.is_equal_approx(far_sea.basis), "the sea's cap is turned alike")
	_check.ok(_back(far_sea.global_position).length() < NEAR_METRES,
		"and is centred on the planet away")
	# Each water dresses the surfaces of its own planet and leaves the other's alone.
	var material: Material = (sea as MeshInstance3D).material_override
	var far_material: Material = (far_sea as MeshInstance3D).material_override
	var lake := MeshInstance3D.new()
	lake.mesh = QuadMesh.new()
	lake.add_to_group(Water.GROUP)
	_away.planet.add_child(lake)
	await _frames(SETTLE_FRAMES)
	_check.ok(lake.material_override == far_material and lake.material_override != material,
		"a lake is dressed by the water of its own planet")


# The highest ground near the focus, so the town stands clear of the sea.
func _dry_site(rig: Rig) -> Vector3:
	var best := rig.planet.focus
	for here: Vector3 in rig.nearby(40.0, 4.0):
		if rig.planet.surface_radius(here) > rig.planet.surface_radius(best):
			best = here
	return best


func _deepest(rig: Rig) -> Vector3:
	var deep := rig.planet.focus
	for here: Vector3 in rig.nearby(45.0, 3.0):
		if rig.planet.surface_radius(here) < rig.planet.surface_radius(deep):
			deep = here
	return deep
