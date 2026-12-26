# The real player on a small test world: walking, running, jumping, swimming and teleporting.
extends "res://tests/sound/harness.gd"

const FORWARD := Vector2(0.0, 1.0)

var _planet: Node3D
var _player: Node3D
var _sounds: Node


func run() -> void:
	load("res://src/core/controls.gd").install()
	_planet = load("res://tests/character/planet_stub.gd").new()
	_planet.basin_depth = 4.0
	_planet.basin_direction = Vector3(1.0, 0.0, 0.3).normalized()
	root.add_child(_planet)
	_player = load("res://src/character/player.gd").new()
	root.add_child(_player)
	_player.setup(_planet)
	_player.set_process(false)
	_sounds = add_sounds()
	_sounds.setup(_player, null, null)
	await press_a_key()
	_walks_and_runs()
	_jumps()
	_swims()


func _live(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		_player.advance(STEP)
		_sounds.advance(STEP)


func _place(up: Vector3, above := 0.0) -> void:
	_player.clear_move_override()
	_player.teleport(up * (_planet.surface_radius(up) + above), 0.0)
	_live(1.0)
	heard.clear()


func _walks_and_runs() -> void:
	_place(Vector3.BACK)
	_live(2.0)
	checks.ok(heard.is_empty(), "standing still is silent: %s" % [events()])
	_player.set_move_override(FORWARD, false, false)
	_live(4.0)
	checks.ok(events().count("hop") == 5 and events().size() == 5,
		"four seconds of walking are five hops and nothing else: %s" % [events()])
	heard.clear()
	_player.set_move_override(FORWARD, true, false)
	_live(4.0)
	checks.ok(events().count("hop_run") == 10 and events().size() == 10,
		"four seconds of running are ten quick hops: %s" % [events()])


func _jumps() -> void:
	_place(Vector3.BACK)
	_player.set_move_override(Vector2.ZERO, false, true)
	_live(0.1)
	_player.set_move_override(Vector2.ZERO, false, false)
	_live(1.5)
	checks.same(events(), ["jump", "land"], "a jump is a jump and a landing")
	_player.teleport(Vector3.LEFT * (_planet.surface_radius(Vector3.LEFT) + 30.0), 0.0)
	heard.clear()
	_live(4.0)
	checks.same(events(), ["land"], "a fall from 30 m ends in one landing")


func _swims() -> void:
	var centre: Vector3 = _planet.basin_direction
	_place(centre, 3.0)
	_player.teleport(centre * (_planet.sea_radius + 3.0), 0.0)
	heard.clear()
	_live(3.0)
	checks.same(events(), ["water_enter"], "falling into the sea is one splash")
	heard.clear()
	_player.set_move_override(FORWARD, false, false)
	_live(3.0)
	var strokes := events().count("swim")
	checks.ok(strokes >= 3 and strokes <= 4 and events().size() == strokes,
		"three seconds of swimming are %d strokes and nothing else" % strokes)
	_player.clear_move_override()
	_live(1.0)
	heard.clear()
	_live(3.0)
	checks.ok(heard.is_empty(),
		"floating is silent once the swimmer has drifted to rest: %s" % [events()])
	_player.teleport(Vector3.BACK * _planet.surface_radius(Vector3.BACK), 0.0)
	_live(1.0)
	checks.same(events(), ["teleport"],
		"going home from the water is a teleport alone")
