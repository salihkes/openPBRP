# The height of the highest solid thing over each spot around the viewer, for the weather shaders.
extends Node3D

const Frame := preload("res://src/planet/surface_frame.gd")
const CELLS := 80
# Metres across the map, and how far the viewer may walk before it is drawn again.
const SPAN := 60.0
const REDRAW_DISTANCE := 8.0
const ABOVE := 80.0
const BELOW := 40.0
const NOTHING := -10000.0
const WORLD_LAYER := 1

# The last whole map as the shader parameters of roof_map.gdshaderinc, empty until there is one.
var parameters := {}

var _material: ShaderMaterial
var _origin := Vector3.INF
var _east := Vector3.RIGHT
var _north := Vector3.BACK
var _up := Vector3.UP
var _heights := PackedFloat32Array()
var _row := CELLS
var _is_stale := true


# The material whose shader reads the map.
func setup(material: ShaderMaterial) -> void:
	_material = material
	_heights.resize(CELLS * CELLS)


# Call when something solid has come or gone.
func mark_stale() -> void:
	_is_stale = true


func is_drawn() -> bool:
	return not _is_stale and _row == CELLS


# True when the last whole map holds everything within some metres of a point.
func covers(point: Vector3, reach: float) -> bool:
	if parameters.is_empty():
		return false
	return point.distance_to(parameters.roof_origin) + reach < SPAN * 0.5


# Metres from the height the map was drawn at up to the highest solid over the viewer's spot.
func roof_height() -> float:
	return _heights[(CELLS / 2) * CELLS + CELLS / 2]


# Draws one row a frame; the shader keeps the last whole map until the next one is whole.
func update(eye: Vector3) -> void:
	if _row == CELLS:
		if not _is_stale and eye.distance_to(_origin) < REDRAW_DISTANCE:
			return
		_begin(eye)
	_draw_row()
	_row += 1
	if _row == CELLS:
		_publish()


func _begin(eye: Vector3) -> void:
	_is_stale = false
	_row = 0
	_origin = eye
	_up = eye.normalized()
	_east = Frame.east(_up)
	_north = _up.cross(_east)


func _draw_row() -> void:
	var space := get_world_3d().direct_space_state
	var cell := SPAN / CELLS
	var start := _origin + _north * ((_row + 0.5) * cell - SPAN * 0.5)
	for column in CELLS:
		var at := start + _east * ((column + 0.5) * cell - SPAN * 0.5)
		var ray := PhysicsRayQueryParameters3D.create(
			at + _up * ABOVE, at - _up * BELOW, WORLD_LAYER)
		var hit := space.intersect_ray(ray)
		var height: float = NOTHING if hit.is_empty() else (hit.position - _origin).dot(_up)
		_heights[_row * CELLS + column] = height


func _publish() -> void:
	var bytes := _heights.to_byte_array()
	var image := Image.create_from_data(CELLS, CELLS, false, Image.FORMAT_RF, bytes)
	parameters = {
		"roofs": ImageTexture.create_from_image(image), "roof_origin": _origin,
		"roof_east": _east, "roof_north": _north, "roof_up": _up, "roof_span": SPAN,
	}
	for parameter: String in parameters:
		_material.set_shader_parameter(parameter, parameters[parameter])
