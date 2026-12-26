# Walking, jumping and swimming on the round world: poles, walls, roofs, water and teleports.
extends "res://tests/character/harness.gd"

const RUN := 8.0
const FORWARD := Vector2(0.0, 1.0)
const WALL_AHEAD := 6.0
const WALL_DEPTH := 0.5

var _game: Node
var _planet: Node3D
var _player: Node3D
var _lap := {"north": -INF, "south": INF, "drift": 0.0, "twist": 0.0, "tilt": 1.0, "closest": INF}


func run() -> void:
	at_least = 33
	_game = root.get_node("Game")
	_planet = add_planet()
	_planet.basin_depth = 4.0
	_planet.basin_direction = Vector3(1.0, 0.0, 0.3).normalized()
	_player = add_player(_planet)
	_walks_round_the_world()
	await _stops_at_walls()
	await _stands_on_roofs()
	_swims()
	_sits_on_the_ground_after_a_teleport()
	_keeps_still_while_typing()


func _place(up: Vector3, yaw: float, above := 0.0) -> void:
	_player.clear_move_override()
	_player.teleport(up * (_planet.surface_radius(up) + above), yaw)
	advance(_player, 0.2)


func _altitude() -> float:
	var at: Vector3 = _player.global_position
	return at.length() - _planet.surface_radius(at.normalized())


func _is(bit: int) -> bool:
	return _player.state_bits() & bit != 0


func _walks_round_the_world() -> void:
	var rig: Node3D = part("camera_rig").new()
	root.add_child(rig)
	rig.setup(_player, _planet)
	rig.set_process(false)
	_place(Vector3.BACK, 0.0)
	var start: Vector3 = _player.global_position
	var seconds: float = TAU * _planet.radius / RUN + 2.0
	_player.set_move_override(FORWARD, true, false)
	for i in roundi(seconds / STEP):
		_lap_step(rig)
		if i * STEP > seconds * 0.75:
			_lap["closest"] = minf(_lap["closest"], _player.global_position.distance_to(start))
	check.ok(_lap["north"] > 0.999999 and _lap["south"] < -0.999999, "passes over both poles")
	check.ok(_lap["drift"] < 0.05, "stays on its great circle: drifted %.4f m" % _lap["drift"])
	check.ok(_lap["twist"] < 0.001, "never swings round: %.5f rad in a step" % _lap["twist"])
	check.ok(_lap["tilt"] > 0.9, "player and camera stay upright: %.3f" % _lap["tilt"])
	check.ok(_lap["closest"] < 0.2, "comes back to where it set out: %.3f m" % _lap["closest"])
	check.near(_altitude(), 0.0, "stays on the ground", 0.001)
	check.ok(_is(_game.ON_FLOOR) and _is(_game.RUNNING), "reports on floor and running")
	rig.queue_free()


func _lap_step(rig: Node3D) -> void:
	var up_before: Vector3 = _player.global_position.normalized()
	var ahead: Vector3 = -_player.global_basis.z
	_player.advance(STEP)
	rig.advance(STEP)
	var up: Vector3 = _player.global_position.normalized()
	var carried := SurfaceFrame.carry(ahead, up_before, up)
	var upright: float = minf(rig.camera.global_basis.y.dot(up), _player.global_basis.y.dot(up))
	_lap["north"] = maxf(_lap["north"], up.y)
	_lap["south"] = minf(_lap["south"], up.y)
	_lap["drift"] = maxf(_lap["drift"], absf(_player.global_position.x))
	_lap["twist"] = maxf(_lap["twist"], carried.angle_to(-_player.global_basis.z))
	_lap["tilt"] = minf(_lap["tilt"], upright)


# How far the player's middle is from the near face of the wall WALL_AHEAD to the north.
func _gap(from: Vector3, north: Vector3) -> float:
	var gone: float = (_player.global_position - from * _planet.radius).dot(north)
	return WALL_AHEAD - WALL_DEPTH * 0.5 - gone


func _stops_at_walls() -> void:
	var up := Vector3.BACK
	var north := SurfaceFrame.true_north(up)
	var east := SurfaceFrame.true_east(up)
	var wall_up: Vector3 = (up * _planet.radius + north * WALL_AHEAD).normalized()
	var wall := add_box(_planet, wall_up, Vector3(8.0, 3.0, WALL_DEPTH))
	await settle_physics()
	_place(up, 0.0)
	_player.set_move_override(FORWARD, false, false)
	advance(_player, 4.0)
	check.near(_gap(up, north), _player.RADIUS, "stops a ball's radius from the wall", 0.08)
	var east_before: float = _player.global_position.dot(east)
	_player.set_move_override(Vector2(1.0, 1.0), false, false)
	advance(_player, 1.0)
	var slid: float = _player.global_position.dot(east) - east_before
	check.ok(slid > 1.5, "slides along the wall: %.2f m" % slid)
	check.ok(_gap(up, north) > _player.RADIUS - 0.1, "does not sink into the wall while sliding")
	wall.queue_free()
	await settle_physics()


