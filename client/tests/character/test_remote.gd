# Other players: smoothing a recorded stream of moves, hostile input, speech and clicking.
extends "res://tests/character/harness.gd"

const RADIUS := 637.494
const WALK := 4.0
const REPORTS_PER_SECOND := 10.0
const EAST := PI / 2.0
const HEAD := Vector3.BACK * 0.5

var _game: Node
var _planet: Node3D
var _players: Node3D
var _camera := Camera3D.new()
var _spot := Vector3.BACK * RADIUS
var _goal := Vector3.ZERO
var _clicked := []


func run() -> void:
	at_least = 32
	_game = root.get_node("Game")
	_smooths_a_walk()
	_waits_out_a_pause()
	_snaps_after_a_teleport()
	_turns_smoothly_over_the_pole()
	_stage_other_players()
	await _shows_other_players()
	_lets_them_speak_and_change()
	await _picks_them()
	await _leaves_some_to_whoever_shows_them()
	await _says_where_a_player_is_shown()


# A walk east along the equator, reported ten times a second with uneven arrival: [when, point].
func _recorded_walk(seconds: float) -> Array:
	var reports := []
	for i in roundi(seconds * REPORTS_PER_SECOND):
		var sent := i / REPORTS_PER_SECOND
		reports.append([sent + 0.01 * sin(i * 12.9898), _walk_point(sent)])
	return reports


func _walk_point(seconds: float) -> Vector3:
	return Vector3.BACK.rotated(Vector3.UP, WALK * seconds / RADIUS) * RADIUS


func _smooths_a_walk() -> void:
	var buffer: RefCounted = part("move_buffer").new()
	var reports := _recorded_walk(6.0)
	var strides := Vector2(INF, 0.0)
	var worst := Vector2.ZERO
	var last := Vector3.ZERO
	for i in 330:
		var now := i * STEP
		while not reports.is_empty() and reports[0][0] <= now:
			buffer.push(reports[0][0], reports.pop_front()[1], EAST, 1)
		var at: Vector3 = buffer.at(now)["position"]
		if now > 0.5:
			var stride := at.distance_to(last)
			strides = Vector2(minf(strides.x, stride), maxf(strides.y, stride))
			worst.x = maxf(worst.x, at.distance_to(_walk_point(now - buffer.DELAY)))
			worst.y = maxf(worst.y, absf(at.length() - RADIUS))
		last = at
	check.ok(strides.y < WALK * STEP * 1.6, "no frame moves more than a stride: %.3f m" % strides.y)
	check.ok(strides.x > WALK * STEP * 0.5, "no frame stalls: slowest %.3f m" % strides.x)
	check.ok(worst.x < 0.12, "stays close to the true path: %.3f m" % worst.x)
	check.ok(worst.y < 0.001, "stays on the ground: %.6f m off" % worst.y)
	var shown: Dictionary = buffer.at(5.0)
	var east := SurfaceFrame.true_east(shown["position"].normalized())
	check.ok(shown["facing"].dot(east) > 0.9999, "faces east")


func _waits_out_a_pause() -> void:
	var buffer: RefCounted = part("move_buffer").new()
	var here := Vector3.BACK * RADIUS
	var there := Vector3.BACK.rotated(Vector3.UP, 0.4 / RADIUS) * RADIUS
	buffer.push(1.0, here, 0.0, 1)
	buffer.push(9.0, there, 0.0, 1)
	check.ok(buffer.at(8.99)["position"].is_equal_approx(here), "stands still through a pause")
	var early: Vector3 = buffer.at(9.0 - 0.1 + buffer.DELAY + 0.02)["position"]
	check.ok(early.distance_to(here) < 0.15, "then sets off from where it stood")
	check.ok(buffer.at(9.5)["position"].is_equal_approx(there), "and arrives")
	check.ok(buffer.is_settled(9.5) and not buffer.is_settled(9.05), "knows when it has caught up")


func _snaps_after_a_teleport() -> void:
	var buffer: RefCounted = part("move_buffer").new()
	var here := Vector3.BACK * RADIUS
	var there := Vector3.RIGHT * RADIUS
	buffer.push(1.0, here, 0.0, 1)
	buffer.push(1.1, there, 0.0, 1)
	var between := 0
	for i in 30:
		var at: Vector3 = buffer.at(1.0 + i * STEP)["position"]
		between += int(not at.is_equal_approx(here) and not at.is_equal_approx(there))
	check.same(between, 0, "a teleport is a jump, not a glide: frames in between")
	buffer.push(3.0, there, 0.0, 1)
	buffer.push(3.1, there.rotated(Vector3.UP, 10.0 / RADIUS), 0.0, 1)
	var halfway: Vector3 = buffer.at(3.05 + buffer.DELAY)["position"]
	check.ok(absf(halfway.length() - RADIUS) < 0.002 and halfway.distance_to(there) > 4.0,
			"a fast move follows the curve of the ground")


