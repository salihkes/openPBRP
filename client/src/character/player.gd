# The player's own countryball: walking, jumping and swimming on the round world.
extends Node3D

signal moved
signal teleported

const Countryball := preload("res://src/character/countryball.gd")
const Ground := preload("res://src/character/ground.gd")
const SurfaceFrame := preload("res://src/planet/surface_frame.gd")
const WALK_SPEED := Countryball.WALK_SPEED
const RUN_SPEED := Countryball.RUN_SPEED
const JUMP_SPEED := 8.0
const GRAVITY := 24.5
const FALL_FACTOR := 1.5
const FASTEST_FALL := 60.0
const ACCELERATION := 10.0
const AIR_CONTROL := 0.8
const GROUND_STOP := 2.5
const AIR_STOP := 0.3
const SWIM_SPEED := 4.0
const FAST_SWIM := 1.5
const SWIM_RISE := 3.0
const SWIM_RESPONSE := 4.0
const BUOYANCY := 2.5
const FLOAT_DEPTH := 0.12
const SURFACE_ROOM := 0.1
const SWIM_START := 0.15
const SWIM_DEPTH := 0.55
const BODY_HEIGHT := 0.95
const RADIUS := 0.45
const STEP_UP := 0.35
const LANDING_REACH := 0.25
const WALL_HEIGHTS := [0.45, 0.7, 0.9]
const WHISKER_HEIGHT := 0.7
const REACH := 1.5
const SLIDE_PASSES := 3
const TURN_RATE := 5.0
const VIEW_TURN_RATE := 12.0
const TURNING_SPEED := 0.2
const STEADY_ANGLE := 0.1
const GENTLE_ANGLE := 0.5
const LONGEST_STEP := 0.05
const SHORTEST_STEP := 0.0001
const STILL := 1e-6
const HIGHEST_START := 120.0
const IDLE := {"move": Vector2.ZERO, "run": false, "jump": false, "dive": false}

var body: Node3D = Countryball.new()

var _planet: Node3D
var _ground: RefCounted
var _view := Vector3.FORWARD
var _facing := Vector3.FORWARD
var _velocity := Vector3.ZERO
var _rise := 0.0
var _on_floor := false
var _swimming := false
var _running := false
var _in_vr := false
var _jump_was_held := false
var _override := {}


func _init() -> void:
	add_child(body)


func _process(delta: float) -> void:
	advance(delta)


# Stands the player on planet at its spawn point and starts following the game session.
func setup(planet: Node3D) -> void:
	_planet = planet
	_ground = Ground.new(planet)
	Game.teleported.connect(teleport)
	Game.chat_received.connect(_on_chat)
	Game.look_changed.connect(_on_look)
	var look: Variant = Game.me.get("look")
	body.set_label(str(Game.me.get("name", "")))
	body.apply_look(look if look is Dictionary else {})
	var spawn: Transform3D = planet.spawn_transform()
	var up := SurfaceFrame.up(Vector3.ZERO, spawn.origin)
	teleport(spawn.origin, SurfaceFrame.true_heading(up, -spawn.basis.z))


# Moves the player to a point (metres from the planet's centre) facing yaw. A point under the
# ground or far above it is put on the surface instead.
func teleport(to: Vector3, yaw: float) -> void:
	if _planet == null or not to.is_finite() or not is_finite(yaw) or to.is_zero_approx():
		return
	var up := to.normalized()
	global_position = up * _seated(up, to.length())
	_facing = SurfaceFrame.true_forward(up, yaw)
	_view = _facing
	_velocity = Vector3.ZERO
	_rise = 0.0
	_on_floor = false
	_pose()
	teleported.emit()


# Steers the player instead of the keyboard and gamepad: vector.x is right and vector.y is
# forward, each from -1 to 1; jump is whether jump is held.
func set_move_override(vector: Vector2, run: bool, jump: bool) -> void:
	_override = {"move": vector, "run": run, "jump": jump}


func clear_move_override() -> void:
	_override = {}


# Makes "forward" point along a direction; only its part along the ground counts.
func set_view_forward(direction: Vector3) -> void:
	_view = SurfaceFrame.level(direction, _up(), _view)


func view_forward() -> Vector3:
	return _view


# The way the ball faces: radians clockwise from north.
func heading() -> float:
	return SurfaceFrame.true_heading(_up(), _facing)


func set_in_vr(active: bool) -> void:
	_in_vr = active


# True while a text field has the keyboard, when keys must not move the ball.
func is_typing() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return focused is LineEdit or focused is TextEdit


func state_bits() -> int:
	var bits := 0
	bits |= Game.ON_FLOOR if _on_floor else 0
	bits |= Game.RUNNING if _running else 0
	bits |= Game.SWIMMING if _swimming else 0
	bits |= Game.IN_VR if _in_vr else 0
	return bits


# One step of movement, animation and reporting; _process calls it every frame.
func advance(delta: float) -> void:
	if _planet == null:
		return
	var step := minf(delta, LONGEST_STEP)
	var start := global_position
	_ride()
	var before := global_position
	var intent := _intent()
	_swimming = _is_deep(_up(), before.length())
	if _swimming:
		_swim(intent, step)
	else:
		_walk(intent, step)
	_jump_was_held = intent["jump"]
	_turn(step)
	_pose()
	_animate(before, step)
	Game.report_move(global_position, heading(), state_bits())
	if not start.is_equal_approx(global_position):
		moved.emit()


