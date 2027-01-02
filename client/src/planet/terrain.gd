# Draws the planet's ground as a quadtree of patches lifted on the GPU from height tiles.
@tool
extends Node3D

const Cube := preload("res://src/planet/cube_sphere.gd")
const Tiles := preload("res://src/planet/tiles.gd")
const Volumes := preload("res://src/planet/volumes.gd")
const Lamps := preload("res://src/planet/lamps.gd")
const SHADER := preload("res://src/planet/terrain.gdshader")
const SHADER_WITH_VOLUMES := preload("res://src/planet/terrain_with_volumes.gdshader")
const VOLUME_SHADER := preload("res://src/planet/volume.gdshader")
const GRID := 32
# The quadtree reaches this level at least, and further until a patch is this fine.
const SHALLOWEST := 6
const FINEST_PATCH := 16.0
# A patch splits when the viewer is nearer than this many of its own widths: sooner while its
# children bring sharper tiles, later once they only add vertices.
const SPLIT_FOR_TILES := 3.0
const SPLIT_FOR_SHAPE := 1.5
const SPLIT_FOR_PEAKS := 2.35
const SKIRT_SHARE := 0.06
const CAP_SHARE := 0.8
const OCCLUDER_DEPTH := 1.0
const EYE_ROOM := 2.0
const GRAIN_SIZE := 64
# Shader parameter -> the layered ground texture in the planet's data folder that fills it.
const GROUND_MAPS := {
	"ground_maps": "ground/colours.png",
	"ground_bumps": "ground/bumps.png",
}
# Optional: where each kind of country lies, for maps with regional ground.
const HABITAT := "nature/habitat.png"
const LEVEL_PRIORITY := 100000.0
# The quadtree is cut again once the viewer has moved this far, or this share of its height.
const RECUT_METRES := 0.5
const RECUT_HEIGHT_SHARE := 0.02

var radius := 1.0
var detail := 1.0:
	set(value):
		detail = value
		_is_stale = true
# Finer distant shapes, and ground that casts shadows; set before the first update.
var tall_peaks := false
# Ground that opens where volumes take its place; set before the first update.
var has_volumes := false
var tiles: Tiles:
	set(value):
		tiles = value
		tiles.changed.connect(func() -> void: _is_stale = true)

var _mesh: ArrayMesh
var _grain: ImageTexture
var _patches := {}
# Patch key -> key of the tile it is drawing.
var _shown := {}
var _spare: Array[MeshInstance3D] = []
var _shared := {}
var _rock: ShaderMaterial
var _known := {}
var _kept := {}
var _wanted := {}
var _missing: Array = []
var _is_stale := true
var _deepest := SHALLOWEST
var _viewer := Vector3.INF
var _viewer_up := Vector3.UP


class Spot:
	var up: Vector3
	var low: float
	var high: float


func _ready() -> void:
	_mesh = _grid_mesh()
	_grain = _grain_texture()


# Loads the close-range ground textures from the planet's data folder.
func load_ground(folder: String) -> void:
	var habitat := folder.path_join(HABITAT)
	if ResourceLoader.exists(habitat):
		set_parameter(&"regions", load(habitat))
	for parameter: String in GROUND_MAPS:
		set_parameter(parameter, load(folder.path_join(GROUND_MAPS[parameter])))


# Sets a shader value on every patch, present and future.
func set_parameter(parameter: StringName, value: Variant) -> void:
	_shared[parameter] = value
	if _rock != null:
		_rock.set_shader_parameter(parameter, value)
	for patch: MeshInstance3D in _patches.values():
		patch.material_override.set_shader_parameter(parameter, value)
	for patch in _spare:
		patch.material_override.set_shader_parameter(parameter, value)


# Paints the rock of a volume like the ground beside it.
func paint(volume: Node3D) -> void:
	if _rock == null:
		_rock = _material(VOLUME_SHADER)
	for mesh: MeshInstance3D in volume.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = _rock


# Leaves out the tiles within these zones: directions, and cosines of angular radii.
func open_zones(zones: PackedVector4Array) -> void:
	var padded := zones.duplicate()
	padded.resize(Volumes.MOST)
	set_parameter(&"volume_zones", padded)
	set_parameter(&"volume_count", zones.size())


# Forgets what the index said about heights, after the relief changed.
func reset() -> void:
	_known.clear()
	_is_stale = true
	for patch_key: int in _patches.keys():
		_retire(patch_key)


