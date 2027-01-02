# Solid things given to the world: walls, cover for the weather and a view, decks that carry.
extends "res://tests/character/harness.gd"

const Solids := preload("res://src/core/solids.gd")
const Services := preload("res://src/core/services.gd")
const RoofMap := preload("res://src/weather/roof_map.gd")
const GIVER := &"test_solids"
const THEIR_WALLS := 8
const THEIR_COVER := 1 << 19
const FORWARD := Vector2(0.0, 1.0)
const WALL_AHEAD := 6.0
const WALL_DEPTH := 0.5
const DECK_HEIGHT := 2.0
const DECK_HALF := 3.0
const DECK_CEILING := 2.2
# A walker held at the plan's edge is still on it.
const EDGE := 0.05

var _game: Node
var _planet: Node3D
var _player: Node3D


# A platform whose floor and walls are a plan, as solids.gd asks of decks: a square of floor
# DECK_HEIGHT over the ground with a low ceiling, which can be moved and takes its walker along.
class Deck:
	extends RefCounted
	var centre: Vector3
	var east: Vector3
	var north: Vector3
	var up: Vector3
	var has_walker := false
	var asked := 0
	var _left := Vector3.ZERO

	func carry(feet: Vector3) -> Variant:
		asked += 1
		var at := _local(feet)
		has_walker = maxf(absf(at.x), absf(at.z)) <= DECK_HALF + EDGE and at.y > -0.5 \
				and at.y < DECK_CEILING
		if not has_walker:
			return null
		var taken := feet + (centre - _left)
		_left = centre
		return taken

	func walk(_from: Vector3, to: Vector3) -> Dictionary:
		if not has_walker:
			return {}
		_left = centre
		var at := _local(to)
		at.x = clampf(at.x, -DECK_HALF, DECK_HALF)
		at.z = clampf(at.z, -DECK_HALF, DECK_HALF)
		return {
			"feet": _scene(at), "floor": _scene(Vector3(at.x, 0.0, at.z)),
			"ceiling": _scene(Vector3(at.x, DECK_CEILING, at.z)), "up": up,
		}

	func move_to(to: Vector3) -> void:
		if _left == Vector3.ZERO:
			_left = to
		centre = to

	func _local(point: Vector3) -> Vector3:
		var from := point - centre
		return Vector3(from.dot(east), from.dot(up), from.dot(north))

	func _scene(at: Vector3) -> Vector3:
		return centre + east * at.x + up * at.y + north * at.z


func run() -> void:
	at_least = 24
	_game = root.get_node("Game")
	_planet = add_planet()
	_player = add_player(_planet)
	await _stops_at_given_walls()
	await _keeps_cover_for_weather_and_sight()
	_walks_and_rides_decks()
	_forgets_decks_that_are_freed()


func _place(up: Vector3, yaw: float, above := 0.0) -> void:
	_player.clear_move_override()
	_player.teleport(up * (_planet.surface_radius(up) + above), yaw)
	advance(_player, 0.2)


func _stops_at_given_walls() -> void:
	var up := Vector3.BACK
	var north := SurfaceFrame.true_north(up)
	var wall_up: Vector3 = (up * _planet.radius + north * WALL_AHEAD).normalized()
	var wall := add_box(_planet, wall_up, Vector3(8.0, 3.0, WALL_DEPTH))
	wall.collision_layer = THEIR_WALLS
	await settle_physics()
	check.same(Solids.walls(), Services.world_layer, "nothing given: only the world's own layer")
	_place(up, 0.0)
	_player.set_move_override(FORWARD, false, false)
	advance(_player, 4.0)
	var gone: float = (_player.global_position - up * _planet.radius).dot(north)
	check.ok(gone > WALL_AHEAD + 1.0, "a wall on a layer nobody gave is walked through")
	var before := Solids.revision
	Solids.give(GIVER, THEIR_WALLS)
	check.ok(Solids.revision != before, "giving is counted")
	check.same(Solids.walls(), Services.world_layer | THEIR_WALLS, "the given layer is a wall's")
	_place(up, 0.0)
	_player.set_move_override(FORWARD, false, false)
	advance(_player, 4.0)
	gone = (_player.global_position - up * _planet.radius).dot(north)
	check.near(WALL_AHEAD - WALL_DEPTH * 0.5 - gone, _player.RADIUS,
			"once given, it stops a ball's radius from it", 0.08)
	_place(wall_up, 0.0, 6.0)
	advance(_player, 2.0)
	var height: float = _player.global_position.length() - _planet.surface_radius(wall_up)
	check.near(height, 3.0, "and is stood on", 0.01)
	before = Solids.revision
	Solids.take_away(GIVER)
	check.ok(Solids.revision != before, "taking away is counted")
	check.same(Solids.walls(), Services.world_layer, "taken away, the layer is nobody's again")
	_place(up, 0.0)
	_player.set_move_override(FORWARD, false, false)
	advance(_player, 4.0)
	gone = (_player.global_position - up * _planet.radius).dot(north)
	check.ok(gone > WALL_AHEAD + 1.0, "and the wall is walked through again")
	wall.queue_free()
	await settle_physics()


