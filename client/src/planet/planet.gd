# The root of a planet scene: streamed ground, water surfaces and the answers other modules ask for.
@tool
extends Node3D

# Emitted each time there is again enough ground loaded to stand on at the viewer.
signal surface_ready
signal water_surface_added(surface: MeshInstance3D)
# Emitted with each value given to the ground shader, for whatever else a map grows on it.
signal terrain_parameter_changed(parameter: StringName, value: Variant)

const Frame := preload("res://src/planet/surface_frame.gd")
const PlanetSpace := preload("res://src/core/planet_space.gd")
const Tiles := preload("res://src/planet/tiles.gd")
const Terrain := preload("res://src/planet/terrain.gd")
const Water := preload("res://src/planet/water.gd")
const Volumes := preload("res://src/planet/volumes.gd")
const TILE_INDEX := "tiles.json"
const WATER_LISTING := "water.json"
const SPAWN := "Spawn"
const NORMAL_STEP := 0.5
# Whoever is this far above the ground stands on something else.
const OFF_THE_GROUND := 30.0
const EDITOR := "EditorInterface"

@export var radius := 637.494: set = _set_radius
# Metres of ground that the atlas's reference height (9000 m on Earth) stands for.
@export var relief := 16.0: set = _set_relief
# Scales how far fine ground reaches: lower it on weak devices and in VR.
@export_range(0.25, 2.0, 0.05) var detail := 1.0: set = _set_detail
# For maps with mountains: finer distant shapes, ground that casts shadows, and air that ends at
# the slopes instead of at sea level.
@export var tall_peaks := false
# Colours the seas by region: warm, polar, temperate and tropical.
@export var regional_seas := false
# For maps with tunnels: the ground opens where a streamed piece of rock takes its place.
@export var has_volumes := false
# Folder of tiles.json and water.json; empty means the folder of this planet's scene.
@export_dir var data_folder := ""

var sea_radius: float:
	get:
		return radius

var _tiles: Tiles
var _terrain: Terrain
var _water: Water
var _volumes: Volumes
var _viewer := Vector3.ZERO
var _is_open := false
var _is_ready := false
var _solid_checks: Array[Callable] = []


func _ready() -> void:
	_tiles = _add(Tiles.new(), "Tiles")
	_water = _add(Water.new(), "Water")
	_terrain = _add(Terrain.new(), "Terrain")
	_volumes = _add(Volumes.new(), "Volumes")
	_volumes.opened.connect(_on_volume_opened)
	_water.surface_added.connect(water_surface_added.emit)
	var folder := data_folder if data_folder != "" else scene_file_path.get_base_dir()
	_is_open = _tiles.open(folder.path_join(TILE_INDEX))
	_is_open = _is_open and _water.open(folder.path_join(WATER_LISTING))
	if not _is_open:
		push_error("planet data not found in '%s'; run tools/bake/earth_tiles.py" % folder)
		return
	_tiles.water = _water
	_terrain.tiles = _tiles
	_terrain.tall_peaks = tall_peaks
	_terrain.has_volumes = has_volumes
	_terrain.load_ground(folder)
	_rescale()
	_viewer = spawn_transform().origin
	PlanetSpace.fit_lights(self, self)


func _process(_delta: float) -> void:
	if not _is_open:
		return
	if Engine.is_editor_hint():
		_viewer = _editor_eye()
	_terrain.update(_viewer)
	var is_ready := is_surface_ready()
	if is_ready and not _is_ready:
		surface_ready.emit()
	_is_ready = is_ready


# Distance from the centre to the ground along a unit direction, with relief and building pads.
func surface_radius(direction: Vector3) -> float:
	return floor_radius(direction, INF)


# The same for someone at a height, who may be in a passage below the outermost ground.
func floor_radius(direction: Vector3, height: float) -> float:
	var rock := _volumes.floor_below(direction, height)
	if rock < INF:
		return rock
	return radius + _tiles.height(direction) if _is_open else radius


# Distance from the centre to the rock over someone at a height, or INF under open sky.
func ceiling_radius(direction: Vector3, height: float) -> float:
	return _volumes.ceiling_above(direction, height)


# True where rock with passages stands in for the ground's tiles.
func has_volume_at(direction: Vector3) -> bool:
	return _volumes.holds(direction)


# Takes in a placed piece of rock; it replaces the tiles there once it can be stood on.
func add_volume(volume: Node3D) -> void:
	_terrain.paint(volume)
	_volumes.add(volume)


# The same before any building pad flattened it.
func base_surface_radius(direction: Vector3) -> float:
	return radius + _tiles.source_height(direction) if _is_open else radius


# Distance from the centre to the sea or lake surface there, or 0.0 where no water stands.
func water_radius(direction: Vector3) -> float:
	return _water.surface_radius(direction, surface_radius(direction)) if _is_open else 0.0


func surface_point(direction: Vector3) -> Vector3:
	return direction * surface_radius(direction)


