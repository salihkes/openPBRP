# The map's guides among the stars: distance rings, the galactic centre, the Kepler field.
extends RefCounted

const SpaceMath := preload("res://src/galaxy/space_math.gd")
const StarCatalog := preload("res://src/galaxy/star_catalog.gd")
const Model := preload("res://src/galaxy/map_model.gd")
const Lens := preload("res://src/galaxy/map_lens.gd")
const SceneAxes := preload("res://src/galaxy/scene_axes.gd")
const Units := preload("res://src/galaxy/map_units.gd")

const GUIDE_COLOR := Color(0.75, 0.82, 0.92, 0.3)
const FIELD_COLOR := Color(0.98, 0.78, 0.36, 0.55)
const GUIDE_WIDTH := 1.0
const FIELD_WIDTH := 1.5
const SPOKE_FADE := 0.5
const RING_STEPS := 72
const DISTANCE_RINGS_LY := [1.0, 10.0, 100.0, 1000.0]
# A distance ring shows while its radius is between these multiples of the view's span.
const RING_SMALLEST := 0.08
const RING_LARGEST := 4.0
# Length of the pointer to the galactic centre, in view half-heights.
const CENTRE_POINTER := 0.7
const FIELD_REACH_LY := 3000.0
const FIELD_SPOKES := 6

var _canvas: CanvasItem
var _model: Model
var _lens: Lens
var _label: Callable


# label is called with a text, a pixel, a clearance in pixels and a strength from 0 to 1.
func setup(canvas: CanvasItem, model: Model, lens: Lens, label: Callable) -> void:
	_canvas = canvas
	_model = model
	_lens = lens
	_label = label


func draw_distance_rings() -> void:
	var color := Color(GUIDE_COLOR, GUIDE_COLOR.a * _lens.galactic)
	_draw_centre_pointer(color)
	for light_years: float in DISTANCE_RINGS_LY:
		var radius := light_years * SpaceMath.LIGHT_YEAR_M
		if radius < RING_SMALLEST * _lens.span or radius > RING_LARGEST * _lens.span:
			continue
		var ring := _galactic_circle(radius)
		_lens.stroke(_canvas, ring, color, GUIDE_WIDTH)
		if ring[0].z < -Lens.CLIP_DEPTH:
			_label.call(Units.distance(radius), _lens.flatten(ring[0]), 0.0, _lens.galactic)


# The cone of sky the Kepler telescope watched, from the Sun outward.
func draw_field() -> void:
	var field: Dictionary = StarCatalog.field
	if field.is_empty():
		return
	var sun := _lens.place(_model, Model.SUN)
	var axis := SceneAxes.vector(field["direction"])
	var reach := FIELD_REACH_LY * SpaceMath.LIGHT_YEAR_M * _lens.units_per_metre
	var rim := _field_rim(sun, axis, field["radius"], reach)
	var color := Color(FIELD_COLOR, FIELD_COLOR.a * _lens.galactic)
	_lens.stroke(_canvas, _lens.to_eye * rim, color, FIELD_WIDTH)
	@warning_ignore("integer_division")
	for i in range(0, RING_STEPS, RING_STEPS / FIELD_SPOKES):
		var spoke := _lens.to_eye * PackedVector3Array([sun, rim[i]])
		_lens.stroke(_canvas, spoke, Color(color, color.a * SPOKE_FADE), GUIDE_WIDTH)
	var at := _lens.project(sun + axis * reach)
	if _lens.on_screen(at):
		_label.call(field["name"], at, 0.0, _lens.galactic)


# A line from each star at the given map-axes places down to the galactic plane, to show
# which are above it.
func draw_stalks(places: Array[Vector3]) -> void:
	var up := SceneAxes.to_galactic().transposed().z
	var sun := _lens.place(_model, Model.SUN)
	var color := Color(GUIDE_COLOR, GUIDE_COLOR.a * _lens.galactic)
	for place in places:
		var foot := place - up * (place - sun).dot(up)
		_lens.stroke(_canvas, _lens.to_eye * PackedVector3Array([place, foot]), color, GUIDE_WIDTH)


# A line from the Sun toward the centre of the galaxy, named with its distance.
func _draw_centre_pointer(color: Color) -> void:
	var centre: Dictionary = StarCatalog.galactic_center
	if centre.is_empty():
		return
	var sun := _lens.place(_model, Model.SUN)
	var reach := CENTRE_POINTER * _lens.span * _lens.units_per_metre
	var tip := sun + SceneAxes.vector(centre["direction"]) * reach
	_lens.stroke(_canvas, _lens.to_eye * PackedVector3Array([sun, tip]), color, GUIDE_WIDTH)
	var at := _lens.project(tip)
	if _lens.on_screen(at):
		var away := Units.distance(float(centre["distance_ly"]) * SpaceMath.LIGHT_YEAR_M)
		_label.call("%s, %s" % [centre["name"], away], at, 0.0, _lens.galactic)


# A circle around the Sun in the galactic plane, as camera-axes points.
func _galactic_circle(radius_m: float) -> PackedVector3Array:
	var frame := SceneAxes.to_galactic().transposed()
	var sun := _lens.place(_model, Model.SUN)
	var points := PackedVector3Array()
	for i in RING_STEPS + 1:
		var angle := TAU * i / RING_STEPS
		var flat := frame.x * cos(angle) + frame.y * sin(angle)
		points.append(sun + flat * radius_m * _lens.units_per_metre)
	return _lens.to_eye * points


# The far rim of a cone from a point along an axis, in map axes.
static func _field_rim(from: Vector3, axis: Vector3, half_angle: float,
		reach: float) -> PackedVector3Array:
	var side := axis.cross(Vector3.UP).normalized()
	var rim := PackedVector3Array()
	for i in RING_STEPS + 1:
		var around := side.rotated(axis, TAU * i / RING_STEPS)
		rim.append(from + (axis * cos(half_angle) + around * sin(half_angle)) * reach)
	return rim
