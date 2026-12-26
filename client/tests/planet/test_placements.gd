# Checks placing flat scenes on the Earth: seating, bending, pads, collision and foundations.
extends "res://tests/planet/planet_test.gd"

const Frame := preload("res://src/planet/surface_frame.gd")
const Cube := preload("res://src/planet/cube_sphere.gd")
const Bender := preload("res://src/planet/mesh_bender.gd")
const Foundation := preload("res://src/planet/foundation.gd")
const EARTH := "res://content/earth/earth.tscn"
const SLACK := 0.004
const PLANE_SLACK := 0.02
const SEABED_SLACK := 0.002
const PAD := 25.0
const FALLOFF := 10.0
const FAR_ABOVE := 700.0
const HOUSE_SCALE := 2.0
const FINEST_LEVEL := 3
const FINEST_TILES := 8.0
# How far above or below the sea counts as clearly dry or clearly sunk.
const SHORE_MARGIN := 0.05
const PAD_SPOTS := [
	Vector2(0, 0), Vector2(12, 0), Vector2(0, -20), Vector2(-15, 15), Vector2(24, 0),
]

var _planet: Node3D
var _placements: Node3D


func run() -> void:
	at_least = 400
	_planet = load(EARTH).instantiate()
	_placements = _planet.get_node("Placements")
	root.add_child(_planet)
	await process_frame
	await _check_curved_house()
	await _check_flat_house()
	await _check_foundation()
	await _check_shore()


func _check_curved_house() -> void:
	var dir := _tile_centre(Frame.direction(39.5, 36.0))
	var house := _house()
	var turned := Basis(Vector3(1, 2, 3).normalized(), 1.1).scaled(Vector3.ONE * HOUSE_SCALE)
	house.transform = Transform3D(turned, dir * FAR_ABOVE)
	_placements.add_child(house)
	_placements.seat(house)
	var seat: float = _planet.base_surface_radius(dir)
	check.near(house.position.length(), seat, "a seated scene stands on the ground", SLACK)
	check.ok(house.basis.y.normalized().is_equal_approx(dir), "a seated scene stands upright")
	check.near(house.basis.get_scale().x, HOUSE_SCALE, "seating keeps the scale", 1e-4)
	house.set_meta("curve", true)
	house.set_meta("pad", PAD)
	house.set_meta("pad_falloff", FALLOFF)
	var started := Time.get_ticks_usec()
	await _settle()
	print("placements: one curved house with a %.0f m pad settled in %.1f ms"
			% [PAD, (Time.get_ticks_usec() - started) / 1000.0])
	await _time_pad_writing()
	_check_bent_house(house, seat)
	_check_pad(dir, seat)
	house.queue_free()
	await _settle()
	check.same(_planet.surface_radius(dir), _planet.base_surface_radius(dir),
			"the ground after its scene is removed")


func _time_pad_writing() -> void:
	var started := Time.get_ticks_usec()
	var frames := 0
	_planet.set_pads(_placements.pads())
	while not _planet.are_pads_written():
		await process_frame
		frames += 1
	print("placements: writing a %.0f m pad with a %.0f m slope took %.1f ms over %d frames"
			% [PAD, FALLOFF, (Time.get_ticks_usec() - started) / 1000.0, frames])


func _check_bent_house(house: Node3D, seat: float) -> void:
	var plaza: MeshInstance3D = house.get_node("Plaza")
	check.ok(plaza.mesh is ArrayMesh, "a curved scene's meshes are bent copies")
	for point: Vector3 in plaza.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		check.near(plaza.to_global(point).length(), seat, "a bent floor follows the ground's curve",
				SLACK)
	var door: Node3D = house.get_node("Door")
	check.near(door.global_position.length(), seat, "a marker is carried onto the curve", SLACK)
	_check_solid(plaza)
	_check_solid(house.get_node("Hall"))


