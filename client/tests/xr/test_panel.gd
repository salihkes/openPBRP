# The interface on its floating panel: moved there and back, and worked with the laser.
extends "res://tests/xr/harness.gd"

const GUEST := 10
const PIXELS := Vector2i(960, 600)
const METRES := Vector2(1.4, 0.875)
const DISTANCE := 1.8
const EMPTY_PIXEL := Vector2(700, 300)
const LOW_EMPTY_PIXEL := Vector2(700, 480)
const HALF_BALL := 0.45
const FORWARD := Vector2(0.0, 1.0)
const CLOSE := 1e-3
const UPRIGHT := 1e-4

var _sim: Node
var _panel: Node3D
var _pointed := []
var _buzzes := [0]


func run() -> void:
	at_least = 40
	var home := interface.get_parent()
	var index := interface.get_index()
	var size := interface.size
	xr.player_pointed.connect(func(id): _pointed.append(id))
	_sim = enter_simulated()
	_panel = xr.panel
	xr.rig.right.buzzed.connect(func(): _buzzes[0] += 1)
	place(Vector3.BACK, 0.0)
	await settle()
	_hosts_the_interface()
	_floats_before_the_head()
	_clicks_a_button()
	_lets_go_off_the_button()
	_scrolls_with_the_stick()
	_points_through_the_gaps()
	_is_carried_by_the_grip()
	_hides_and_returns()
	_focuses_the_chat_line()
	xr.leave()
	check.same(interface.get_parent(), home, "leaving puts the interface back under its parent")
	check.same(interface.get_index(), index, "at the same place among its siblings")
	await settle()
	check.same(interface.size, size, "filling the window again")


func _up() -> Vector3:
	return player.global_position.normalized()


func _hand() -> Node3D:
	return xr.rig.right


func _hosts_the_interface() -> void:
	var quad: MeshInstance3D = _panel.find_children("*", "MeshInstance3D", true, false)[0]
	var paint: StandardMaterial3D = quad.material_override
	check.same(interface.get_parent(), _panel.viewport, "the interface moves onto the panel")
	check.same(_panel.viewport.size, PIXELS, "which is 960 by 600 pixels")
	check.same(interface.size, Vector2(PIXELS), "and the interface fills it")
	check.same(quad.mesh.size, METRES, "on a quad 1.4 by 0.875 metres")
	check.same(paint.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED, "drawn unshaded")


func _floats_before_the_head() -> void:
	var away: Vector3 = _panel.global_position - head().global_position
	var level := away.slide(_up())
	check.near(level.length(), DISTANCE, "the panel floats 1.8 m ahead of the head", CLOSE)
	check.ok(level.normalized().dot(xr.rig.gaze()) > 0.999, "the way the head looks")
	check.near(_panel.global_basis.y.angle_to(_up()), 0.0, "upright on the round ground", UPRIGHT)
	check.ok(_panel.global_basis.z.dot(away) < 0.0, "facing the head")
	_sim.set_stick("left", FORWARD)
	step(120)
	_sim.set_stick("left", Vector2.ZERO)
	step(30)
	var later: Vector3 = _panel.global_position - head().global_position
	check.near(later.length(), away.length(), "it comes along when the player walks", CLOSE)
	check.near(_panel.global_basis.y.angle_to(_up()), 0.0, "and stays upright there", UPRIGHT)


func _clicks_a_button() -> void:
	var before: int = _buzzes[0]
	var centre: Vector2 = interface.button.get_global_rect().get_center()
	point_at(_panel, centre)
	step(AIM_FRAMES)
	check.same(_panel.viewport.gui_get_hovered_control(), interface.button,
			"the laser's pixel is over the button it points at")
	check.near(_panel.pixel.distance_to(centre), 0.0, "to within a pixel", 1.0)
	check.ok(laser_cursor().visible, "a cursor shows where the laser lands")
	var landing: Vector3 = laser_cursor().global_position
	check.near(landing.distance_to(_panel.point_of(_panel.pixel)), 0.0, "on the panel", 0.01)
	click(_panel, interface.button)
	check.same(interface.presses, 1, "pulling the trigger presses the button once")
	check.same(_buzzes[0], before + 1, "with one buzz of the hand")


func _lets_go_off_the_button() -> void:
	point_at(_panel, interface.button.get_global_rect().get_center())
	_sim.set_button("right", Hand.TRIGGER_INPUT, true)
	step()
	point_at(_panel, EMPTY_PIXEL)
	step(AIM_FRAMES)
	_sim.set_button("right", Hand.TRIGGER_INPUT, false)
	step()
	check.same(interface.presses, 1, "a press dragged off the button and let go does nothing")


