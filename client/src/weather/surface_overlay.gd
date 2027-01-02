# Lays one shared overlay of snow and rainwater over what stands on the planet near the viewer.
extends Node3D

const Quality := preload("res://src/sky/quality.gd")
const Place := preload("res://src/sky/place.gd")
const WebFrame := preload("res://src/sky/web_frame.gd")
const FULL := preload("res://src/weather/surface_overlay.gdshader")
const LITE := preload("res://src/weather/surface_overlay_lite.gdshader")
const RoofMap := preload("res://src/weather/roof_map.gd")
const Lamps := preload("res://src/planet/lamps.gd")
const TownOverlay := preload("res://src/weather/town_overlay.gd")
const PLACEMENTS := "Placements"
const DISTRICTS := "Districts"
# A placed scene or any node in it with this metadata set to false gets no weather.
const META_EXPOSED := &"weather"
# How far from the viewer surfaces are dressed, in metres, for each quality tier.
const REACH := {Quality.LOW: 60.0, Quality.MEDIUM: 120.0, Quality.HIGH: 200.0}
const WORTH_SHOWING := 0.01
const SURFACES_PER_FRAME := 128
const RING_TIME_WRAP := 4096.0
# A surface counts as indoors when every one of these points on its top has a roof above it.
const ROOF_PROBES := [Vector2(0.5, 0.5), Vector2(0.2, 0.2), Vector2(0.8, 0.2), Vector2(0.2, 0.8),
	Vector2(0.8, 0.8)]
const ROOF_REACH := 60.0
const PROBE_LIFT := 0.3

var roofs := RoofMap.new()
# The physics layers of what counts as a roof.
var world_layers := 1: set = _set_world_layers
# The Environment whose fog lies over the scene; null means the one the scene's world has.
var environment: Environment

var _material := ShaderMaterial.new()
var _placements: Node
var _town := TownOverlay.new(_material)
var _surfaces: Array[GeometryInstance3D] = []
var _dressed := {}
var _indoors := {}
var _is_stale := true
var _cursor := 0
var _is_showing := false
var _placed := Transform3D.IDENTITY
var _unit := 1.0


func _ready() -> void:
	WebFrame.tell(_material)
	Lamps.tell(_material)
	roofs.setup(_material)
	add_child(roofs)


# The planet node; the things placed on it are the children of its Placements node, and the
# pieces its Districts node streams in.
func set_ground(planet: Node3D) -> void:
	var districts := planet.get_node_or_null(DISTRICTS)
	if districts != null:
		districts.piece_placed.connect(_add_piece)
		for piece: Node3D in districts.placed():
			_add_piece(piece)
	_placements = planet.get_node_or_null(PLACEMENTS)
	if _placements == null:
		return
	_placements.child_entered_tree.connect(_mark_stale.unbind(1))
	_placements.child_exiting_tree.connect(_mark_stale.unbind(1))
	if _placements.has_signal("settled"):
		_placements.settled.connect(_mark_stale)


# wx is the weather where the viewer stands, with wetness and snow_cover.
func update(eye: Vector3, clock: float, wx: Dictionary, tier: int) -> void:
	_material.shader = Lamps.lit(LITE if tier == Quality.LOW else FULL)
	var was_showing := _is_showing
	# Dry clear weather dresses nothing, so it costs nothing.
	_is_showing = maxf(maxf(wx.snow_cover, wx.wetness), wx.rain) > WORTH_SHOWING
	if not _is_showing:
		if was_showing:
			_undress_all()
			_town.undress_all()
		return
	_material.set_shader_parameter("snow_cover", wx.snow_cover)
	_material.set_shader_parameter("wetness", wx.wetness)
	_material.set_shader_parameter("rain", wx.rain)
	_material.set_shader_parameter("ring_time", fposmod(clock, RING_TIME_WRAP))
	_follow_place()
	_match_fog()
	roofs.update(eye)
	# What is placed is measured against the viewer in the scene's space.
	var scene_eye := _placed * eye
	_town.update(scene_eye, REACH[tier])
	if _placements == null:
		return
	if _is_stale and _is_settled():
		_collect()
	_dress_some(scene_eye, REACH[tier] * _unit)


