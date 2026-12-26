# Renders snow building up and melting, wet ground after rain and the view from under a roof.
extends SceneTree

const Rig := preload("res://tests/sky/rig.gd")
const Town := preload("res://tests/weather/stand_in_town.gd")
const Scripted := preload("res://tests/weather/scripted_weather.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const PLACE := Vector2(38.0, 27.0)
const START := 1798286400.0
const MINUTE := 60.0
const SETTLE_FRAMES := 45
const SEARCH_REACH := 40.0
const SEARCH_STEP := 4.0
const SHELTER_WAIT := 2.0
const RAINING := 23.0
# Minutes after the start, and the file each moment is saved as.
const MOMENTS := [
	[-1.0, "ground_bare"], [1.0, "ground_snow_1min"], [3.0, "ground_snow_3min"],
	[8.0, "ground_snow_8min"], [10.0, "ground_melt_2min"], [14.5, "ground_melt_wet"],
	[RAINING, "ground_rain"], [29.0, "ground_after_rain"],
]

var _rig := Rig.new()
var _town := Town.new()
var _site := Vector3.BACK


# Run with a window (not --headless) and --rendering-method gl_compatibility.
func _initialize() -> void:
	_rig.planet.focus = Frame.direction(PLACE.x, PLACE.y)
	_site = _dry_site()
	_town.build(_rig.planet, _site)
	root.add_child(_rig)
	_run.call_deferred()


func _run() -> void:
	_rig.weather.use_field(_snow_then_thaw_then_rain())
	for tier: int in Rig.TIER_NAMES:
		var tier_name: String = Rig.TIER_NAMES[tier]
		_rig.set_quality(tier)
		_look(Vector2(15.0, -8.0), 7.0, 318.0, -17.0)
		_rig.place_sun(34.0, 200.0)
		for moment: Array in MOMENTS:
			await _shoot(START + moment[0] * MINUTE, "%s_%s.png" % [moment[1], tier_name])
		_look(Vector2(6.0, -6.0), 1.6, 330.0, -6.0)
		await _shoot(START + 6.0 * MINUTE, "ground_blizzard_%s.png" % tier_name)
		_look(Vector2(0.0, 1.5), 1.7, 355.0, 2.0)
		_rig.clock = START + RAINING * MINUTE
		await create_timer(SHELTER_WAIT).timeout
		await _shoot(START + RAINING * MINUTE, "ground_under_roof_%s.png" % tier_name)
		print("under the roof: shelter %.2f" % _rig.weather.shelter)
	quit(0)


func _snow_then_thaw_then_rain() -> Scripted:
	var scripted := Scripted.new()
	var storm := {"blizzard": 0.6, "wind": 10.0}
	scripted.add(START, Vector4(0.0, 0.0, -5.0, 0.5))
	scripted.add(START + 8.0 * MINUTE, Vector4(0.0, 0.8, -5.0, 0.9), storm)
	scripted.add(START + 20.0 * MINUTE, Vector4(0.0, 0.0, 9.0, 0.05))
	scripted.add(START + 26.0 * MINUTE, Vector4(0.8, 0.0, 10.0, 0.9))
	return scripted


# The ground shader belongs to the planet module; here the overlay the town wears stands in.
func _dress_ground() -> void:
	for mesh: Node in _rig.planet.get_children():
		if mesh is MeshInstance3D:
			mesh.material_overlay = _town.overlay()


func _shoot(clock: float, file: String) -> void:
	_rig.clock = clock
	_rig.weather.settle_ground()
	await _rig.settle(SETTLE_FRAMES)
	_dress_ground()
	await _rig.settle(2)
	var wx: Dictionary = _rig.weather.here
	var state := [file, wx.snow, wx.rain, wx.snow_cover, wx.wetness]
	print("%s: snow %.2f rain %.2f snow_cover %.2f wetness %.2f" % state)
	_rig.snapshot(file)


func _look(at: Vector2, height: float, heading: float, pitch: float) -> void:
	_rig.stand(Rig.offset(_site, _rig.planet.radius, at), height, heading, pitch)


# The highest ground near the focus, so the shapes stand clear of the sea.
func _dry_site() -> Vector3:
	var planet := _rig.planet
	var best := planet.focus
	for here: Vector3 in _rig.nearby(SEARCH_REACH, SEARCH_STEP):
		if planet.surface_radius(here) > planet.surface_radius(best):
			best = here
	return best