# The pad is level inside, leaves the ground beyond alone, and is what the drawn ground reads.
func _check_pad(dir: Vector3, seat: float) -> void:
	for step: Vector2 in PAD_SPOTS:
		var toward := Frame.east(dir) * step.x + Frame.north(dir) * step.y
		var spot := Frame.walk(dir, toward, step.length(), _planet.radius)
		var level: float = _planet.surface_radius(spot)
		check.near(level, seat, "the pad is level %s m from its middle" % step, SLACK)
	var beyond := Frame.walk(dir, Frame.east(dir), PAD + FALLOFF + 3.0, _planet.radius)
	check.same(_planet.surface_radius(beyond), _planet.base_surface_radius(beyond),
			"the ground past the pad")
	var at := Cube.locate(dir)
	var tile: Object = _planet.get_node("Tiles").best(int(at.z), FINEST_LEVEL,
			int(at.x * FINEST_TILES), int(at.y * FINEST_TILES))
	check.ok(tile.heights != tile.source, "the pad is written into the height tile")
	if DisplayServer.get_name() == "headless":
		print("SKIPPED: the height texture can only be read back with a real renderer")
		return
	check.ok(tile.height_texture.get_image().get_data() == tile.heights,
			"the drawn ground reads the very same heights")


# A flat scene keeps its meshes and gets a pad that is a plane, not a cap.
func _check_flat_house() -> void:
	var dir := _tile_centre(Frame.direction(48.0, 2.0))
	var house := _house()
	house.position = dir * FAR_ABOVE
	house.set_meta("pad", PAD)
	_placements.add_child(house)
	_placements.seat(house)
	var plaza: MeshInstance3D = house.get_node("Plaza")
	var flat := plaza.mesh
	await _settle()
	check.ok(plaza.mesh == flat, "a scene without curve keeps its flat meshes")
	_check_solid(plaza)
	for reach in [8.0, 16.0, 22.0]:
		var spot := Frame.walk(dir, Frame.north(dir), reach, _planet.radius)
		var lift: float = (_planet.surface_point(spot) - house.position).dot(dir)
		check.near(lift, 0.0, "a flat scene's pad is a plane %s m out" % reach, PLANE_SLACK)
	house.queue_free()
	await _settle()


# A platform on a slope with no pad gets walls down into the ground.
func _check_foundation() -> void:
	var dir := _steep_spot(Frame.direction(46.3, 9.0))
	var house := _house()
	house.position = dir * FAR_ABOVE
	house.set_meta("curve", true)
	house.set_meta("pad", 0.0)
	_placements.add_child(house)
	_placements.seat(house)
	await _settle()
	var plaza: MeshInstance3D = house.get_node("Plaza")
	var support := plaza.get_node_or_null(Foundation.NODE_NAME) as MeshInstance3D
	check.ok(support != null, "a platform over a slope gets a foundation")
	check.ok(not (house.get_node("Hall") as Node).has_node(Foundation.NODE_NAME),
			"only platforms get foundations")
	if support != null:
		_check_walls(support, house.position.length())
	house.queue_free()
	await _settle()


func _check_walls(support: MeshInstance3D, platform: float) -> void:
	var deepest := 0.0
	for point: Vector3 in support.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var world := support.to_global(point)
		var ground: float = _planet.surface_radius(world.normalized())
		check.ok(world.length() <= maxf(ground, platform) + 0.01,
				"no foundation wall rises above its platform or the ground")
		deepest = maxf(deepest, platform - world.length())
	check.ok(deepest > 0.2, "the foundation reaches down the slope (%.2f m)" % deepest)
	var body := support.get_child(0) as StaticBody3D
	check.ok(body != null and body.collision_layer == 1, "the foundation is solid")


# By the sea a pad leaves the seabed alone unless the scene asks to affect water.
func _check_shore() -> void:
	var shore := _shore_spot(Frame.direction(41.01, 28.98))
	var sea: Vector3 = shore[1]
	var house := _house()
	house.position = shore[0] * FAR_ABOVE
	house.set_meta("curve", true)
	house.set_meta("pad", PAD)
	_placements.add_child(house)
	_placements.seat(house)
	await _settle()
	check.near(_planet.surface_radius(sea), _planet.base_surface_radius(sea),
			"a pad leaves the seabed alone", SEABED_SLACK)
	check.same(_planet.water_radius(sea), _planet.sea_radius, "the sea beside a pad")
	house.set_meta("affect_water", true)
	_placements.refresh(house)
	await _settle()
	check.ok(_planet.surface_radius(sea) > _planet.base_surface_radius(sea) + 0.01,
			"a pad that may affect water fills it in")
	house.queue_free()
	await _settle()


