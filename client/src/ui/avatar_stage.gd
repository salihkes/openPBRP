# A small private 3D world holding one countryball, for portraits in the interface.
extends SubViewport

const Services := preload("res://src/core/services.gd")
const Catalog := preload("res://src/character/catalog.gd")
const Flags := preload("res://src/character/flags.gd")
const AVATAR := "res://src/character/countryball.gd"
const FACE := Vector3.FORWARD
const CAMERA_DISTANCE := 12.0
const CAMERA_LIFT := 0.04
const FRAME_MARGIN := 1.18
const UNFRAMED := AABB(Vector3(-0.6, -0.6, -0.6), Vector3(1.2, 1.2, 1.2))
const LIGHT_TILT := Vector3(-0.6, 0.5, 0.0)

# Tests put a stand-in here; otherwise the avatar is the real countryball.
static var avatar_script: Script

var avatar: Node3D

var _camera: Camera3D
var _request := 0


func _init(side: int) -> void:
	size = Vector2i(side, side)
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = UPDATE_DISABLED


func _ready() -> void:
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.environment = _daylight()
	add_child(_camera)
	var sun := DirectionalLight3D.new()
	sun.rotation = LIGHT_TILT
	add_child(sun)
	var script := avatar_script if avatar_script != null else load(AVATAR)
	avatar = script.new()
	add_child(avatar)


# Returns true once the look is on the avatar, false if a newer request overtook this one.
func show_look(look: Dictionary) -> bool:
	_request += 1
	var mine := _request
	await _fetch_parts(look)
	if mine != _request:
		return false
	avatar.apply_look(look)
	while avatar.is_fitting():
		await get_tree().process_frame
		if mine != _request or not is_inside_tree():
			return false
	_frame()
	return true


func turn(yaw: float) -> void:
	avatar.rotation.y = yaw


# The avatar shows a flag or an item only once it is fetched; fetched first, they show at once.
func _fetch_parts(look: Dictionary) -> void:
	var packs := []
	for item in look["items"]:
		var pack: Variant = Catalog.item(item).get("pack")
		if pack is String and not packs.has(pack):
			packs.append(pack)
	await Services.packs().need(packs)
	if look["flag"] != "":
		await Flags.texture(look["flag"])


func _daylight() -> Environment:
	var daylight := Environment.new()
	daylight.background_mode = Environment.BG_CLEAR_COLOR
	daylight.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	daylight.ambient_light_color = Color.WHITE
	return daylight


func _frame() -> void:
	var bounds := _bounds(avatar, Transform3D.IDENTITY)
	if bounds.size == Vector3.ZERO:
		bounds = UNFRAMED
	var center := bounds.get_center()
	_camera.size = bounds.get_longest_axis_size() * FRAME_MARGIN
	_camera.position = center + (FACE + Vector3.UP * CAMERA_LIFT) * CAMERA_DISTANCE
	_camera.look_at(center)


func _bounds(node: Node3D, placed: Transform3D) -> AABB:
	var bounds := AABB()
	if node is MeshInstance3D and node.mesh != null:
		bounds = placed * node.get_aabb()
	for child in node.get_children():
		if not child is Node3D or not child.visible:
			continue
		var inner := _bounds(child, placed * child.transform)
		if inner.size == Vector3.ZERO:
			continue
		bounds = inner if bounds.size == Vector3.ZERO else bounds.merge(inner)
	return bounds