func _turns_smoothly_over_the_pole() -> void:
	var buffer: RefCounted = part("move_buffer").new()
	for i in 40:
		var angle := (i - 20) * WALK / REPORTS_PER_SECOND / RADIUS
		var at := Vector3.UP.rotated(Vector3.RIGHT, -angle) * RADIUS
		buffer.push(i / REPORTS_PER_SECOND, at, 0.0 if angle < 0.0 else PI, 1)
	var worst := 0.0
	var before: Dictionary = buffer.at(0.5)
	for i in range(1, 180):
		var shown: Dictionary = buffer.at(0.5 + i * STEP)
		var carried := SurfaceFrame.carry(
			before["facing"], before["position"].normalized(), shown["position"].normalized()
		)
		worst = maxf(worst, carried.angle_to(shown["facing"]))
		before = shown
	check.ok(worst < 0.01, "facing does not spin crossing the pole: %.5f rad" % worst)


func _stage_other_players() -> void:
	_planet = add_planet()
	_players = part("players").new()
	root.add_child(_players)
	_players.setup(_planet)
	_players.player_clicked.connect(func(id): _clicked.append(id))
	root.add_child(_camera)
	_camera.look_at_from_position(_spot + Vector3(0.0, -6.0, 1.0), _spot + HEAD, Vector3.BACK)
	_camera.make_current()
	_goal = (_spot + SurfaceFrame.true_east(Vector3.BACK) * 2.0).normalized() * RADIUS


func _shows_other_players() -> void:
	_game.player_joined.emit(_player(7, _spot))
	var nowhere := _player(8, Vector3(NAN, 0.0, 0.0))
	for hostile: Variant in [null, 5, {}, {"id": "x"}, nowhere, _player(7, _spot)]:
		_game.player_joined.emit(hostile)
	check.ok(_players.get_child_count() == 1 and _players.node_for(7) != null,
			"one ball for one real player")
	check.same(_players.node_for(8), null, "a player at a nonsense place is not shown")
	var lost := [99, 1.0, 2.0, 3.0, 0.0, 0]
	_game.players_moved.emit([[7, _goal.x, _goal.y, _goal.z, EAST, 1]])
	_game.players_moved.emit([[7, 1.0], "row", [7, NAN, 0.0, 0.0, 0.0, 0], lost, null])
	for i in 30:
		await process_frame
	check.ok(_players.node_for(7).position.distance_to(_goal) < 0.01, "follows reported moves")


func _lets_them_speak_and_change() -> void:
	var ball: Node3D = _players.node_for(7)
	_game.chat_received.emit(7, "Other", "hello [b]there[/b]")
	_game.look_changed.emit(7, {"mood": "happy", "shape": "cube"})
	_game.look_changed.emit(7, {"mood": 5, "items": "all", "shape": []})
	check.ok(ball.look()["mood"] == "neutral" and ball.look()["shape"] == "auto",
			"a broken look becomes the default")
	var speech: Array = ball.get_children().filter(func(child): return child.has_method("say"))
	check.ok(speech[0].seconds_left() > 4.0, "speech is shown above the ball")


func _picks_them() -> void:
	var eye := _camera.global_position
	var aim := (_goal + HEAD - eye).normalized()
	check.same(_players.pick(eye, aim), 7, "a ray at the ball picks it")
	check.same(_players.pick(eye, aim.rotated(Vector3.BACK, 0.5)), 0, "a ray past it picks nobody")
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = _camera.unproject_position(_goal + HEAD)
		root.push_input(click, true)
	check.same(_clicked, [7], "clicking the ball reports the player")
	var wall := add_box(_planet, ((_goal + eye) * 0.5).normalized(), Vector3(6.0, 6.0, 0.4))
	var facing := Vector3.BACK.cross(SurfaceFrame.true_east(Vector3.BACK))
	wall.global_transform = Transform3D(
		SurfaceFrame.basis_along(Vector3.BACK, facing), (_goal + eye) * 0.5
	)
	await settle_physics()
	check.same(_players.pick(eye, aim), 0, "a ball behind a wall cannot be picked")
	_game.player_left.emit(7)
	await process_frame
	check.ok(_players.node_for(7) == null and _players.get_child_count() == 0,
			"leaves when the player does")