func surface_normal(direction: Vector3) -> Vector3:
	var step := NORMAL_STEP / radius
	var east := Frame.east(direction) * step
	var north := Frame.north(direction) * step
	var across := _span(direction, east)
	var along := _span(direction, north)
	return across.cross(along).normalized()


# Call every frame with the camera's position: it steers level of detail and tile streaming.
func set_viewer(position: Vector3) -> void:
	_viewer = position


# The position last given to set_viewer.
func viewer() -> Vector3:
	return _viewer


# Where a new arrival stands: the Spawn marker's spot, on the ground and upright.
func spawn_transform() -> Transform3D:
	var spawn := get_node_or_null(SPAWN) as Node3D
	if spawn == null or spawn.position.is_zero_approx():
		return Transform3D(Frame.basis(Vector3.BACK, 0.0), surface_point(Vector3.BACK))
	var direction := spawn.position.normalized()
	return Transform3D(Frame.upright(direction, spawn.basis), surface_point(direction))


func is_surface_ready() -> bool:
	if not _is_open or not _water.is_built():
		return false
	if not (_tiles.is_base_loaded() and _volumes.is_settled()):
		return false
	if not (_terrain.is_sharp_at_viewer() or _is_off_the_ground()):
		return false
	return _solid_checks.all(func(check: Callable) -> bool: return check.call(_viewer))


# For a child that adds things to stand on: the surface is not ready while the check, given the
# viewer's position, says they are not yet in place there.
func wait_for_solid(check: Callable) -> void:
	_solid_checks.append(check)


# True when the finest ground there is has arrived at a direction.
func has_detail_at(direction: Vector3) -> bool:
	return _is_open and _tiles.is_finest_at(direction)


# Reads the finest ground at a direction straight from this machine's disk; editor and tests only.
func load_detail_at(direction: Vector3) -> bool:
	if not _is_open or not _tiles.load_now(_tiles.finest_key(direction)):
		return false
	# A sample on a tile edge can slide into any of four tiles when rounded to
	# a grid node. Load the other side for local sampling, including the poles.
	var basis := Frame.basis(direction, 0.0)
	var step := (PI * 0.5) / float(_tiles.tile_size << (_tiles.levels - 1))
	for i in 4:
		var x := 1.0 if i & 1 else -1.0
		var z := 1.0 if i & 2 else -1.0
		var near := (direction + step * (x * basis.x + z * basis.z)).normalized()
		if not _tiles.load_now(_tiles.finest_key(near)):
			return false
	return true


# Replaces every building pad; over the next frames the ground is flattened again where they
# were and now are.
func set_pads(pads: Array[Dictionary]) -> void:
	if _is_open:
		_tiles.set_pads(pads)


# True once the ground carries the pads last given to set_pads.
func are_pads_written() -> bool:
	return _is_open and _tiles.are_pads_written()


# Sets a value of the ground shader: local_rain, ground_wetness, ground_snow (each 0 to 1),
# ground_quality (0 to 2), detail_strength.
func set_terrain_parameter(parameter: StringName, value: Variant) -> void:
	if _is_open:
		_terrain.set_parameter(parameter, value)
		terrain_parameter_changed.emit(parameter, value)


func _is_off_the_ground() -> bool:
	return _viewer.length() - surface_radius(_viewer.normalized()) > OFF_THE_GROUND


func _on_volume_opened(_volume: Node3D) -> void:
	_terrain.open_zones(_volumes.zones)


# From the ground a step behind a direction to the ground a step ahead of it.
func _span(direction: Vector3, step: Vector3) -> Vector3:
	var ahead := surface_point((direction + step).normalized())
	return ahead - surface_point((direction - step).normalized())


func _add(node: Node, title: String) -> Node:
	node.name = title
	add_child(node, false, Node.INTERNAL_MODE_BACK)
	return node


func _set_radius(value: float) -> void:
	radius = maxf(value, 1.0)
	_rescale()


func _set_relief(value: float) -> void:
	relief = value
	_rescale()


func _set_detail(value: float) -> void:
	detail = value
	if _terrain != null:
		_terrain.detail = value


func _rescale() -> void:
	if not _is_open:
		return
	_tiles.radius = radius
	_tiles.set_relief(relief)
	_tiles.set_pads(_tiles.pads())
	_water.radius = radius
	_water.scale_metres = _tiles.scale_metres
	_water.build()
	_terrain.radius = radius
	_terrain.detail = detail
	_terrain.reset()
	var layout := Vector2(_tiles.border + 0.5, _tiles.tile_size) / _tiles.side
	var shared := {
		"radius": radius, "relief": relief, "height_gain": _tiles.gain, "height_bias": _tiles.bias,
		"tile_layout": layout, "texel": 1.0 / _tiles.side,
	}
	for parameter: String in shared:
		_terrain.set_parameter(parameter, shared[parameter])


func _editor_eye() -> Vector3:
	var camera: Camera3D = Engine.get_singleton(EDITOR).get_editor_viewport_3d(0).get_camera_3d()
	return camera.global_position if camera != null else _viewer