func _stands_on_roofs() -> void:
	var up := Vector3.BACK
	var north := SurfaceFrame.true_north(up)
	var roof := add_box(_planet, up, Vector3(4.0, 1.0, 4.0))
	var step_up: Vector3 = (up * _planet.radius + north * 5.0).normalized()
	var step := add_box(_planet, step_up, Vector3(4.0, 0.3, 2.0))
	await settle_physics()
	_place(up, 0.0, 4.0)
	advance(_player, 2.0)
	check.near(_altitude(), 1.0, "lands on the roof", 0.01)
	check.ok(_is(_game.ON_FLOOR), "is on the floor up there")
	_player.set_move_override(FORWARD, false, false)
	advance(_player, 0.85)
	check.ok(_altitude() < 0.01 and _is(_game.ON_FLOOR), "walks off and lands")
	advance(_player, 0.45)
	check.near(_altitude(), 0.3, "steps up a low ledge", 0.01)
	_place((up * _planet.radius - north * 4.0).normalized(), 0.0)
	_player.set_move_override(FORWARD, false, false)
	advance(_player, 2.0)
	check.ok(_altitude() < 0.01, "a ledge too high to step is a wall: %.3f" % _altitude())
	_player.set_move_override(FORWARD, false, true)
	advance(_player, 0.6)
	check.ok(_altitude() > 0.99, "jumps onto it: altitude %.3f" % _altitude())
	roof.queue_free()
	step.queue_free()
	await settle_physics()


func _swims() -> void:
	var centre: Vector3 = _planet.basin_direction
	var sea: float = _planet.sea_radius
	var height: float = _player.BODY_HEIGHT
	_player.clear_move_override()
	_player.teleport(centre * (sea - height), 0.0)
	advance(_player, 4.0)
	var rest: float = sea - height * (0.5 + _player.FLOAT_DEPTH)
	check.ok(_is(_game.SWIMMING), "is swimming in deep water")
	check.ok(not _is(_game.ON_FLOOR), "is not on the floor while swimming")
	check.near(_player.global_position.length(), rest, "floats partly out of the water", 0.02)
	Input.action_press("dive")
	advance(_player, 3.0)
	Input.action_release("dive")
	var bed: float = _planet.surface_radius(centre)
	check.near(_player.global_position.length(), bed, "dive goes down to the bed", 0.01)
	_player.set_move_override(Vector2.ZERO, false, true)
	advance(_player, 4.0)
	var top: float = _player.global_position.length() + height * 0.5
	check.ok(top > sea and top < sea + height * 0.5, "jump rises to the surface and stays in")
	_swims_ashore()


func _swims_ashore() -> void:
	var before: Vector3 = _player.global_position
	_player.set_move_override(FORWARD, false, false)
	advance(_player, 2.0)
	var swum: float = before.distance_to(_player.global_position)
	check.ok(swum > 6.0 and swum < 8.5, "swims at swimming speed: %.2f m in 2 s" % swum)
	advance(_player, 60.0)
	check.ok(not _is(_game.SWIMMING), "walks out at the shore")
	check.ok(_is(_game.ON_FLOOR) and absf(_altitude()) < 0.01, "and stands on dry ground")


func _sits_on_the_ground_after_a_teleport() -> void:
	var up := Vector3(0.3, 0.8, -0.2).normalized()
	var ground: float = _planet.surface_radius(up)
	_player.clear_move_override()
	_player.teleport(up * (ground - 30.0), 1.0)
	check.near(_player.global_position.length(), ground, "a point under is seated", 0.001)
	_player.teleport(up * (ground + 5000.0), 1.0)
	check.near(_player.global_position.length(), ground, "a point far above is seated", 0.001)
	check.near(angle_difference(_player.heading(), 1.0), 0.0, "faces the heading given", 0.0001)
	_player.teleport(up * (ground + 3.0), 1.0)
	check.ok(_altitude() > 2.9, "a point just above is kept")
	advance(_player, 2.0)
	check.ok(absf(_altitude()) < 0.001 and _is(_game.ON_FLOOR), "and falls to the ground")
	_player.teleport(Vector3(NAN, 0.0, 0.0), 0.0)
	_player.teleport(Vector3.ZERO, 0.0)
	check.ok(_player.global_position.is_finite(), "nonsense teleports are ignored")
	_game.teleported.emit(Vector3.RIGHT * 700.0, 2.0)
	var landed: Vector3 = _player.global_position.normalized()
	check.ok(landed.is_equal_approx(Vector3.RIGHT), "follows the server's teleport")


func _keeps_still_while_typing() -> void:
	var field := LineEdit.new()
	root.add_child(field)
	_place(Vector3.BACK, 0.0)
	var before: Vector3 = _player.global_position
	field.grab_focus()
	Input.action_press("move_forward")
	Input.action_press("jump")
	advance(_player, 1.0)
	check.ok(before.distance_to(_player.global_position) < 0.001, "typing does not move the ball")
	field.release_focus()
	advance(_player, 1.0)
	Input.action_release("move_forward")
	Input.action_release("jump")
	check.ok(before.distance_to(_player.global_position) > 2.0, "the keys move it once typing ends")
	field.queue_free()
