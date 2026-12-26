# One tracked controller: its buttons and stick read once a frame, its buzz and its shape.
extends XRController3D

signal buzzed

const TRIGGER := 1
const GRIP := 2
const STICK := 4
## A on the right hand, X on the left.
const LOWER := 8
## B on the right hand, Y on the left.
const UPPER := 16
const AIM_POSE := &"aim"
const GRIP_POSE := &"grip"
const STICK_INPUT := &"thumbstick"
const TRIGGER_INPUT := &"trigger"
const GRIP_INPUT := &"grip"
const STICK_CLICK_INPUT := &"thumbstick_click"
const LOWER_INPUT := &"ax_button"
const UPPER_INPUT := &"by_button"
const BUTTON_INPUTS := {STICK: STICK_CLICK_INPUT, LOWER: LOWER_INPUT, UPPER: UPPER_INPUT}
# WebXR's own click inputs are true at the lightest touch, so pulls are read as amounts.
const PULL_INPUTS := {TRIGGER: TRIGGER_INPUT, GRIP: GRIP_INPUT}
const PULL_ON := 0.55
const PULL_OFF := 0.35
const STICK_DEADZONE := 0.15
const HAPTIC := "haptic"
const TICK := 0.4
const TICK_SECONDS := 0.035
const PAGE_HAPTICS := "xrHaptics"
const HANDLE_COLOUR := Color(0.06, 0.09, 0.13)
const FACE_COLOUR := Color(0.72, 0.8, 0.88)
const HANDLE_RADIUS := 0.017
const HANDLE_LENGTH := 0.1
const HANDLE_LEAN := deg_to_rad(-55.0)
const HANDLE_AT := Vector3(0.0, -0.035, 0.045)
const FACE_RADIUS := 0.024
const FACE_HEIGHT := 0.022
const STAND_IN_NAME := "StandIn"
const MODEL_NAME := "Model"

static var _page: JavaScriptObject
static var _page_sought := false

## "left" or "right".
var side: String
## The controller's grip pose: its model and anything held sit here.
var grip := XRNode3D.new()
## The stick with nothing inside the dead zone; x is right and y is forward.
var stick := Vector2.ZERO

var _down := 0
var _was_down := 0
var _stand_in := Node3D.new()
var _model: Node3D


func _init(which: String) -> void:
	side = which
	tracker = side + "_hand"
	pose = AIM_POSE
	grip.tracker = tracker
	grip.pose = GRIP_POSE
	grip.tracking_changed.connect(func(_tracking): _choose_shape())
	_stand_in.add_child(_part(_capsule(), HANDLE_COLOUR, HANDLE_AT, HANDLE_LEAN))
	_stand_in.add_child(_part(_disc(), FACE_COLOUR, Vector3.ZERO, 0.0))
	_stand_in.name = STAND_IN_NAME
	add_child(_stand_in)


# Call once a frame before asking about buttons.
func refresh() -> void:
	_was_down = _down
	_down = 0
	stick = Vector2.ZERO
	if not get_has_tracking_data():
		return
	for button: int in PULL_INPUTS:
		var limit := PULL_OFF if _was_down & button else PULL_ON
		if get_float(PULL_INPUTS[button]) > limit:
			_down |= button
	for button: int in BUTTON_INPUTS:
		if is_button_pressed(BUTTON_INPUTS[button]):
			_down |= button
	stick = _past_deadzone(get_vector2(STICK_INPUT))


func held(button: int) -> bool:
	return _down & button != 0


func pressed(button: int) -> bool:
	return _down & button != 0 and _was_down & button == 0


func released(button: int) -> bool:
	return _down & button == 0 and _was_down & button != 0


func buzz(strength := TICK, seconds := TICK_SECONDS) -> void:
	trigger_haptic_pulse(HAPTIC, 0.0, strength, seconds, 0.0)
	var page := _page_haptics()
	if page != null:
		page.pulse(side, strength, seconds * 1000.0)
	buzzed.emit()


# Shows a model of the real controller, made with its origin at the grip pose.
func show_model(scene: PackedScene) -> void:
	if _model != null:
		return
	_model = scene.instantiate()
	_model.name = MODEL_NAME
	for mesh: GeometryInstance3D in _model.find_children("*", "GeometryInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grip.add_child(_model)
	_choose_shape()


func _choose_shape() -> void:
	var modelled := _model != null and grip.get_has_tracking_data()
	_stand_in.visible = not modelled
	if _model != null:
		_model.visible = modelled


static func _past_deadzone(raw: Vector2) -> Vector2:
	var length := raw.length()
	if length < STICK_DEADZONE:
		return Vector2.ZERO
	return raw / length * minf((length - STICK_DEADZONE) / (1.0 - STICK_DEADZONE), 1.0)


# Godot's WebXR has no buzz of its own; a page may offer one under this name.
static func _page_haptics() -> JavaScriptObject:
	if not _page_sought:
		_page_sought = true
		if OS.has_feature("web"):
			_page = JavaScriptBridge.get_interface(PAGE_HAPTICS)
	return _page


static func _capsule() -> Mesh:
	var mesh := CapsuleMesh.new()
	mesh.radius = HANDLE_RADIUS
	mesh.height = HANDLE_LENGTH
	return mesh


static func _disc() -> Mesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = FACE_RADIUS
	mesh.bottom_radius = FACE_RADIUS
	mesh.height = FACE_HEIGHT
	return mesh


static func _part(mesh: Mesh, colour: Color, at: Vector3, lean: float) -> MeshInstance3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = colour
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = paint
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.transform = Transform3D(Basis(Vector3.RIGHT, lean), at)
	return part