# What says how far a player is shown says it of any point, for whoever shows one elsewhere.
func _says_where_a_player_is_shown() -> void:
	var eye := _camera.global_position
	var reach: float = _players.shown_range()
	check.ok(reach > 0.0, "players are shown up to a distance")
	var away := SurfaceFrame.true_east(Vector3.BACK)
	check.ok(_players.is_shown_at(eye + away * (reach - 1.0)),
			"a point within it is one a player is shown at")
	check.ok(not _players.is_shown_at(eye + away * (reach + 1.0)), "a point beyond it is not")
	_game.players[12] = _player(12, eye + away * (reach - 1.0))
	_game.player_joined.emit(_game.players[12])
	_game.players[13] = _player(13, eye + away * (reach + 1.0))
	_game.player_joined.emit(_game.players[13])
	for i in 8:
		await process_frame
	check.ok(_players.node_for(12).visible and not _players.node_for(13).visible,
			"and the balls are shown and hidden by the same rule")
	await _follows_the_viewers_choice(eye, away, reach)
	for id: int in [12, 13]:
		_game.player_left.emit(id)
		_game.players.erase(id)


# The distance is the viewer's own: farther when they say so, and without end when they lift it.
func _follows_the_viewers_choice(eye: Vector3, away: Vector3, reach: float) -> void:
	var settings: Node = root.get_node("/root/Settings")
	settings.override("players_distance", reach + 50.0)
	check.ok(_players.is_shown_at(eye + away * (reach + 1.0)),
			"the viewer can show players farther off")
	for i in 8:
		await process_frame
	check.ok(_players.node_for(13).visible, "and the ball beyond the old distance is then shown")
	settings.clear_override("players_distance")
	settings.override("players_limited", false)
	check.ok(is_inf(_players.shown_range()) and _players.is_shown_at(eye + away * 100000.0),
			"or show them however far they are")
	settings.clear_override("players_limited")
	check.near(_players.shown_range(), reach, "and without a choice of theirs it is as it was")
	for i in 8:
		await process_frame
	check.ok(not _players.node_for(13).visible, "the far ball is hidden again")


# A player something else shows has no ball here, whenever that is said, until it is unsaid or
# they leave.
func _leaves_some_to_whoever_shows_them() -> void:
	var eye := _camera.global_position
	var aim := (_spot + HEAD - eye).normalized()
	_game.players[9] = _player(9, _spot)
	_game.player_joined.emit(_game.players[9])
	check.ok(_players.node_for(9) != null, "a player who came is shown as anyone")
	_players.show_elsewhere(9, true)
	await process_frame
	check.ok(_players.node_for(9) == null and _players.get_child_count() == 0,
			"one that something else shows has no ball")
	check.same(_players.pick(eye, aim), 0, "and is not picked")
	_game.players_moved.emit([[9, _spot.x, _spot.y, _spot.z, EAST, 1]])
	_game.chat_received.emit(9, "Other", "hello")
	_game.player_joined.emit(_game.players[9])
	check.same(_players.get_child_count(), 0, "whatever is told of them")
	# Whoever shows them may name the node that stands where they are: what is heard of them
	# is heard there, while it is shown.
	var stands := Node3D.new()
	root.add_child(stands)
	_players.stand_elsewhere(9, stands)
	check.same(_players.node_for(9), stands,
		"the node named for one shown elsewhere stands for them")
	check.same(_players.get_child_count(), 0, "and is no ball of this game")
	stands.visible = false
	check.same(_players.node_for(9), null, "while it is hidden nothing stands for them")
	stands.visible = true
	_players.stand_elsewhere(9, null)
	check.same(_players.node_for(9), null, "nor once it is taken back")
	_players.stand_elsewhere(9, stands)
	stands.free()
	check.same(_players.node_for(9), null, "nor once it is gone")
	_players.show_elsewhere(11, true)
	_game.players[11] = _player(11, _spot)
	_game.player_joined.emit(_game.players[11])
	check.same(_players.node_for(11), null, "nor one said so before they came")
	_players.show_elsewhere(9, false)
	check.ok(_players.node_for(9) != null, "said otherwise, they are shown here again")
	_game.player_left.emit(11)
	_game.player_joined.emit(_game.players[11])
	check.ok(_players.node_for(11) != null, "and whoever comes after one who left is shown")
	for id: int in [9, 11]:
		_game.player_left.emit(id)
		_game.players.erase(id)


func _player(id: int, at: Vector3) -> Dictionary:
	var look := {"flag": "uk", "shape": "ball", "mood": "neutral", "items": []}
	return {"id": id, "name": "Other", "role": "player", "look": look, "p": at, "yaw": 0.0, "s": 1}
