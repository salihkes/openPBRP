# Checks weather acting on the world: the overlay on placed things, shelter and lightning.
extends SceneTree

const Planet := preload("res://tests/water/stand_in_planet.gd")
const Town := preload("res://tests/weather/stand_in_town.gd")
const Weather := preload("res://src/weather/weather.gd")
const Scripted := preload("res://tests/weather/scripted_weather.gd")
const Rig := preload("res://tests/sky/rig.gd")
const Checks := preload("res://tests/support/checks.gd")
const CLOCK := 1798243200.0
const MINUTE := 60.0
const RoofMap := preload("res://src/weather/roof_map.gd")
const EXPECTED_CHECKS := 30
const STORM_WAIT_FRAMES := 3000
const STORM_CLOCK_STEP := 0.05
const CATCH_UP_FRAMES := 40
const SHELTER_WAIT_FRAMES := 400
const OPEN_GROUND := Vector2(0.0, 9.0)
const UNDER_SHED := Vector2(0.0, 0.0)

var _check := Checks.new()
var _planet := Planet.new()
var _town := Town.new()
var _districts := StandInDistricts.new()
var _weather := Weather.new()
var _viewer := Node3D.new()
var _clock := CLOCK


# Streams pieces as the planet's Districts node does.
class StandInDistricts:
	extends Node3D

	signal piece_placed(piece: Node3D)

	func placed() -> Array[Node3D]:
		var pieces: Array[Node3D] = []
		pieces.assign(get_children())
		return pieces

	# A mesh of one opaque and one glass surface, as the baker makes them.
	func place(at: Vector3, is_room: bool) -> MeshInstance3D:
		var mesh := ArrayMesh.new()
		var opaque := BaseMaterial3D.TRANSPARENCY_DISABLED
		for transparency in [opaque, BaseMaterial3D.TRANSPARENCY_ALPHA]:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
			var material := StandardMaterial3D.new()
			material.transparency = transparency
			mesh.surface_set_material(mesh.get_surface_count() - 1, material)
		var piece := Node3D.new()
		var shown := MeshInstance3D.new()
		shown.mesh = mesh
		piece.add_child(shown)
		if is_room:
			piece.set_meta(&"weather", false)
		add_child(piece)
		piece.global_position = at
		piece_placed.emit(piece)
		return shown


func _initialize() -> void:
	_planet.focus = Vector3(0.42, 0.62, 0.66).normalized()
	_town.build(_planet, _planet.focus)
	_districts.name = "Districts"
	_planet.add_child(_districts)
	root.add_child(_planet)
	root.add_child(_weather)
	root.add_child(_viewer)
	_run.call_deferred()


func _run() -> void:
	_weather.forced_quality = 1
	_weather.setup(7, _planet.radius)
	_weather.set_ground(_planet)
	_weather.set_viewer(_viewer)
	_weather.sun_direction = _planet.focus
	_weather.use_field(_snow_then_sun_then_rain())
	_stand(OPEN_GROUND)
	await _test_overlay()
	await _test_streamed_pieces()
	await _test_shelter()
	await _test_roof_map()
	await _test_lightning()
	_check.finish(self, "surfaces", EXPECTED_CHECKS)


func _snow_then_sun_then_rain() -> Scripted:
	var scripted := Scripted.new()
	scripted.add(CLOCK, Vector4(0.0, 0.0, 12.0, 0.1))
	scripted.add(CLOCK + 6.0 * MINUTE, Vector4(0.0, 0.8, -5.0, 0.9))
	scripted.add(CLOCK + 30.0 * MINUTE, Vector4(0.0, 0.0, 11.0, 0.0))
	scripted.add(CLOCK + 34.0 * MINUTE, Vector4(0.8, 0.0, 11.0, 0.9))
	scripted.add(CLOCK + 60.0 * MINUTE, Vector4(0.8, 0.0, 11.0, 0.9), {"thunder": 1.0})
	return scripted


func _stand(at: Vector2) -> void:
	var up := Rig.offset(_planet.focus, _planet.radius, at)
	_viewer.global_position = up * (_planet.surface_radius(up) + 1.0)


# Lets the weather run at a moment of the clock until the ground's history has caught up.
func _at(clock: float) -> void:
	_clock = clock
	_weather.settle_ground()
	await _frames(CATCH_UP_FRAMES)


func _frames(count: int, is_done := Callable()) -> void:
	for i in count:
		if is_done.is_valid() and is_done.call():
			return
		_weather.advance(_clock)
		await physics_frame
		await process_frame


func _is_rain_falling() -> bool:
	return (_weather.find_child("Rain", true, false) as Node3D).visible


func _test_overlay() -> void:
	var meshes := _town.meshes().size()
	await _at(CLOCK - MINUTE)
	var wx: Dictionary = _weather.here
	_check.ok(wx.snow_cover == 0.0 and wx.wetness < 0.01, "dry ground before the snow")
	_check.same(_town.dressed_count(), 0, "dry weather puts no overlay on anything")
	await _at(CLOCK + 5.0 * MINUTE)
	wx = _weather.here
	_check.ok(wx.snow_cover > 0.8, "snow lies after five minutes (%.2f)" % wx.snow_cover)
	_check.ok(wx.snow > 0.7, "snow is still the rate falling")
	_check.same(_town.dressed_count(), meshes - 1, "every placed mesh under open sky is dressed")
	_check.ok(_town.shed_floor.material_overlay == null, "the floor under the shed stays bare")
	await _test_late_arrivals()
	await _at(CLOCK + 7.0 * MINUTE)
	wx = _weather.here
	_check.ok(wx.snow == 0.0 and wx.snow_cover > 0.5, "the snow outlasts the snowfall")
	await _at(CLOCK + 29.0 * MINUTE)
	_check.same(_weather.here.snow_cover, 0.0, "it has melted in the warm sun")
	_check.same(_town.dressed_count(), 0, "the overlay comes off once all is dry")
	await _at(CLOCK + 33.0 * MINUTE)
	var is_dressed := _town.dressed_count() > 0
	_check.ok(_weather.here.wetness > 0.8 and is_dressed, "rain wets the buildings")


