# The headset's place in the world: an origin kept upright on the round ground, a head, two hands.
extends XROrigin3D

const Hand := preload("res://src/xr/hand.gd")
const SurfaceFrame := preload("res://src/planet/surface_frame.gd")
const HEAD := &"head"
const HEAD_POSE := &"default"
const NEAR := 0.05
const FAR := 6000.0
const LEVEL_LIMIT := 1e-6

var camera := XRCamera3D.new()
var left: XRController3D = Hand.new("left")
var right: XRController3D = Hand.new("right")
## Metres the play space's floor stands above the player's feet.
var lift := 0.0

var _up := Vector3.UP
var _forward := Vector3.FORWARD
var _feet := Vector3.ZERO
var _gaze := Vector3.FORWARD
# From the origin to the player's feet, across the play space's floor.
var _lead := Vector3.ZERO
# From the feet to under the head, across the ground, to be kept when the head is next found.
var _stance := Vector3.ZERO
var _settled := false


func _init() -> void:
	camera.near = NEAR
	camera.far = FAR
	add_child(camera)
	for hand: XRController3D in [left, right]:
		add_child(hand)
		add_child(hand.grip)


# Stands the play space at the player's feet with its forward along the player's.
func start(feet: Vector3, forward: Vector3) -> void:
	_up = SurfaceFrame.up(Vector3.ZERO, feet)
	_forward = SurfaceFrame.level(forward, _up, forward)
	_gaze = _forward
	_feet = feet
	_lead = Vector3.ZERO
	_stance = Vector3.ZERO
	_settled = false
	_place()


# Once the headset reports where the head is, stands the play space so the head looks the way
# it was facing from where it was. True on the frame that happens.
func settle() -> bool:
	if _settled or not _is_tracking():
		return false
	_settled = true
	var ahead := (-camera.basis.z).slide(Vector3.UP)
	if ahead.length_squared() > LEVEL_LIMIT:
		_forward = _gaze.rotated(_up, -Vector3.FORWARD.signed_angle_to(ahead, Vector3.UP))
	var stance := (_stance * SurfaceFrame.basis_along(_up, _forward)).slide(Vector3.UP)
	_lead = _head_on_floor() - stance
	_place()
	return true


# The headset's space moved under the player: settle again without turning or moving the view.
func unsettle() -> void:
	_stance = head_lead()
	_settled = false


# Moves with the player's feet. Carried, the view goes along; otherwise the feet have only
# caught up with a head that walked off across the room, and the view stays where it is.
func follow(feet: Vector3, carried: bool) -> void:
	var up := SurfaceFrame.up(Vector3.ZERO, feet)
	if not carried and _settled:
		_lead += ((feet - _feet) * global_basis).slide(Vector3.UP)
	_forward = SurfaceFrame.carry(_forward, _up, up)
	_up = up
	_feet = feet
	_place()
	if _settled:
		_gaze = SurfaceFrame.level(-camera.global_basis.z, _up, _forward)


# Turns the view about the head, counterclockwise seen from above.
func turn(angle: float) -> void:
	var head := _head_on_floor()
	_lead = head - (head - _lead).rotated(Vector3.UP, -angle)
	_forward = _forward.rotated(_up, angle)
	_place()
	_gaze = _gaze.rotated(_up, angle)


# The way the head looks along the ground.
func gaze() -> Vector3:
	return _gaze


# Along the ground from the player's feet to the spot under the head.
func head_lead() -> Vector3:
	return global_basis * (_head_on_floor() - _lead) if _settled else Vector3.ZERO


func _place() -> void:
	var frame := SurfaceFrame.basis_along(_up, _forward)
	global_transform = Transform3D(frame, _feet - frame * _lead + _up * lift)


func _is_tracking() -> bool:
	var tracker: XRPositionalTracker = XRServer.get_tracker(HEAD)
	if tracker == null or not tracker.has_pose(HEAD_POSE):
		return false
	return tracker.get_pose(HEAD_POSE).has_tracking_data


# The spot of the play space's floor that the head is over.
func _head_on_floor() -> Vector3:
	return camera.position.slide(Vector3.UP)