# Takes up where the planet now sits in the scene.
func _follow_place() -> void:
	var placed := Place.frame(self)
	if placed == _placed:
		return
	_placed = placed
	_unit = Place.unit(placed)
	Place.tell(_material, placed)


func _set_world_layers(layers: int) -> void:
	world_layers = layers
	roofs.world_layers = layers
	roofs.mark_stale()


func _match_fog() -> void:
	var air := environment if environment != null else get_world_3d().environment
	var is_foggy := air != null and air.fog_enabled
	_material.set_shader_parameter("haze", air.fog_density if is_foggy else 0.0)
	if is_foggy:
		var color := air.fog_light_color.srgb_to_linear() * air.fog_light_energy
		_material.set_shader_parameter("haze_color", Vector3(color.r, color.g, color.b))


func _add_piece(piece: Node3D) -> void:
	_town.add(piece)
	roofs.mark_stale()


func _mark_stale() -> void:
	_is_stale = true
	roofs.mark_stale()


func _is_settled() -> bool:
	return not _placements.has_method("is_settled") or _placements.is_settled()


# Lists every mesh under the placed scenes that weather may lie on.
func _collect() -> void:
	_is_stale = false
	_surfaces.clear()
	_indoors.clear()
	_cursor = 0
	for placed in _placements.get_children():
		_collect_under(placed)
	var listed := {}
	for surface in _surfaces:
		listed[surface] = true
	for surface: Variant in _dressed.keys():
		if not is_instance_valid(surface) or not listed.has(surface):
			_undress(surface)


func _collect_under(node: Node) -> void:
	if not node.get_meta(META_EXPOSED, true):
		return
	var is_surface := node is MeshInstance3D or node is MultiMeshInstance3D or node is CSGShape3D
	if is_surface and (node.material_overlay == null or node.material_overlay == _material):
		_surfaces.append(node)
	for child in node.get_children():
		_collect_under(child)


# Looks at the next few surfaces: those within reach and under open sky wear the overlay. The
# viewer and the reach are in the scene's space and units.
func _dress_some(eye: Vector3, reach: float) -> void:
	for i in mini(SURFACES_PER_FRAME, _surfaces.size()):
		_cursor = (_cursor + 1) % _surfaces.size()
		var surface := _surfaces[_cursor]
		if not is_instance_valid(surface) or not surface.is_inside_tree():
			continue
		var near := _nearest_point(surface, eye).distance_to(eye) < reach
		if near and not _is_indoors(surface):
			surface.material_overlay = _material
			_dressed[surface] = true
		elif _dressed.has(surface):
			_undress(surface)


func _nearest_point(surface: GeometryInstance3D, eye: Vector3) -> Vector3:
	var box := surface.get_aabb()
	var local := surface.global_transform.affine_inverse() * eye
	return surface.global_transform * local.clamp(box.position, box.end)


# True when a roof stands over the whole top of a surface. Worked out once per surface.
func _is_indoors(surface: GeometryInstance3D) -> bool:
	if _indoors.has(surface):
		return _indoors[surface]
	var box := surface.get_aabb()
	var space := get_world_3d().direct_space_state
	var covered := true
	for probe: Vector2 in ROOF_PROBES:
		var top := box.position + Vector3(box.size.x * probe.x, box.size.y, box.size.z * probe.y)
		var from: Vector3 = surface.global_transform * top
		var up := (from - _placed.origin).normalized()
		var ray := PhysicsRayQueryParameters3D.create(
			from + up * (PROBE_LIFT * _unit), from + up * (ROOF_REACH * _unit), world_layers)
		if space.intersect_ray(ray).is_empty():
			covered = false
			break
	_indoors[surface] = covered
	return covered


func _undress(surface: Variant) -> void:
	_dressed.erase(surface)
	if is_instance_valid(surface) and surface.material_overlay == _material:
		surface.material_overlay = null


func _undress_all() -> void:
	for surface: Variant in _dressed.keys():
		_undress(surface)
