# The map view's geometry for flat drawing: where a place in map axes lands in the picture.
extends RefCounted

const Model := preload("res://src/galaxy/map_model.gd")
const Scene := preload("res://src/galaxy/map_scene.gd")
const SceneAxes := preload("res://src/galaxy/scene_axes.gd")

# Nothing nearer the camera than this, in map units, is drawn.
const CLIP_DEPTH := 0.5
# How far outside the picture a point may fall and still count as on it, in pixels.
const MARGIN := 14.0

# The view centre: heliocentric metres in the ecliptic frame.
var centre := PackedFloat64Array([0.0, 0.0, 0.0])
var units_per_metre := 1.0
# Half the view height in metres.
var span := 1.0
# 0 inside a planetary system, 1 among the stars.
var galactic := 0.0
var to_eye := Transform3D.IDENTITY
var size := Vector2.ONE
var focal := 1.0


func aim(view_centre: PackedFloat64Array, scale: float, pose: Transform3D, view_span: float,
		galactic_weight: float) -> void:
	centre = view_centre
	units_per_metre = scale
	to_eye = pose.affine_inverse()
	span = view_span
	galactic = galactic_weight


func fit(picture: Vector2) -> void:
	size = picture
	focal = size.y * 0.5 / tan(deg_to_rad(Scene.FOV_DEG * 0.5))


# Where a thing is, in map axes.
func place(model: Model, key: String) -> Vector3:
	return SceneAxes.point(model.relative(key, centre), units_per_metre)


# The pixel a place in map axes falls on; Vector2.INF when it is behind the camera.
func project(at: Vector3) -> Vector2:
	var eye := to_eye * at
	if eye.z > -CLIP_DEPTH:
		return Vector2.INF
	return flatten(eye)


# The pixel of a point already in camera axes, which must be in front of the camera.
func flatten(eye: Vector3) -> Vector2:
	return size * 0.5 + Vector2(eye.x, -eye.y) * (focal / -eye.z)


# How far in front of the camera a place in map axes is, in map units.
func depth(at: Vector3) -> float:
	return -(to_eye * at).z


func on_screen(point: Vector2) -> bool:
	return point.is_finite() and Rect2(Vector2.ZERO, size).grow(MARGIN).has_point(point)


func camera_place() -> Vector3:
	return to_eye.affine_inverse().origin


# Draws a polyline given in camera axes, cut where it passes behind the camera.
func stroke(canvas: CanvasItem, points: PackedVector3Array, color: Color, width: float) -> void:
	var run := PackedVector2Array()
	for i in points.size():
		var eye := points[i]
		var shown := eye.z <= -CLIP_DEPTH
		var was_shown := i > 0 and points[i - 1].z <= -CLIP_DEPTH
		if shown != was_shown and i > 0:
			var before := points[i - 1]
			run.append(flatten(_cut(before, eye) if was_shown else _cut(eye, before)))
		if shown:
			run.append(flatten(eye))
			continue
		_stroke_run(canvas, run, color, width)
		run.clear()
	_stroke_run(canvas, run, color, width)


# The point where a segment from a visible point to a hidden one meets the clip depth.
static func _cut(visible: Vector3, hidden: Vector3) -> Vector3:
	return visible.lerp(hidden, (-CLIP_DEPTH - visible.z) / (hidden.z - visible.z))


static func _stroke_run(canvas: CanvasItem, run: PackedVector2Array, color: Color,
		width: float) -> void:
	if run.size() >= 2:
		canvas.draw_polyline(run, color, width, true)