# Follows the viewer: re-cuts the quadtree when it has moved or tiles have arrived, and keeps
# asking for the tiles still missing.
func update(viewer: Vector3) -> void:
	var slack := maxf(RECUT_METRES, (viewer.length() - radius) * RECUT_HEIGHT_SHARE)
	if _is_stale or viewer.distance_to(_viewer) > slack:
		_recut(viewer)
	tiles.request(_missing)


func _recut(viewer: Vector3) -> void:
	_is_stale = false
	_deepest = maxi(SHALLOWEST, Cube.level_for(radius, FINEST_PATCH))
	_viewer = viewer
	_viewer_up = viewer.normalized() if viewer.length_squared() > 0.0 else Vector3.UP
	_kept.clear()
	_wanted.clear()
	for face in Cube.FACE_COUNT:
		_visit(face, 0, 0, 0)
	for patch_key: int in _patches.keys():
		if not _kept.has(patch_key):
			_retire(patch_key)
	_missing = _wanted.keys()
	_missing.sort_custom(func(a: int, b: int) -> bool: return _wanted[a] < _wanted[b])


func patch_count() -> int:
	return _patches.size()


# True once the patch under the viewer shows the finest tile it will ever ask for.
func is_sharp_at_viewer() -> bool:
	var at := Cube.locate(_viewer_up)
	for level in range(_deepest, -1, -1):
		var across := 1 << level
		var x := mini(int(at.x * across), across - 1)
		var y := mini(int(at.y * across), across - 1)
		if _kept.has(Tiles.key(int(at.z), level, x, y)):
			var shift := maxi(level - (tiles.levels - 1), 0)
			return tiles.has(Tiles.key(int(at.z), level - shift, x >> shift, y >> shift))
	return false


func _visit(face: int, level: int, x: int, y: int) -> void:
	var patch_key := Tiles.key(face, level, x, y)
	var spot := _spot(patch_key, face, level, x, y)
	var width := radius * PI * 0.5 / (1 << level)
	if _is_past_horizon(spot, width):
		return
	var distance := _viewer.distance_to(spot.up * (radius + (spot.low + spot.high) * 0.5))
	var shape_split := SPLIT_FOR_PEAKS if tall_peaks else SPLIT_FOR_SHAPE
	var split := SPLIT_FOR_TILES if level < tiles.levels - 1 else shape_split
	if level < _deepest and distance < split * detail * width:
		for child in 4:
			_visit(face, level + 1, x * 2 + child % 2, y * 2 + child / 2)
		return
	_kept[patch_key] = true
	_show(patch_key, face, level, x, y)
	_want(face, mini(level, tiles.levels - 1), x, y, level, distance)


func _spot(patch_key: int, face: int, level: int, x: int, y: int) -> Spot:
	var spot: Spot = _known.get(patch_key)
	if spot != null:
		return spot
	var across := float(1 << level)
	var limits := tiles.limits(face, level, x, y)
	spot = Spot.new()
	spot.up = Cube.direction(face, (x + 0.5) / across, (y + 0.5) / across)
	spot.low = limits.x
	spot.high = limits.y
	_known[patch_key] = spot
	return spot


# True when the bulge of the planet hides the whole patch from the viewer.
func _is_past_horizon(spot: Spot, width: float) -> bool:
	var occluder := radius - OCCLUDER_DEPTH
	var eye := maxf(_viewer.length(), occluder + EYE_ROOM)
	var top := maxf(radius + spot.high, occluder + EYE_ROOM)
	var reach := acos(occluder / eye) + acos(occluder / top)
	return _viewer_up.angle_to(spot.up) - CAP_SHARE * width / radius > reach


func _want(face: int, level: int, x: int, y: int, patch_level: int, distance: float) -> void:
	var shift := patch_level - level
	for at in range(level, 0, -1):
		var tile_key := Tiles.key(face, at, x >> (shift + level - at), y >> (shift + level - at))
		if tiles.has(tile_key):
			return
		var urgency := at * LEVEL_PRIORITY + distance
		_wanted[tile_key] = minf(_wanted.get(tile_key, INF), urgency)


func _show(patch_key: int, face: int, level: int, x: int, y: int) -> void:
	var tile := tiles.best(face, level, x, y)
	if tile == null:
		return
	var patch: MeshInstance3D = _patches.get(patch_key)
	if patch == null:
		patch = _new_patch(patch_key, face, level, x, y)
	if _shown.get(patch_key) == tile.key:
		return
	var zoom := float(1 << (level - tile.level))
	var corner := Vector2(x, y) - Vector2(tile.x, tile.y) * zoom
	var material: ShaderMaterial = patch.material_override
	material.set_shader_parameter("height_map", tile.height_texture)
	material.set_shader_parameter("colour_map", tile.colour_texture)
	var rect := Vector4(corner.x, corner.y, 1.0, 1.0) / zoom
	material.set_shader_parameter("tile_rect", rect)
	material.set_shader_parameter("tile_step", 1.0 / (tiles.tile_size << tile.level))
	material.set_shader_parameter("smoothing", 1.0 if GRID * zoom > tiles.tile_size else 0.0)
	_shown[patch_key] = tile.key


