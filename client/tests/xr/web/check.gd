# The web check's page: starts VR in a stand-in world and reports on the browser's console.
extends Node3D

const Xr := preload("res://src/xr/xr.gd")
const Hand := preload("res://src/xr/hand.gd")
const StubPlayer := preload("res://tests/xr/web/stub_player.gd")
const StubCameraRig := preload("res://tests/xr/web/stub_camera_rig.gd")
const StubPlayers := preload("res://tests/xr/web/stub_players.gd")
const StandIn := preload("res://tests/xr/stand_in_interface.gd")
const Ground := preload("res://tests/xr/stand_in_ground.gd")
const Planet := preload("res://tests/xr/smooth_planet.gd")
## Every line the driver reads starts with this.
const TAG := "XRCHECK "
const QUALITY := "quality"
const REPORT_EVERY := 0.5
const SETTLE_SECONDS := 2.0
const ENTER_AT := Rect2(476, 40, 200, 60)
const LEAVE_AT := Rect2(720, 40, 200, 60)
const KEYS_REPORTED := ["h", "i", "Enter", "TR", "ş"]
const FEET := Vector3(0.0, 0.0, Planet.RADIUS)
const SUN_AT := Vector3(4.0, 3.0, 6.0)
const CAMERA_AT := Vector3(0.0, -4.0, 2.5)
const CAMERA_LOOKS_AT := Vector3(0.0, 2.0, 1.0)
const CENTIMETRE := Vector3.ONE * 0.01

var _xr: Node3D = Xr.new()
var _web: XRInterface = XRServer.find_interface("WebXR")
var _player: Node3D = StubPlayer.new()
var _camera_rig: Node3D = StubCameraRig.new()
var _interface: Control = StandIn.new()
var _leave := Button.new()
var _since := 0.0
var _in_vr := false


func _ready() -> void:
	_build_world()
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(_interface)
	_add_button(Button.new(), "Enter VR", ENTER_AT, _on_enter_pressed)
	_add_button(_leave, "Leave VR", LEAVE_AT, _xr.leave)
	add_child(_xr)
	_xr.availability_changed.connect(_on_availability_changed)
	_xr.entered.connect(_on_entered)
	_xr.exited.connect(_on_exited)
	_xr.failed.connect(_on_failed)
	_xr.setup(_player, _camera_rig, StubPlayers.new(), _interface)
	print(TAG, "interface_found=", _web != null, " available_now=", _xr.is_available())
	await get_tree().create_timer(SETTLE_SECONDS).timeout
	print(TAG, "settled available=", _xr.is_available(), " quality=", Settings.value(QUALITY))


func _process(delta: float) -> void:
	_since += delta
	if not _in_vr or _since < REPORT_EVERY:
		return
	_since = 0.0
	_report_frame()
	_report_target("wave", _xr.panel, _interface.button)
	_report_target("chat", _xr.panel, _interface.chat)
	_report_target("leave", _xr.panel, _leave)
	for key: Button in _xr.keyboard.viewport.find_children("*", "Button", true, false):
		if key.is_visible_in_tree() and key.text in KEYS_REPORTED:
			_report_target("key_" + key.text, _xr.keyboard, key)


func _build_world() -> void:
	Ground.add_to(self, Planet.RADIUS)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.look_at_from_position(FEET + SUN_AT, FEET, Vector3.BACK)
	add_child(_player)
	_player.global_position = FEET
	add_child(_camera_rig)
	var camera: Camera3D = _camera_rig.camera
	camera.look_at_from_position(FEET + CAMERA_AT, FEET + CAMERA_LOOKS_AT, Vector3.BACK)
	camera.make_current()


func _add_button(button: Button, text: String, at: Rect2, action: Callable) -> void:
	button.text = text
	button.position = at.position
	button.size = at.size
	button.pressed.connect(action)
	_interface.add_child(button)


func _on_enter_pressed() -> void:
	print(TAG, "button_pressed available=", _xr.is_available())
	_xr.enter()


func _on_availability_changed(available: bool) -> void:
	print(TAG, "availability_changed=", available)


func _on_failed(message: String) -> void:
	print(TAG, "failed=", message)


func _on_entered() -> void:
	_in_vr = true
	print(TAG, "entered reference_space=", _web.reference_space_type,
			" features=", _web.enabled_features, " use_xr=", get_viewport().use_xr,
			" quality=", Settings.value(QUALITY),
			" interface_parent=", _interface.get_parent().get_class())


func _on_exited() -> void:
	_in_vr = false
	print(TAG, "exited use_xr=", get_viewport().use_xr, " quality=", Settings.value(QUALITY),
			" interface_parent=", _interface.get_parent().get_class())


func _report_frame() -> void:
	var left: XRController3D = _xr.rig.left
	var right: XRController3D = _xr.rig.right
	print(TAG, "frame left=", left.get_has_tracking_data(),
			" right=", right.get_has_tracking_data(),
			" grip_pose=", right.grip.get_has_tracking_data(),
			" right_stick=", right.stick, " left_stick=", left.stick,
			" a=", right.held(Hand.LOWER), " b=", right.held(Hand.UPPER),
			" x=", left.held(Hand.LOWER), " lgrip=", left.held(Hand.GRIP),
			" lclick=", left.held(Hand.STICK),
			" gaze=", _xr.rig.gaze().snapped(CENTIMETRE),
			" feet=", _player.global_position.snapped(CENTIMETRE),
			" presses=", _interface.presses, " chat='", _interface.chat.text,
			"' said=", _interface.said,
			" panel=", _xr.panel.visible, " keyboard=", _xr.keyboard.visible,
			" views=", _web.get_view_count(), " fps=", Engine.get_frames_per_second())


# Where a control of a floating screen is, in the headset's own space.
func _report_target(target: String, screen: Node3D, control: Control) -> void:
	var at: Vector3 = _xr.rig.to_local(screen.point_of(control.get_global_rect().get_center()))
	print(TAG, "target ", target, "=", at.x, ",", at.y, ",", at.z)
