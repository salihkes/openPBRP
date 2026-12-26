# The headset's rig on the round world: upright everywhere, turning about the head, following it.
extends "res://tests/xr/harness.gd"

const SurfaceFrame := preload("res://src/planet/surface_frame.gd")
const RUN := 8.0
const FORWARD := Vector2(0.0, 1.0)
const HEAD := Transform3D(Basis.IDENTITY, Vector3(0.3, 1.6, 0.2))
const SNAP := deg_to_rad(30.0)
const SMOOTH_TURN := 1.75
const SEATED_LIFT := 0.45
const CLOSE := 1e-3

var _sim: Node
var _rig: XROrigin3D


func run() -> void:
	at_least = 28
	_sim = enter_simulated()
	_rig = xr.rig
	_sim.set_head(HEAD)
	_stands_at_the_feet()
	_stays_upright_over_a_pole()
	_stays_upright_round_the_equator()
	_snap_turns_about_the_head()
	_smooth_turns_about_the_head()
	_follows_a_head_that_walks()
	_sits_higher_when_seated()
	_keeps_the_view_through_a_recentre()
	xr.leave()


func _up() -> Vector3:
	return SurfaceFrame.up(Vector3.ZERO, player.global_position)


func _tilt() -> float:
	return _rig.global_basis.y.angle_to(_up())


func _stands_at_the_feet() -> void:
	place(Vector3.BACK, 0.0)
	var above: Vector3 = head().global_position - player.global_position
	check.near(_tilt(), 0.0, "the play space's up is the ground's up", 1e-4)
	check.near(_rig.world_scale, 1.0, "one unit of the play space is one metre")
	check.near(above.dot(_up()), HEAD.origin.y, "the head is its real height above the feet", CLOSE)
	check.near(above.slide(_up()).length(), 0.0, "the player stands under the head", 0.05)
	check.near(_rig.gaze().angle_to(player.view_forward()), 0.0,
			"the player looks where the head does", CLOSE)
	check.ok(player.body.first_person, "the player's own ball is hidden from its eyes")
	check.ok(player.state_bits() & game.IN_VR != 0, "the player reports being in VR")


# Runs ahead with the stick and returns the worst lean and the highest latitude met.
func _run_round(seconds: float) -> Vector2:
	var worst := 0.0
	var north := -INF
	_sim.set_stick("left", FORWARD)
	_sim.set_button("left", Hand.GRIP_INPUT, true)
	for i in roundi(seconds / STEP):
		step()
		worst = maxf(worst, _tilt())
		north = maxf(north, player.global_position.normalized().y)
	_sim.set_stick("left", Vector2.ZERO)
	_sim.set_button("left", Hand.GRIP_INPUT, false)
	step(30)
	return Vector2(worst, north)


func _stays_upright_over_a_pole() -> void:
	place(Vector3(0.0, 0.94, 0.34).normalized(), 0.0)
	var start: Vector3 = player.global_position
	var seen := _run_round(0.5 * planet.RADIUS / RUN)
	check.ok(seen.y > 0.99999, "running north crosses the pole (%.6f)" % seen.y)
	check.ok(_up().z < 0.0 and start.z > 0.0, "and comes down the far side")
	check.near(seen.x, 0.0, "the play space stays upright over the pole", CLOSE)
	check.ok(_rig.global_basis.is_equal_approx(_rig.global_basis.orthonormalized()),
			"and its axes stay square")
	check.near(_rig.gaze().angle_to(player.view_forward()), 0.0,
			"still looking where it runs", CLOSE)


func _stays_upright_round_the_equator() -> void:
	place(Vector3.BACK, PI * 0.5)
	var seen := _run_round(TAU * planet.RADIUS / RUN)
	var at: Vector3 = player.global_position
	check.near(seen.x, 0.0, "the play space stays upright round the equator", CLOSE)
	check.near(at.y, 0.0, "running east stays on the equator", 1.0)
	var off := at.normalized().angle_to(Vector3.BACK)
	check.near(off, 0.0, "and comes back to where it began", 0.02)


func _turned(from: Vector3) -> float:
	return from.signed_angle_to(_rig.gaze(), _up())


func _snap_turns_about_the_head() -> void:
	place(Vector3(0.4, 0.5, 0.7).normalized(), 0.3)
	settings.override("vr_snap_turn", true)
	var at: Vector3 = head().global_position
	var gaze: Vector3 = _rig.gaze()
	_sim.set_stick("right", Vector2.RIGHT)
	step()
	check.near(head().global_position.distance_to(at), 0.0,
			"a snap turn leaves the head in place", CLOSE)
	check.near(_turned(gaze), -SNAP, "and turns the view 30 degrees to the right", CLOSE)
	step(20)
	check.near(_turned(gaze), -SNAP, "a held stick turns only once", CLOSE)
	_sim.set_stick("right", Vector2.ZERO)
	step()
	_sim.set_stick("right", Vector2.LEFT)
	step()
	check.near(_turned(gaze), 0.0, "a snap to the left turns it back", CLOSE)
	_sim.set_stick("right", Vector2.ZERO)
	step()


func _smooth_turns_about_the_head() -> void:
	settings.override("vr_snap_turn", false)
	var at: Vector3 = head().global_position
	var gaze: Vector3 = _rig.gaze()
	_sim.set_stick("right", Vector2.RIGHT)
	step(30)
	_sim.set_stick("right", Vector2.ZERO)
	step()
	check.near(_turned(gaze), -SMOOTH_TURN * 0.5, "a smooth turn goes right at its set rate", 0.01)
	check.near(head().global_position.distance_to(at), 0.0, "and leaves the head in place", CLOSE)
	settings.clear_override("vr_snap_turn")


func _follows_a_head_that_walks() -> void:
	place(Vector3.RIGHT, 0.0)
	var feet: Vector3 = player.global_position
	var origin: Vector3 = _rig.global_position
	var stride := Vector3(0.9, 0.0, -0.6)
	_sim.set_head(HEAD.translated(stride))
	step()
	var walked: Vector3 = head().global_position - (origin + _rig.global_basis * HEAD.origin)
	check.near(walked.distance_to(_rig.global_basis * stride), 0.0,
			"walking across the room moves the view by the same stride", CLOSE)
	step(180)
	var under: Vector3 = head().global_position - player.global_position
	check.near(under.slide(_up()).length(), 0.0, "the player walks to stay under the head", 0.05)
	check.ok(player.global_position.distance_to(feet) > 1.0, "having really moved")
	check.near(_rig.global_position.distance_to(origin), 0.0,
			"while the play space stays where it was", 0.02)
	_sim.set_head(HEAD)
	step(180)


func _sits_higher_when_seated() -> void:
	var before: Vector3 = head().global_position
	settings.override("vr_seated", true)
	step()
	var rise: Vector3 = head().global_position - before
	check.near(rise.dot(_up()), SEATED_LIFT, "sitting lifts the view 0.45 m", CLOSE)
	settings.clear_override("vr_seated")
	step()


func _keeps_the_view_through_a_recentre() -> void:
	var at: Vector3 = head().global_position
	var gaze: Vector3 = _rig.gaze()
	_sim.recentre()
	_sim.set_head(Transform3D(Basis(Vector3.UP, 1.1), Vector3(-0.8, 1.6, 1.3)))
	step()
	check.near(head().global_position.distance_to(at), 0.0,
			"a recentred headset leaves the view where it was", CLOSE)
	check.near(gaze.angle_to(_rig.gaze()), 0.0, "looking the same way", CLOSE)