func _test_late_arrivals() -> void:
	var late := _placed_later()
	var kept := _placed_later()
	kept.set_meta(&"weather", false)
	await _at(CLOCK + 5.5 * MINUTE)
	_check.ok(late.material_overlay != null, "a thing placed later is dressed too")
	_check.ok(kept.material_overlay == null, "a thing marked as out of the weather is left alone")


func _test_streamed_pieces() -> void:
	var here := _viewer.global_position
	var outside := _districts.place(here + here.normalized() * 30.0, false)
	var room := _districts.place(here + here.normalized() * 34.0, true)
	var far := _districts.place(-here, false)
	await _at(CLOCK + 5.0 * MINUTE)
	var worn := outside.get_surface_override_material(0)
	_check.ok(worn != null and worn.next_pass != null, "a streamed piece wears the overlay")
	_check.ok(outside.get_surface_override_material(1) == null, "but not on its glass")
	_check.ok(room.get_surface_override_material(0) == null, "a streamed room stays bare")
	_check.ok(far.get_surface_override_material(0) == null, "and so does a piece out of reach")
	await _at(CLOCK + 29.0 * MINUTE)
	_check.ok(outside.get_surface_override_material(0) == null, "it comes off once all is dry")


func _roof_map() -> RoofMap:
	return _weather.find_children("*", "", true, false).filter(
		func(node: Node) -> bool: return node is RoofMap)[0]


func _test_roof_map() -> void:
	var roofs := _roof_map()
	_clock = CLOCK + 5.0 * MINUTE
	_stand(UNDER_SHED)
	roofs.mark_stale()
	await _frames(SHELTER_WAIT_FRAMES, roofs.is_drawn)
	_check.ok(roofs.is_drawn(), "the map of roofs is drawn within a few seconds")
	_check.ok(roofs.roof_height() > 0.8, "the shed's roof is on it (%.1f m)" % roofs.roof_height())
	_stand(OPEN_GROUND)
	await _frames(SHELTER_WAIT_FRAMES, func() -> bool: return roofs.roof_height() < 0.8)
	_check.ok(roofs.roof_height() < 0.8, "and walking out from under it draws the map again")


func _test_rain_beyond_the_roof() -> void:
	var roofs := _roof_map()
	roofs.mark_stale()
	await _frames(SHELTER_WAIT_FRAMES, roofs.is_drawn)
	await _frames(1)
	var drops: MultiMeshInstance3D = _weather.find_child("Rain", true, false)
	_check.ok(_is_rain_falling(), "a viewer under a roof still sees the rain beyond it")
	var known: Variant = drops.material_override.get_shader_parameter("roofs")
	_check.ok(known == roofs.parameters.roofs, "and the drops know where the roof is")
	roofs.parameters = {}
	await _frames(1)
	_check.ok(not _is_rain_falling(), "without a map no rain falls around a sheltered viewer")
	roofs.mark_stale()


func _placed_later() -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.position = _viewer.global_position + _viewer.global_position.normalized() * 30.0
	_town.add_child(mesh)
	_town.settled.emit()
	return mesh


func _test_shelter() -> void:
	_stand(OPEN_GROUND)
	await _at(CLOCK + 33.0 * MINUTE)
	_check.ok(_weather.shelter < 0.05, "open sky gives no shelter (%.2f)" % _weather.shelter)
	_check.ok(_is_rain_falling(), "rain falls around a viewer in the open")
	_stand(UNDER_SHED)
	await _frames(SHELTER_WAIT_FRAMES, func() -> bool: return _weather.shelter > 0.98)
	_check.ok(_weather.shelter > 0.98, "the shed roof shelters (%.2f)" % _weather.shelter)
	await _test_rain_beyond_the_roof()
	_stand(OPEN_GROUND)
	await _frames(SHELTER_WAIT_FRAMES, func() -> bool: return _weather.shelter < 0.02)
	_check.ok(_weather.shelter < 0.02 and _is_rain_falling(), "the rain returns outside")


# Runs the clock on through a thunderstorm until the first stroke lights the clouds.
func _test_lightning() -> void:
	_stand(OPEN_GROUND)
	_clock = CLOCK + 35.0 * MINUTE
	for i in STORM_WAIT_FRAMES:
		if _weather.flash.w > 0.0:
			break
		_clock += STORM_CLOCK_STEP
		_weather.advance(_clock)
		await process_frame
	var bolt: MeshInstance3D = _weather.find_child("Bolt", true, false)
	var height := Vector3(_weather.flash.x, _weather.flash.y, _weather.flash.z).length()
	_check.ok(_weather.flash.w > 0.0, "lightning strikes in a thunderstorm")
	_check.ok(height > 1.2 and height < 1.4, "it lights the cloud deck (%.2f radii out)" % height)
	_check.ok(bolt.visible and bolt.mesh.get_faces().size() > 300, "and draws a forked bolt")
