# Renders the player in a stand-in world: camera, other players, a wall, water and touch controls.
extends "res://tests/character/render_stage.gd"

const OTHERS := 6
const FIRST_OTHER := 10
const SEA := Color(0.15, 0.4, 0.75, 0.55)
const SUN_FROM := Vector3(4.0, 6.0, -3.0)
const WALL_SIZE := Vector3(8.0, 4.0, 0.4)
const WALL_SIDE := Vector3(-0.2, 0.3, 1.0)
const MARCH_EVERY := 6
const FRAME_RATE := 60.0
const TOOLBAR := 110.0
const LOOKS := [
	{"flag": "uk", "mood": "happy"},
	{"shape": "cube"},
	{"items": ["ushanka", "scarf"]},
	{"shape": "tesseract"},
	{"mood": "angry", "items": ["gentleman_monocle"]},
	{"shape": "triangle"},
]

var _planet: Node3D
var _player: Node3D
var _rig: Node3D
var _touch: Control
var _game: Node


func run() -> void:
	_game = root.get_node("Game")
	_game.me = {"id": 1, "name": "You", "look": {"flag": "uk", "items": ["gentleman_hat"]}}
	_build_world()
	await _go(Vector3.BACK, 0.0, "third_person_equator", 0.8)
	_game.chat_received.emit(1, "You", "Walking on a round world")
	await _go(Vector3.BACK, 0.0, "walking", 0.5, Vector2(0.4, 1.0))
	_rig.zoom_by(0.25)
	await _go(Vector3.UP, 1.0, "third_person_north_pole_far", 1.0, Vector2(0.0, 1.0))
	_rig.zoom_by(4.0)
	await _go(Vector3.DOWN, 2.0, "third_person_south_pole", 1.0, Vector2(0.0, 1.0))
	_rig.first_person = true
	await _go(Vector3.BACK, 0.0, "first_person", 0.6)
	_rig.first_person = false
	await _go(WALL_SIDE.normalized(), 0.0, "camera_against_wall", 0.8)
	await _go(_planet.basin_direction, 0.3, "swimming", 2.5, Vector2(0.0, 0.3))
	_touch.visible = true
	_touch.bottom_inset = TOOLBAR
	await _go(Vector3.BACK, 0.0, "touch_controls", 0.6)


# The stand-in planet has no mesh of its own, so ground and sea are drawn as plain globes.
func _build_world() -> void:
	_planet = add_planet()
	_planet.basin_depth = 4.0
	_planet.basin_direction = Vector3(1.0, 0.0, 0.3).normalized()
	build_stage(_planet.radius - 0.02)
	add_globe(_planet.sea_radius - 0.01, SEA)
	_add_wall()
	_player = part("player").new()
	root.add_child(_player)
	_player.setup(_planet)
	_rig = part("camera_rig").new()
	root.add_child(_rig)
	_rig.setup(_player, _planet)
	var players: Node3D = part("players").new()
	root.add_child(players)
	players.setup(_planet)
	_touch = part("touch_controls").new()
	root.add_child(_touch)
	_touch.setup(_player)


func _add_wall() -> void:
	var up := WALL_SIDE.normalized()
	var north := SurfaceFrame.true_north(up)
	var at: Vector3 = (up * _planet.radius - north * 1.6).normalized()
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = WALL_SIZE
	shape.shape = box
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	(mesh.mesh as BoxMesh).size = WALL_SIZE
	body.add_child(shape)
	body.add_child(mesh)
	root.add_child(body)
	stand(body, at * (_planet.radius + WALL_SIZE.y * 0.5), north)


# Stands the player at a place with company, lets them act for a while and saves what is seen.
func _go(up: Vector3, yaw: float, title: String, seconds: float, move := Vector2.ZERO) -> void:
	_player.teleport(up * (_planet.surface_radius(up) + 0.01), yaw)
	_surround(up)
	light(_player.global_position, SUN_FROM)
	_player.set_move_override(move, false, false)
	for frame in range(1, roundi(seconds * FRAME_RATE) + 1):
		await process_frame
		if frame % MARCH_EVERY == 0:
			_march(up, frame / FRAME_RATE)
	_player.clear_move_override()
	save(shot(), title)


func _surround(up: Vector3) -> void:
	for i in OTHERS:
		_game.player_left.emit(FIRST_OTHER + i)
		_game.player_joined.emit({
			"id": FIRST_OTHER + i,
			"name": "Guest%d" % i,
			"role": "player",
			"look": LOOKS[i],
			"p": _spot(up, i, 0.0),
			"yaw": 0.0,
			"s": 1,
		})
	_game.chat_received.emit(FIRST_OTHER, "Guest0", "Hello from over here!")


# Where the i-th companion stands: in rows ahead of the player, every other one walking on.
func _spot(up: Vector3, i: int, seconds: float) -> Vector3:
	var ahead := SurfaceFrame.true_forward(up, _player.heading())
	var side := ahead.cross(up)
	var forward := 3.0 + i % 3 * 2.0 + seconds * (i % 2)
	var at: Vector3 = up * _planet.radius + ahead * forward + side * (i - 2.5) * 1.6
	return at.normalized() * _planet.surface_radius(at.normalized())


func _march(up: Vector3, seconds: float) -> void:
	var rows := []
	for i in OTHERS:
		var at := _spot(up, i, seconds)
		rows.append([FIRST_OTHER + i, at.x, at.y, at.z, _player.heading(), 1])
	_game.players_moved.emit(rows)
