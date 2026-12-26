# Where the map looks: what it is centred on, how wide the view is, how the camera is turned.
extends RefCounted

const SpaceMath := preload("res://src/galaxy/space_math.gd")
const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const SurfaceFrame := preload("res://src/planet/surface_frame.gd")
const Model := preload("res://src/galaxy/map_model.gd")
const Scene := preload("res://src/galaxy/map_scene.gd")
const SceneAxes := preload("res://src/galaxy/scene_axes.gd")

# Half the view height in metres, at its widest.
const WIDEST_SPAN := 6000.0 * SpaceMath.LIGHT_YEAR_M
const BODY_FILL := 1.3
const POINT_SPAN := 0.02 * SpaceMath.LIGHT_YEAR_M
# The centre slides from a body to what it orbits as the view grows past these
# fractions of their distance.
const PARENT_NEAR := 0.25
const PARENT_FAR := 1.5
# The globe is seen north-up until it is this many radii small.
const GLOBE_NEAR := 4.0
const GLOBE_FAR := 60.0
const GALACTIC_NEAR := 0.05 * SpaceMath.LIGHT_YEAR_M
const GALACTIC_FAR := 3.0 * SpaceMath.LIGHT_YEAR_M
const COMPRESS_NEAR := 0.02 * SpaceMath.AU_M
const COMPRESS_FAR := 0.5 * SpaceMath.AU_M
const ZOOM_RATE := 9.0
const TURN_RATE := 14.0
const TRAVEL_SECONDS := 1.6
const TRAVEL_CLEARANCE := 1.3
# The part of a flight during which the centre slides from the old thing to the new.
const SLIDE_BEGINS := 0.2
const SLIDE_ENDS := 0.8
const SPACE_TURN_PER_PIXEL := 0.007
const GLOBE_TURN_LIMIT := 0.012
const STEEPEST := deg_to_rad(89.0)
const START_SPACE_TURN := Vector2(0.5, 0.75)
const SETTLED := 0.0005

var focus := Ephemeris.EARTH
# Half the view height in metres: the one number that runs from the globe to the stars.
var span := 1.0
var goal_span := 1.0
# Yaw and pitch of the camera over the globe (longitude and latitude) and in space.
var globe_turn := Vector2.ZERO
var space_turn := START_SPACE_TURN
var _model: Model
var _basis := Basis.IDENTITY
var _from := ""
var _from_span := 1.0
var _travel := 1.0


func setup(model: Model) -> void:
	_model = model


# Starts over the given point of the globe, with the globe filling the view.
func reset(over: Vector3) -> void:
	focus = Ephemeris.EARTH
	_travel = 1.0
	span = closest_span(focus)
	goal_span = span
	space_turn = START_SPACE_TURN
	if not over.is_zero_approx():
		var place := SurfaceFrame.coordinates(over)
		globe_turn = Vector2(deg_to_rad(place.y), deg_to_rad(place.x))
	_basis = _target_basis()


func closest_span(key: String) -> float:
	var radius: float = _model.things[key]["radius_m"]
	return radius * BODY_FILL if radius > 0.0 else POINT_SPAN


func zoom(factor: float) -> void:
	goal_span = clampf(goal_span * factor, closest_span(focus), WIDEST_SPAN)


# Flies to another thing and a new span, pulling back far enough to see both.
func travel(key: String, to_span: float) -> void:
	if key != focus:
		_from = focus
		_from_span = span
		_travel = 0.0
		focus = key
	goal_span = clampf(to_span, closest_span(key), WIDEST_SPAN)


func turn(pixels: Vector2, view_height: float) -> void:
	var over_globe := globe_weight() > 0.5
	var radius: float = _model.things[Ephemeris.EARTH]["radius_m"]
	var rate := SPACE_TURN_PER_PIXEL
	if over_globe:
		rate = minf(2.0 * span / (radius * maxf(view_height, 1.0)), GLOBE_TURN_LIMIT)
	var angles := globe_turn if over_globe else space_turn
	angles.x -= pixels.x * rate
	angles.y = clampf(angles.y + pixels.y * rate, -STEEPEST, STEEPEST)
	if over_globe:
		globe_turn = angles
	else:
		space_turn = angles


# Advances the view by a frame; true while anything still moves.
func step(delta: float) -> bool:
	var before := span
	_advance_span(delta)
	var turned := _advance_turn(delta)
	return _travel < 1.0 or span != before or turned >= SETTLED