# Decks that moved take whoever stands on them along: a lift, a ship.
func _ride() -> void:
	var taken: Vector3 = _ground.carried(global_position)
	if taken.is_equal_approx(global_position):
		return
	var up := _up()
	global_position = taken
	_carry(up, _up())


func _up() -> Vector3:
	return SurfaceFrame.up(Vector3.ZERO, global_position)


func _intent() -> Dictionary:
	var intent := IDLE.duplicate()
	if not is_typing():
		intent["move"] = Vector2(
			Input.get_axis("move_left", "move_right"), Input.get_axis("move_back", "move_forward")
		)
		for action: String in ["run", "jump", "dive"]:
			intent[action] = Input.is_action_pressed(action)
	intent.merge(_override, true)
	intent["move"] = (intent["move"] as Vector2).limit_length(1.0)
	return intent


func _wish(move: Vector2, up: Vector3) -> Vector3:
	return _view * move.y + _view.cross(up) * move.x


func _walk(intent: Dictionary, delta: float) -> void:
	var up := _up()
	var radius := global_position.length()
	var wish := _wish(intent["move"], up)
	var moving := not wish.is_zero_approx()
	_running = intent["run"] and moving
	var target := wish * (RUN_SPEED if intent["run"] else WALK_SPEED)
	_velocity = _velocity.slide(up).lerp(target, _blend(moving, delta))
	if intent["jump"] and not _jump_was_held and _on_floor:
		_rise = JUMP_SPEED
		_on_floor = false
	var new_up := _slide(global_position, up, _velocity * delta).normalized()
	_carry(up, new_up)
	var new_radius := radius if _on_floor else _fall(new_up, radius, delta)
	global_position = new_up * _stand(new_up, maxf(radius, new_radius), new_radius)


# Swimming ignores gravity: jump rises, dive sinks, and left alone the ball floats up.
func _swim(intent: Dictionary, delta: float) -> void:
	var up := _up()
	var radius := global_position.length()
	var wish := _wish(intent["move"], up)
	_running = intent["run"] and not wish.is_zero_approx()
	var pace := SWIM_SPEED * (FAST_SWIM if intent["run"] else 1.0)
	var weight := 1.0 - exp(-SWIM_RESPONSE * delta)
	var depth: float = _ground.water(up, radius) - radius - BODY_HEIGHT * 0.5
	_velocity = _velocity.slide(up).lerp(wish * pace, weight)
	_rise = lerpf(_rise, _swim_rise(float(intent["jump"]) - float(intent["dive"]), depth), weight)
	var new_up := _slide(global_position, up, _velocity * delta).normalized()
	_carry(up, new_up)
	_on_floor = false
	var bed: float = _ground.floor_below(new_up, radius + STEP_UP)
	var roof: float = _ground.roof(new_up, radius + BODY_HEIGHT * 0.5)
	global_position = new_up * maxf(minf(radius + _rise * delta, roof - BODY_HEIGHT), bed)


# Rising slows to a stop at the surface; an idle swimmer settles partly out of the water.
func _swim_rise(axis: float, depth: float) -> float:
	var rest := BODY_HEIGHT * FLOAT_DEPTH
	if is_zero_approx(axis):
		return clampf((depth - rest) * BUOYANCY, -SWIM_RISE, SWIM_RISE)
	if axis < 0.0 or depth >= rest:
		return axis * SWIM_RISE
	var room := (depth + BODY_HEIGHT * SURFACE_ROOM) / (BODY_HEIGHT * (FLOAT_DEPTH + SURFACE_ROOM))
	return axis * SWIM_RISE * clampf(room, 0.0, 1.0)


# Deep enough to float in, and the ball is far enough under to be afloat.
func _is_deep(up: Vector3, radius: float) -> bool:
	var level: float = _ground.water(up, radius)
	if level == 0.0:
		return false
	var under := level - radius - BODY_HEIGHT * 0.5
	var depth: float = level - _ground.terrain(up, radius)
	return under > -BODY_HEIGHT * SWIM_START and depth > BODY_HEIGHT * SWIM_DEPTH


func _blend(moving: bool, delta: float) -> float:
	var rate := ACCELERATION * (1.0 if _on_floor else AIR_CONTROL)
	if not moving:
		rate = ACCELERATION * (GROUND_STOP if _on_floor else AIR_STOP)
	return 1.0 - exp(-rate * delta)


# Where a step of travel ends: walls stop the part of it that runs into them. On decks their
# own plan says where it ends.
func _slide(from: Vector3, up: Vector3, travel: Vector3) -> Vector3:
	var on_decks: Variant = _ground.step_on_decks(from, from + travel)
	if on_decks is Vector3:
		return on_decks
	for attempt in SLIDE_PASSES:
		var length := travel.length()
		if length < STILL:
			break
		var wall := _tightest_wall(from, up, travel / length, length)
		if wall.is_empty():
			break
		var excess: float = -travel.dot(wall[1]) - wall[0]
		if excess <= 0.0:
			break
		travel += wall[1] * excess
	return from if _is_too_low(from, from + travel) else from + travel