func _new_patch(patch_key: int, face: int, level: int, x: int, y: int) -> MeshInstance3D:
	var patch: MeshInstance3D = _spare.pop_back() if not _spare.is_empty() else _blank_patch()
	var across := float(1 << level)
	var width := radius * PI * 0.5 / across
	var material: ShaderMaterial = patch.material_override
	material.set_shader_parameter("face_axes", Cube.AXES[face])
	material.set_shader_parameter("patch_rect", Vector4(x, y, 1.0, 1.0) / across)
	material.set_shader_parameter("skirt", width * SKIRT_SHARE)
	patch.custom_aabb = _bounds(_spot(patch_key, face, level, x, y), face, level, x, y)
	patch.visible = true
	_patches[patch_key] = patch
	return patch


func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Lamps.lit(shader)
	Lamps.tell(material)
	material.set_shader_parameter("grain_map", _grain)
	for parameter: StringName in _shared:
		material.set_shader_parameter(parameter, _shared[parameter])
	return material


func _blank_patch() -> MeshInstance3D:
	var patch := MeshInstance3D.new()
	patch.mesh = _mesh
	patch.material_override = _material(SHADER_WITH_VOLUMES if has_volumes else SHADER)
	patch.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tall_peaks
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	add_child(patch, false, Node.INTERNAL_MODE_BACK)
	return patch


func _retire(patch_key: int) -> void:
	var patch: MeshInstance3D = _patches[patch_key]
	patch.visible = false
	_patches.erase(patch_key)
	_shown.erase(patch_key)
	_spare.append(patch)


# A box around everything the shader can make of this patch.
func _bounds(spot: Spot, face: int, level: int, x: int, y: int) -> AABB:
	var across := float(1 << level)
	var width := radius * PI * 0.5 / across
	var low := radius + spot.low - width * SKIRT_SHARE
	var box := AABB(spot.up * low, Vector3.ZERO)
	for corner in 9:
		var at := Vector2(x + corner % 3 * 0.5, y + corner / 3 * 0.5) / across
		var up := Cube.direction(face, at.x, at.y)
		box = box.expand(up * low).expand(up * (radius + spot.high))
	return box.grow(width * 0.1)


# A flat square of GRID cells from 0 to 1; a vertex with y = 1 is a skirt and hangs below its twin.
func _grid_mesh() -> ArrayMesh:
	var stride := GRID + 1
	var vertices := PackedVector3Array()
	for at in stride * stride:
		vertices.append(Vector3(float(at % stride) / GRID, 0.0, float(at / stride) / GRID))
	var indices := PackedInt32Array()
	for at in GRID * GRID:
		var corner := at / GRID * stride + at % GRID
		var far := corner + stride
		indices.append_array([corner, corner + 1, far + 1, corner, far + 1, far])
	_hang_skirt(vertices, indices)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _hang_skirt(vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var stride := GRID + 1
	var rim: Array[int] = []
	for i in GRID:
		rim.append(i)
	for i in GRID:
		rim.append(i * stride + GRID)
	for i in GRID:
		rim.append(GRID * stride + GRID - i)
	for i in GRID:
		rim.append((GRID - i) * stride)
	var first := vertices.size()
	for at in rim:
		vertices.append(vertices[at] + Vector3.UP)
	for i in rim.size():
		var next := (i + 1) % rim.size()
		indices.append_array([rim[i], first + i, rim[next], rim[next], first + i, first + next])
		indices.append_array([rim[i], rim[next], first + i, rim[next], first + next, first + i])


# Random bytes with mipmaps: filtered and layered in the shader they stand in for noise images.
func _grain_texture() -> ImageTexture:
	var random := RandomNumberGenerator.new()
	random.seed = GRAIN_SIZE
	var bytes := PackedByteArray()
	bytes.resize(GRAIN_SIZE * GRAIN_SIZE * 4)
	for i in bytes.size():
		bytes[i] = random.randi() & 255
	var image := Image.create_from_data(GRAIN_SIZE, GRAIN_SIZE, false, Image.FORMAT_RGBA8, bytes)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