# The view centre: heliocentric metres in the ecliptic frame.
func centre() -> PackedFloat64Array:
	var here := _settled(focus)
	if _travel >= 1.0:
		return here
	return SpaceMath.mix(_settled(_from), here, smoothstep(SLIDE_BEGINS, SLIDE_ENDS, _travel))


# The star the view centre belongs to, for exact star-field arithmetic.
func anchor() -> PackedFloat64Array:
	return _model.things[focus]["anchor"]


func units_per_metre() -> float:
	return Scene.view_half() / span


func pose() -> Transform3D:
	return Transform3D(_basis, _basis.z * Scene.CAMERA_DISTANCE)


# 1 while the globe is seen north-up, 0 once it is a dot.
func globe_weight() -> float:
	if focus != Ephemeris.EARTH:
		return 0.0
	var radius: float = _model.things[focus]["radius_m"]
	return 1.0 - _log_step(GLOBE_NEAR * radius, GLOBE_FAR * radius)


# 0 inside a planetary system, 1 among the stars.
func galactic_weight() -> float:
	return _log_step(GALACTIC_NEAR, GALACTIC_FAR)


# How far the compressed Solar System scale applies at this span, if it is switched on.
func compression(enabled: bool) -> float:
	return _log_step(COMPRESS_NEAR, COMPRESS_FAR) if enabled else 0.0


# The span follows the flight while one lasts, and otherwise eases to its goal.
func _advance_span(delta: float) -> void:
	if _travel < 1.0:
		_travel = minf(_travel + delta / TRAVEL_SECONDS, 1.0)
		span = _travel_span()
		return
	span = exp(lerpf(log(span), log(goal_span), 1.0 - exp(-ZOOM_RATE * delta)))
	if absf(log(span / goal_span)) < SETTLED:
		span = goal_span


# Eases the camera toward where it should face; returns how far off it was, in radians.
func _advance_turn(delta: float) -> float:
	var target := _target_basis()
	var turned := _basis.x.angle_to(target.x) + _basis.y.angle_to(target.y)
	_basis = _basis.slerp(target, 1.0 - exp(-TURN_RATE * delta)).orthonormalized()
	if turned < SETTLED:
		_basis = target
	return turned


func _log_step(low: float, high: float) -> float:
	return smoothstep(log(low), log(high), log(span))


# A thing's place, sliding toward what it orbits as the view widens.
func _settled(key: String) -> PackedFloat64Array:
	var here := _model.place(key)
	var parent: String = _model.things[key]["parent"]
	if parent.is_empty():
		return here
	var apart := maxf(SpaceMath.distance(here, _model.place(parent)), 1.0)
	var weight := _log_step(PARENT_NEAR * apart, PARENT_FAR * apart)
	if weight <= 0.0:
		return here
	return SpaceMath.mix(here, _settled(parent), weight)


func _travel_span() -> float:
	var apart := SpaceMath.distance(_model.place(_from), _model.place(focus))
	var peak := maxf(TRAVEL_CLEARANCE * apart, maxf(_from_span, goal_span))
	var rise := log(minf(peak, WIDEST_SPAN) / maxf(_from_span, goal_span))
	var eased := smoothstep(0.0, 1.0, _travel)
	return exp(lerpf(log(_from_span), log(goal_span), eased) + sin(PI * _travel) * rise)


func _target_basis() -> Basis:
	var system: String = _model.things[focus]["system"]
	var frame: Basis = _model.things[system]["frame"]
	var space := frame.slerp(_galactic_frame(), galactic_weight()) * _turn_basis(space_turn)
	var weight := globe_weight()
	if weight <= 0.0:
		return space
	var globe: Basis = _model.things[Ephemeris.EARTH]["turn"] * _turn_basis(globe_turn)
	return globe.slerp(space, 1.0 - weight)


# The camera's axes for a yaw and pitch: it sits over that longitude and latitude.
static func _turn_basis(angles: Vector2) -> Basis:
	return Basis(Vector3.UP, angles.x) * Basis(Vector3.RIGHT, -angles.y)


# Map axes with y to the north galactic pole and x to the galactic centre.
static func _galactic_frame() -> Basis:
	var galactic := SceneAxes.to_galactic().transposed()
	return Basis(galactic.x, galactic.z, galactic.x.cross(galactic.z))