func _check_solid(instance: MeshInstance3D) -> void:
	var body := instance.get_node_or_null(Bender.BODY_NAME) as StaticBody3D
	check.ok(body != null, "%s is solid" % instance.name)
	if body != null:
		check.same(body.collision_layer, 1, "the layer %s collides on" % instance.name)
		check.ok(collision_faces(body) == mesh_faces(instance.mesh),
				"%s collides where it is drawn" % instance.name)


func _settle() -> void:
	for i in 4:
		await process_frame
	while not _placements.is_settled() or not _planet.are_pads_written():
		await process_frame
	await process_frame
	await process_frame


# The middle of the finest tile around a direction, so one tile holds the whole test site.
func _tile_centre(dir: Vector3) -> Vector3:
	var at := Cube.locate(dir)
	var centre := Cube.direction(int(at.z), (floorf(at.x * FINEST_TILES) + 0.5) / FINEST_TILES,
			(floorf(at.y * FINEST_TILES) + 0.5) / FINEST_TILES)
	_planet.load_detail_at(centre)
	return centre


# The steepest dry spot on a line walked north from a tile's middle.
func _steep_spot(near_dir: Vector3) -> Vector3:
	var centre := _tile_centre(near_dir)
	var best := centre
	var steepest := 0.0
	for i in range(-30, 31):
		var dir := Frame.walk(centre, Frame.north(centre), i * 1.5, _planet.radius)
		var lean: float = 1.0 - _planet.surface_normal(dir).dot(dir)
		if lean > steepest and _planet.water_radius(dir) == 0.0:
			steepest = lean
			best = dir
	return best


# A dry spot and a sea spot less than a pad apart, found by walking out from a tile's middle.
func _shore_spot(near_dir: Vector3) -> Array:
	var centre := _tile_centre(near_dir)
	for i in 2000:
		var heading := i * 2.399
		var dir := _ahead(centre, heading, 0.9 * sqrt(i))
		var ahead := _ahead(dir, heading, PAD * 0.6)
		if _is_dry(dir) and _is_sunk(ahead):
			return [dir, ahead]
	check.ok(false, "no shore found near the test site")
	return [centre, centre]


func _ahead(from: Vector3, heading: float, metres: float) -> Vector3:
	return Frame.walk(from, Frame.basis(from, heading) * Vector3.FORWARD, metres, _planet.radius)


func _is_dry(dir: Vector3) -> bool:
	var ground: float = _planet.surface_radius(dir)
	return _planet.water_radius(dir) == 0.0 and ground > _planet.sea_radius + SHORE_MARGIN


func _is_sunk(dir: Vector3) -> bool:
	var seabed: float = _planet.base_surface_radius(dir)
	return seabed < _planet.sea_radius - SHORE_MARGIN and _planet.water_radius(dir) > 0.0


# A flat-authored test scene: a plaza, a hall on it and a marker at its edge.
func _house() -> Node3D:
	var house := Node3D.new()
	house.name = "House"
	var plaza := MeshInstance3D.new()
	plaza.name = "Plaza"
	plaza.mesh = PlaneMesh.new()
	plaza.mesh.size = Vector2(40, 30)
	house.add_child(plaza)
	var hall := MeshInstance3D.new()
	hall.name = "Hall"
	hall.mesh = BoxMesh.new()
	hall.mesh.size = Vector3(12, 6, 8)
	hall.position = Vector3(0, 3, 0)
	house.add_child(hall)
	var door := Marker3D.new()
	door.name = "Door"
	door.position = Vector3(18, 0, 0)
	house.add_child(door)
	return house
