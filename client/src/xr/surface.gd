# A flat screen floating in the play space: a SubViewport shown on a quad and worked by a ray.
extends Node3D

const REACH := 6.0
const MOTION_INTERVAL := 1.0 / 30.0
const MOTION_SLACK := 1.5
const NOWHERE := Vector2(-1.0, -1.0)
const OVERHEAD_LIMIT := 1e-6

var viewport := SubViewport.new()
## Where the last ray to meet this screen touched it, in the viewport's pixels.
var pixel := NOWHERE
## How far the screen leans back from upright, in radians.
var tilt := 0.0

var _extent: Vector2
var _quad := MeshInstance3D.new()
var _sent := NOWHERE
var _since_motion := 0.0
var _pressing := false


func _init(pixels: Vector2i, metres: Vector2) -> void:
	_extent = metres
	viewport.size = pixels
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	var mesh := QuadMesh.new()
	mesh.size = metres
	_quad.mesh = mesh
	_quad.material_override = _paint()
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)
	visible = false


func set_shown(shown: bool) -> void:
	visible = shown
	var mode := SubViewport.UPDATE_WHEN_VISIBLE if shown else SubViewport.UPDATE_DISABLED
	viewport.render_target_update_mode = mode
	if not shown:
		leave()


# Stands the screen at a point of the play space, turned to face the head.
func face(at: Vector3, head: Vector3) -> void:
	var toward := (head - at).slide(Vector3.UP)
	if toward.length_squared() < OVERHEAD_LIMIT:
		toward = Vector3.BACK
	toward = toward.normalized()
	var upright := Basis(Vector3.UP.cross(toward), Vector3.UP, toward)
	transform = Transform3D(upright * Basis(Vector3.RIGHT, -tilt), at)


# Stands the screen ahead of the head, which is given in the play space, and drop metres below.
func stand_before(head: Transform3D, distance: float, drop: float) -> void:
	var ahead := (-head.basis.z).slide(Vector3.UP)
	if ahead.length_squared() < OVERHEAD_LIMIT:
		ahead = head.basis.y.slide(Vector3.UP) * signf(head.basis.z.y)
	face(head.origin + ahead.normalized() * distance + Vector3.DOWN * drop, head.origin)


# Metres along a ray to where it meets the front of the screen, or -1.0; sets pixel.
func meet(origin: Vector3, direction: Vector3) -> float:
	var from := to_local(origin)
	var along := direction * global_basis
	if from.z <= 0.0 or along.z >= 0.0:
		return -1.0
	var distance := -from.z / along.z
	var hit := from + along * distance
	if distance > REACH or absf(hit.x) > _extent.x * 0.5 or absf(hit.y) > _extent.y * 0.5:
		return -1.0
	pixel = Vector2(hit.x / _extent.x + 0.5, 0.5 - hit.y / _extent.y) * Vector2(viewport.size)
	return distance


# Where a pixel of the screen is in the world: what meet() undoes.
func point_of(at: Vector2) -> Vector3:
	var across := (at / Vector2(viewport.size) - Vector2(0.5, 0.5)) * _extent
	return to_global(Vector3(across.x, -across.y, 0.0))


# Moves the mouse to pixel, at most a few dozen times a second.
func hover(delta: float) -> void:
	_since_motion += delta
	var due := _since_motion >= MOTION_INTERVAL and pixel.distance_to(_sent) >= MOTION_SLACK
	if due or _sent == NOWHERE:
		_move(pixel)


# True when the mouse is over something that takes clicks rather than a see-through part.
func is_solid() -> bool:
	return _pressing or viewport.gui_get_hovered_control() != null


func press() -> void:
	_move(pixel)
	_pressing = true
	_button(MOUSE_BUTTON_LEFT, true)


func release() -> void:
	if not _pressing:
		return
	_move(pixel)
	_pressing = false
	_button(MOUSE_BUTTON_LEFT, false)


func scroll(up: bool) -> void:
	var wheel := MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	_button(wheel, true)
	_button(wheel, false)


# The ray went elsewhere: the mouse leaves, and a held press is let go where it activates nothing.
func leave() -> void:
	if _sent == NOWHERE:
		return
	_move(NOWHERE)
	if _pressing:
		_pressing = false
		_button(MOUSE_BUTTON_LEFT, false)


func _move(to: Vector2) -> void:
	var from := _sent
	_sent = to
	_since_motion = 0.0
	if not viewport.is_inside_tree():
		return
	var motion := InputEventMouseMotion.new()
	motion.position = to
	motion.global_position = to
	motion.relative = Vector2.ZERO if from == NOWHERE else to - from
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if _pressing else 0
	viewport.push_input(motion)


func _button(index: MouseButton, down: bool) -> void:
	if not viewport.is_inside_tree():
		return
	var click := InputEventMouseButton.new()
	click.position = _sent
	click.global_position = _sent
	click.button_index = index
	click.pressed = down
	click.button_mask = MOUSE_BUTTON_MASK_LEFT if _pressing else 0
	viewport.push_input(click)


# Unshaded draws the same for both eyes; the viewport's colours come multiplied by their alpha.
func _paint() -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
	paint.albedo_texture = viewport.get_texture()
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	return paint
