# Tests what the world feeds its sky, weather and water, with stand-ins in place of each.
extends SceneTree

const SkySource := preload("res://src/galaxy/sky_source.gd")
const SystemSky := preload("res://src/galaxy/system_sky.gd")
const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const JsonFile := preload("res://src/core/json_file.gd")
const Checks := preload("res://tests/support/checks.gd")

# world.gd names autoloads, so it is loaded once they exist.
const WORLD := "res://src/world/world.gd"
const DESCRIPTION := "res://tests/galaxy/described_sky.json"
const CHECKS := 15
const RADIUS := 1280.0


class StandInPlanet:
	extends Node3D
	var radius := RADIUS

	func set_viewer(_eye: Vector3) -> void:
		pass

	func set_terrain_parameter(_name: StringName, _value: Variant) -> void:
		pass


class StandInSky:
	extends Node3D
	var sun_direction := Vector3.ZERO
	var star_basis := Basis.IDENTITY
	var bodies: Array = []

	func set_viewer(_eye: Vector3) -> void:
		pass

	func set_bodies(given: Array) -> void:
		bodies = given


class StandInWeather:
	extends Node3D
	var sun_direction := Vector3.ZERO
	var here := {"rain": 0.0, "wetness": 0.0, "snow_cover": 0.0}
	var clock := 0.0
	var world_layers := 0

	func advance(at: float) -> void:
		clock = at


class StandInWater:
	extends Node3D
	var sun := Vector3.ZERO

	func advance(_clock: float, toward: Vector3) -> void:
		sun = toward


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var check := Checks.new()
	var described := JsonFile.read(DESCRIPTION)
	check.ok(not described.is_empty(), "the description is read")
	Ephemeris.load_data()
	var earth := await _fed({})
	var clock: float = earth["weather"].clock
	check.ok(clock > 0.0, "the world ran a frame on the game's clock")
	check.same(earth["sky"].sun_direction, Ephemeris.sun_direction(clock), "Earth's sun to the sky")
	check.same(earth["sky"].star_basis, Ephemeris.star_basis(clock), "Earth's stars to the sky")
	check.same(earth["weather"].sun_direction, Ephemeris.sun_direction(clock),
			"Earth's sun to the weather")
	check.same(earth["water"].sun, Ephemeris.sun_direction(clock), "Earth's sun to the water")
	check.ok(is_same(earth["sky"].bodies, Ephemeris.sky_bodies(clock)),
			"the Moon and planets to the sky")
	check.same(earth["sky"].bodies.size(), 6, "six bodies over Earth")
	var other := await _fed({"sky": described})
	var system := SystemSky.new(described)
	clock = other["weather"].clock
	check.same(other["sky"].sun_direction, system.sun_direction(clock),
		"the system's sun to the sky")
	check.same(other["sky"].star_basis, system.star_basis(clock), "the system's stars to the sky")
	check.same(other["weather"].sun_direction, system.sun_direction(clock),
			"the system's sun to the weather")
	check.same(other["water"].sun, system.sun_direction(clock), "the system's sun to the water")
	var names: Array = other["sky"].bodies.map(
			func(entry: Dictionary) -> String: return entry["name"])
	check.same(names, ["Cleveland I", "Cleveland II", "Cleveland IV", "Cleveland V"],
			"the system's planets to the sky")
	check.ok(other["sky"].sun_direction.distance_to(Ephemeris.sun_direction(clock)) > 0.01,
			"and not Earth's sun")
	check.ok(other["sky"].bodies[0]["direction"].distance_to(
			system.sky_bodies(clock)[0]["direction"]) < 1e-6, "in their places")
	for fed: Dictionary in [earth, other]:
		fed["world"].queue_free()
	check.finish(self, "world_sky", CHECKS)


# A world with stand-ins and the sky source a catalog gives it, after it has run two frames.
# The world owns the stand-ins, so it is kept until they have been read.
func _fed(catalog: Dictionary) -> Dictionary:
	var world: Node3D = (load(WORLD) as GDScript).new()
	var parts := {"planet": StandInPlanet.new(), "sky": StandInSky.new(),
		"weather": StandInWeather.new(), "water": StandInWater.new()}
	for key: String in parts.keys():
		world.add_child(parts[key])
		world.set("_" + key, parts[key])
	world.set("_sky_source", SkySource.new(catalog))
	root.add_child(world)
	await process_frame
	await process_frame
	root.remove_child(world)
	parts["world"] = world
	return parts
