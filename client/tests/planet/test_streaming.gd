# Streams the Earth through a slow stand-in for the network and measures what each frame costs.
extends "res://tests/planet/planet_test.gd"

const Frame := preload("res://src/planet/surface_frame.gd")
const Tiles := preload("res://src/planet/tiles.gd")
const SlowPacks := preload("res://tests/planet/slow_packs.gd")
const FrameProbe := preload("res://tests/planet/frame_probe.gd")
const EARTH := "res://content/earth/earth.tscn"
const EYE_HEIGHT := 1.6
const TOWER_HEIGHT := 60.0
# Too few for the ground to arrive in.
const FRAMES_TO_NOTICE := 3
const UNVISITED := [-33.9, 150.5]
const RUN_SPEED := 8.0
const FRAME := 1.0 / 60.0
const RUN_FRAMES := 1800
const FILES_PER_TILE := 2
const MOST_FIRST_BYTES := 400000
const RUN_REPORT := "streaming: ran %.0f m in %d frames, %d more bytes, " \
	+ "%d frames without the finest ground underfoot, %d patches; %s"
const TRAVEL_REPORT := "streaming: ten far jumps there and back, %d tiles held; %s"
const FAR_PLACES := [[35.7, 139.7], [-33.9, 18.4], [40.7, -74.0], [-34.6, -58.4], [64.1, -21.9],
		[1.3, 103.8],
	[55.75, 37.6], [19.4, -99.1], [-37.8, 144.9], [30.0, 31.2]]

var _planet: Node3D
var _packs: SlowPacks
var _tiles: Tiles
var _probe: FrameProbe


func run() -> void:
	at_least = 8
	_probe = FrameProbe.new()
	root.add_child(_probe)
	root.get_node("Packs").free()
	_packs = SlowPacks.new()
	_packs.name = "Packs"
	root.add_child(_packs)
	_planet = load(EARTH).instantiate()
	root.add_child(_planet)
	_tiles = _planet.get_node("Tiles")
	check.ok(not _tiles.is_local(), "the test streams through the stand-in network")
	await _measure_first_steps()
	await _check_tower()
	await _measure_walk()
	await _measure_travel()
	var most := Tiles.IN_FLIGHT_LIMIT * FILES_PER_TILE
	check.ok(_packs.most_at_once <= most,
			"never more than %d downloads at once (saw %d)" % [most, _packs.most_at_once])


# From nothing to standing at the spawn point.
func _measure_first_steps() -> void:
	_probe.summary()
	var frames := 0
	var base_bytes := 0
	while not _planet.is_surface_ready():
		await _frame()
		frames += 1
		if base_bytes == 0 and _tiles.is_base_loaded():
			base_bytes = _packs.bytes_served
			print("streaming: whole Earth drawable after %d frames, %d bytes"
					% [frames, base_bytes])
		if frames > 3000:
			check.ok(false, "the surface never became ready")
			return
	print("streaming: ready to stand at spawn after %d frames, %d blobs, %d bytes; %s"
			% [frames, _packs.blobs_served, _packs.bytes_served, _probe.summary()])
	check.ok(base_bytes > 0 and base_bytes < MOST_FIRST_BYTES,
			"the first download stays small (%d bytes)" % base_bytes)


# High above ground that has not come yet there is nothing to wait for; on it there is.
func _check_tower() -> void:
	var up := Frame.direction(UNVISITED[0], UNVISITED[1])
	var ground: float = _planet.surface_radius(up)
	_planet.set_viewer(up * (ground + TOWER_HEIGHT))
	await _frames(FRAMES_TO_NOTICE)
	check.ok(_planet.is_surface_ready(), "up on a tower the ground below may still be blurry")
	_planet.set_viewer(up * (ground + EYE_HEIGHT))
	await _frames(FRAMES_TO_NOTICE)
	check.ok(not _planet.is_surface_ready(), "down on the ground it may not")


func _frames(count: int) -> void:
	for i in count:
		await _frame()


# Runs east along the ground from spawn, as a player would.
func _measure_walk() -> void:
	_probe.summary()
	var dir: Vector3 = _planet.spawn_transform().origin.normalized()
	var before := _packs.bytes_served
	var blurry := 0
	for i in RUN_FRAMES:
		dir = Frame.walk(dir, Frame.east(dir), RUN_SPEED * FRAME, _planet.radius)
		_planet.set_viewer(dir * (_planet.surface_radius(dir) + EYE_HEIGHT))
		await _frame()
		if not _planet.is_surface_ready():
			blurry += 1
	print(RUN_REPORT % [RUN_SPEED * FRAME * RUN_FRAMES, RUN_FRAMES, _packs.bytes_served - before,
			blurry, _planet.get_node("Terrain").patch_count(), _probe.summary()])
	check.same(blurry, 0, "frames the player stood ahead of the finest ground")


# Jumps between far cities, then back to each; ground once fetched is never fetched again.
func _measure_travel() -> void:
	_probe.summary()
	for place: Array in FAR_PLACES:
		await _visit(place)
	for place: Array in FAR_PLACES:
		await _visit(place)
	while not _tiles.is_idle():
		await _frame()
	print(TRAVEL_REPORT % [_tiles.held(), _probe.summary()])
	check.same(_packs.blobs_served, _tiles.held() * FILES_PER_TILE, "each tile is fetched once")
	check.ok(_tiles.is_base_loaded(), "the base level is never forgotten")


func _visit(place: Array) -> void:
	var dir := Frame.direction(place[0], place[1])
	for i in 240:
		_planet.set_viewer(dir * (_planet.surface_radius(dir) + 30.0 + i))
		await _frame()


func _frame() -> void:
	await process_frame