func _scrolls_with_the_stick() -> void:
	point_at(_panel, interface.list.get_global_rect().get_center())
	step(AIM_FRAMES)
	_sim.set_stick("right", Vector2(0.0, -1.0))
	step(30)
	check.ok(interface.list.scroll_vertical > 0, "the right stick scrolls what the laser is on")
	check.ok(xr.pointer.uses_stick, "and says the stick is taken")
	var gaze: Vector3 = xr.rig.gaze()
	_sim.set_stick("right", Vector2(0.9, -1.0))
	step(5)
	check.near(gaze.angle_to(xr.rig.gaze()), 0.0, "so scrolling does not turn the view", UPRIGHT)
	_sim.set_stick("right", Vector2.ZERO)
	step()


func _points_through_the_gaps() -> void:
	game.player_joined.emit({"id": GUEST, "name": "Guest", "role": "player", "look": {},
			"p": _ground_behind(LOW_EMPTY_PIXEL), "yaw": 0.0, "s": 1})
	var ball: Node3D = players.node_for(GUEST)
	_sim.aim_hand("right", ball.global_position + _up() * ball.height() * 0.5)
	step(AIM_FRAMES)
	check.ok(_panel.meet(_hand().global_position, -_hand().global_basis.z) > 0.0,
			"a laser through the panel")
	check.ok(not _panel.is_solid(), "finds an empty part of it is not in the way")
	check.ok(not laser_cursor().visible, "and shows no cursor")
	tap("right", Hand.TRIGGER_INPUT)
	check.same(_pointed, [GUEST], "the trigger on another player's ball points them out")
	_sim.aim_hand("right", _hand().global_position + _up())
	step()
	tap("right", Hand.TRIGGER_INPUT)
	check.same(_pointed, [GUEST], "the trigger on the empty sky points nobody out")


# Where someone must stand for the laser to reach them through a pixel of the panel.
func _ground_behind(pixel: Vector2) -> Vector3:
	var from: Vector3 = _hand().global_position
	var along: Vector3 = (_panel.point_of(pixel) - from).normalized()
	var reach := 2.0
	while (from + along * reach).length() - planet.RADIUS > HALF_BALL and reach < 60.0:
		reach += 0.05
	return (from + along * reach).normalized() * planet.RADIUS


func _is_carried_by_the_grip() -> void:
	var eyes: Vector3 = head().global_position
	point_at(_panel, EMPTY_PIXEL)
	_sim.set_button("right", Hand.GRIP_INPUT, true)
	step()
	var aside: Vector3 = _panel.global_position + _panel.global_basis.x * 1.2 + _up() * 0.3
	_sim.aim_hand("right", aside)
	step(2)
	_sim.set_button("right", Hand.GRIP_INPUT, false)
	step()
	var along: Vector3 = (aside - _hand().global_position).normalized()
	var off_ray := (_panel.global_position - _hand().global_position).cross(along).length()
	check.near(off_ray, 0.0, "grip carries the panel on the end of the laser", 0.01)
	check.near(_panel.global_basis.y.angle_to(_up()), 0.0, "still upright", UPRIGHT)
	check.ok(_panel.global_basis.z.dot(eyes - _panel.global_position) > 0.0,
			"still facing the head")
	var held: Vector3 = _panel.global_position
	step(5)
	check.near(_panel.global_position.distance_to(held), 0.0,
			"and it stays where it was let go", UPRIGHT)


func _hides_and_returns() -> void:
	tap("left", Hand.UPPER_INPUT)
	check.ok(not _panel.visible, "Y hides the panel")
	check.same(_panel.viewport.render_target_update_mode, SubViewport.UPDATE_DISABLED,
			"which then stops being drawn")
	tap("left", Hand.UPPER_INPUT)
	var away: Vector3 = _panel.global_position - head().global_position
	check.ok(_panel.visible, "Y again shows it")
	check.ok(away.normalized().dot(xr.rig.gaze()) > 0.99, "back in front of the head")


func _focuses_the_chat_line() -> void:
	click(_panel, interface.chat)
	check.ok(interface.chat.has_focus(), "the trigger on the chat line gives it the focus")
	check.ok(xr.keyboard.visible, "and brings up the keyboard")
	check.ok(not interface.chat.virtual_keyboard_enabled, "without the browser's own keyboard")