# True where a passage closes without a wall: its floor rises, or its roof comes down.
func _is_too_low(from: Vector3, to: Vector3) -> bool:
	var up := to.normalized()
	if from.is_equal_approx(to) or not _ground.is_hollow(up):
		return false
	var feet := from.length()
	var middle := feet + BODY_HEIGHT * 0.5
	var step: float = _ground.floor_below(up, middle)
	return step > feet + STEP_UP or maxf(step, feet) + BODY_HEIGHT > _ground.roof(up, middle)


# [room left before the ball touches, the wall's outward normal] for the wall leaving least room.
func _tightest_wall(at: Vector3, up: Vector3, toward: Vector3, length: float) -> Array:
	var tightest := Ground.NO_WALL
	var side := toward.cross(up)
	for height: float in WALL_HEIGHTS:
		tightest = _tighter(tightest, _probe(at + up * height, toward, length + RADIUS * REACH))
	for whisker: Vector3 in [(toward + side).normalized(), (toward - side).normalized()]:
		tightest = _tighter(tightest, _probe(at + up * WHISKER_HEIGHT, whisker, RADIUS * REACH))
	return tightest


func _probe(from: Vector3, toward: Vector3, reach: float) -> Array:
	var hit: Array = _ground.wall(from, toward, reach)
	if hit.is_empty():
		return hit
	return [hit[0] * maxf(-toward.dot(hit[1]), 0.0) - RADIUS, hit[1]]


static func _tighter(a: Array, b: Array) -> Array:
	if a.is_empty() or b.is_empty():
		return b if a.is_empty() else a
	return a if a[0] <= b[0] else b


# Applies gravity for one step and returns the new distance from the centre.
func _fall(up: Vector3, radius: float, delta: float) -> float:
	_rise -= GRAVITY * (FALL_FACTOR if _rise < 0.0 else 1.0) * delta
	_rise = maxf(_rise, -FASTEST_FALL)
	var head := up * (radius + BODY_HEIGHT * 0.5)
	if _rise > 0.0 and _ground.ceiling(head, BODY_HEIGHT * 0.5 + _rise * delta) < INF:
		_rise = 0.0
	return radius + _rise * delta


# Settles the feet: follows the floor while walking, lands when a fall reaches it.
func _stand(up: Vector3, top: float, radius: float) -> float:
	var reach := STEP_UP if _on_floor else LANDING_REACH
	var floor_radius: float = _ground.floor_below(up, top + reach)
	if _on_floor and floor_radius < radius - STEP_UP:
		_on_floor = false
		_rise = 0.0
		return radius
	if _on_floor or radius <= floor_radius:
		_on_floor = true
		_rise = 0.0
		return floor_radius
	return radius


# Keeps the view, facing and speed pointing the same way as the ground curves underfoot.
func _carry(from_up: Vector3, to_up: Vector3) -> void:
	_view = SurfaceFrame.carry(_view, from_up, to_up)
	_facing = SurfaceFrame.carry(_facing, from_up, to_up)
	_velocity = (Quaternion(from_up, to_up) * _velocity).slide(to_up)


func _turn(delta: float) -> void:
	var up := _up()
	var toward := _view
	var rate := VIEW_TURN_RATE
	if not (body.first_person or _in_vr):
		if _velocity.length() < TURNING_SPEED:
			return
		toward = _velocity.normalized()
		var off := absf(_facing.signed_angle_to(toward, up))
		if off <= STEADY_ANGLE:
			return
		rate = TURN_RATE * (0.5 if off < GENTLE_ANGLE else 1.0)
	var angle := _facing.signed_angle_to(toward, up) * minf(delta * rate, 1.0)
	_facing = SurfaceFrame.level(_facing.rotated(up, angle), up, _view)


func _pose() -> void:
	global_transform = Transform3D(SurfaceFrame.basis_along(_up(), _facing), global_position)


func _animate(before: Vector3, delta: float) -> void:
	var up := _up()
	var speed := (global_position - before).slide(up).length() / maxf(delta, SHORTEST_STEP)
	body.vertical_speed = _rise
	body.animate(speed, _on_floor, _swimming, delta)


func _seated(up: Vector3, radius: float) -> float:
	var ground: float = _ground.terrain(up, radius)
	var roof: float = _ground.roof(up, ground)
	if roof < INF:
		return clampf(radius, ground, maxf(ground, roof - BODY_HEIGHT))
	if radius >= ground and radius <= ground + HIGHEST_START:
		return radius
	return maxf(ground, _ground.water(up, radius) - BODY_HEIGHT * (0.5 + FLOAT_DEPTH))


func _on_chat(id: Variant, _speaker: Variant, text: Variant) -> void:
	if id == Game.me.get("id") and text is String:
		body.say(text)


func _on_look(id: Variant, look: Variant) -> void:
	if id == Game.me.get("id") and look is Dictionary:
		body.apply_look(look)