# Cover keeps rain off and stops a view, and nobody walks into it.
func _keeps_cover_for_weather_and_sight() -> void:
	var up := Vector3.BACK
	var north := SurfaceFrame.true_north(up)
	var ahead: Vector3 = (up * _planet.radius + north * WALL_AHEAD).normalized()
	var canopy := add_box(_planet, ahead, Vector3(6.0, 3.0, 6.0))
	canopy.collision_layer = THEIR_COVER
	await settle_physics()
	Solids.give(GIVER, 0, THEIR_COVER)
	check.same(Solids.walls(), Services.world_layer, "cover is no wall")
	check.same(Solids.cover(), Services.world_layer | THEIR_COVER, "cover is what was given")
	_place(up, 0.0)
	_player.set_move_override(FORWARD, false, false)
	advance(_player, 4.0)
	var gone: float = (_player.global_position - up * _planet.radius).dot(north)
	check.ok(gone > WALL_AHEAD + 4.0, "cover is walked through")
	var ground: RefCounted = part("ground").new(_planet)
	var eye: Vector3 = up * (_planet.radius + 1.0)
	var far: Vector3 = eye + north * 20.0
	check.near(ground.clear_distance(eye, far, 4, 0.0), WALL_AHEAD - 3.0,
			"a sight line stops at cover", 0.05)
	var roofs: Node3D = RoofMap.new()
	_planet.add_child(roofs)
	roofs.setup(ShaderMaterial.new())
	var under: Vector3 = ahead * (_planet.surface_radius(ahead) + 1.0)
	roofs.world_layers = Services.world_layer
	for row in RoofMap.CELLS:
		roofs.update(under)
	check.ok(roofs.roof_height() < -0.5, "the world's own layer alone: no roof over the spot")
	roofs.world_layers = Solids.cover()
	roofs.mark_stale()
	for row in RoofMap.CELLS:
		roofs.update(under)
	check.near(roofs.roof_height(), 2.0, "with the cover's layer, the weather's map has its roof",
			0.05)
	roofs.queue_free()
	Solids.take_away(GIVER)
	check.same(Solids.cover(), Services.world_layer, "taken away, nothing of it is left")
	canopy.queue_free()
	await settle_physics()


func _walks_and_rides_decks() -> void:
	var up := Vector3.BACK
	var deck := Deck.new()
	deck.up = up
	deck.north = SurfaceFrame.true_north(up)
	deck.east = SurfaceFrame.true_east(up)
	deck.move_to(_planet.to_global(up * (_planet.radius + DECK_HEIGHT)))
	Solids.give(GIVER, 0, 0, deck)
	check.same(Solids.decks(), [deck], "the decks given are the decks asked")
	_place(up, 0.0)
	check.ok(deck.asked > 0 and not deck.has_walker, "the decks are asked after a walker below")
	_player.set_move_override(FORWARD, true, false)
	advance(_player, 2.0)
	var north_gone: float = _player.global_position.dot(deck.north)
	check.ok(north_gone > DECK_HALF + 2.0, "who walks under them as over open ground")
	_place(up, 0.0, DECK_HEIGHT + 0.5)
	advance(_player, 1.0)
	check.ok(deck.has_walker, "a walker on the decks is theirs")
	check.near(_player.global_position.length(), _planet.radius + DECK_HEIGHT,
			"and stands on their floor", 0.001)
	check.ok(_player.state_bits() & _game.ON_FLOOR != 0, "on the floor")
	_player.set_move_override(FORWARD, true, false)
	advance(_player, 3.0)
	north_gone = _player.global_position.dot(deck.north)
	check.near(north_gone, DECK_HALF, "the plan's edge stops a step, where no shape is", 0.01)
	check.near(_player.global_position.length(), _planet.radius + DECK_HEIGHT,
			"and the floor holds there", 0.01)
	_player.set_move_override(Vector2.ZERO, false, true)
	var highest := 0.0
	for i in 60:
		_player.advance(STEP)
		highest = maxf(highest, _player.global_position.length() - _planet.radius - DECK_HEIGHT)
	check.near(highest, DECK_CEILING - _player.BODY_HEIGHT, "a jump ends at the decks' ceiling",
			0.1)
	_player.clear_move_override()
	advance(_player, 1.0)
	var before: Vector3 = _player.global_position
	var lift := up * 0.05 + deck.east * 0.02
	for i in 60:
		deck.move_to(deck.centre + lift)
		_player.advance(STEP)
	var off: float = (_player.global_position - before).distance_to(lift * 60.0)
	check.ok(off < 0.02, "decks that move take who stands on them: %.3f m off" % off)
	check.ok(_player.state_bits() & _game.ON_FLOOR != 0, "still on their floor")
	Solids.take_away(GIVER)
	advance(_player, 3.0)
	check.near(_player.global_position.length(), _planet.surface_radius(up),
			"taken away, the walker falls to the ground", 0.01)


func _forgets_decks_that_are_freed() -> void:
	var holder := Node.new()
	Solids.give(GIVER, 0, 0, holder)
	check.same(Solids.decks().size(), 1, "decks are kept while they live")
	holder.free()
	check.same(Solids.decks().size(), 0, "and not asked once freed")
	Solids.take_away(GIVER)
