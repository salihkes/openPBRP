# Drives the map screen through its three scales and checks what it shows.
extends SceneTree

const GalaxyMap := preload("res://src/galaxy/galaxy_map.gd")
const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const Model := preload("res://src/galaxy/map_model.gd")
const Players := preload("res://src/galaxy/map_players.gd")
const SceneAxes := preload("res://src/galaxy/scene_axes.gd")
const StarCatalog := preload("res://src/galaxy/star_catalog.gd")
const SpaceMath := preload("res://src/galaxy/space_math.gd")
const SurfaceFrame := preload("res://src/planet/surface_frame.gd")
const Bench := preload("res://tests/galaxy/map_bench.gd")
const Checks := preload("res://tests/support/checks.gd")

const SCREEN_SIZE := Vector2i(1152, 720)
const PANEL_SIZE := Vector2i(900, 560)
const CLOCK := "2026-12-26T12:00:00"
const WATCHDOG_SECONDS := 150.0
const CHECKS := 66
# Latitude and longitude of a player standing in the eastern Mediterranean.
const PLAYER_PLACE := Vector2(41.0, 29.0)
const OTHER_PLACES := [Vector2(51.5, -0.1), Vector2(35.7, 139.7), Vector2(-33.9, 151.2),
		Vector2(30.0, 31.2), Vector2(19.4, -99.1)]
const EARTH_RADIUS := 637.494
const KEPLER_90 := "system:Kepler-90"

var _bench: Bench
var _check := Checks.new()
var _clock := 0.0


func _initialize() -> void:
	_clock = Time.get_unix_time_from_datetime_string(CLOCK)
	_put_players_on_the_globe()
	_bench = Bench.new(self, SCREEN_SIZE, _clock)
	create_timer(WATCHDOG_SECONDS).timeout.connect(_give_up)
	_run.call_deferred()


func _give_up() -> void:
	_check.ok(false, "the map test finished in time")
	_check.finish(self, "galaxy_map", CHECKS)


func _player_position() -> Vector3:
	return SurfaceFrame.direction(PLAYER_PLACE.x, PLAYER_PLACE.y) * EARTH_RADIUS


# A few players in the game session autoload, or in a stand-in for it.
func _put_players_on_the_globe() -> void:
	var game := root.get_node_or_null("Game")
	if game == null:
		game = Node.new()
		game.name = "Game"
		game.set_script(load("res://tests/galaxy/stand_in_game.gd"))
		root.add_child(game)
	var players := {7: {"id": 7, "name": "Tester", "p": _player_position()}}
	for i in OTHER_PLACES.size():
		var place: Vector2 = OTHER_PLACES[i]
		players[20 + i] = {"id": 20 + i, "name": "Ball %d" % i,
				"p": SurfaceFrame.direction(place.x, place.y) * EARTH_RADIUS}
	game.set("players", players)
	game.set("me", players[7])


func _run() -> void:
	_check.ok(not _bench.map.is_open(), "closed until opened")
	_bench.map.open(_player_position())
	_check.ok(_bench.map.is_open(), "open")
	await _bench.settle()
	await _test_globe()
	await _test_solar_system()
	await _test_stars()
	await _test_sky()
	await _test_kepler()
	await _test_input()
	await _test_panel()
	_test_model()
	_check.finish(self, "galaxy_map", CHECKS)


func _press(text: String) -> void:
	_check.ok(_bench.press(text), "button '%s' exists" % text)


func _choose(entry: String) -> void:
	_check.ok(_bench.choose(entry), "list has '%s'" % entry)


# Run with a window, this also leaves a picture of each view in output/galaxy/.
func _save(file_name: String) -> void:
	_check.ok(await _bench.save(file_name), "saved " + file_name)


func _test_globe() -> void:
	_check.ok(_bench.info().begins_with("Earth"), "Earth is selected at first")
	_check.ok(_bench.info().contains("6,378"), "Earth's radius is shown")
	var overlay := _bench.overlay()
	_check.same(overlay.pick(overlay.size * 0.5), Ephemeris.EARTH, "the globe is under the centre")
	_check.same(overlay.players.size(), 6, "players on the globe")
	var listed := Players.listed(root.get_node("Game"), Vector3.ZERO)
	_check.same(listed.filter(func(p: Dictionary) -> bool: return p["you"]).size(), 1, "one is you")
	var walked: Array = Players.listed(root.get_node("Game"), Vector3.LEFT)
	var you: Dictionary = walked.filter(func(p: Dictionary) -> bool: return p["you"])[0]
	_check.same(you["direction"], Vector3.LEFT, "you are marked where you stand")
	var alone := Players.listed(null, Vector3.BACK)
	_check.ok(alone.size() == 1 and alone[0]["you"], "outside a session only this player is marked")
	await _save("1_globe.png")
	for i in 8:
		_bench.press("Zoom out")
	await _bench.settle()
	await _save("1b_earth_and_moon.png")


func _test_solar_system() -> void:
	_press("Solar System")
	await _measure_frames()
	await _bench.settle()
	var view := _bench.map.view
	_check.ok(_bench.info().begins_with("Sun"), "the Sun is selected")
	_check.same(view.focus, Model.SUN, "centred on the Sun")
	_check.near(view.span / SpaceMath.AU_M, 34.9, "span fits Neptune's orbit, AU", 1.0)
	await _save("2_solar_system_true_scale.png")
	_bench.compress_toggle().button_pressed = true
	await _bench.wait_frames(30)
	_check.ok(_bench.overlay().caption.contains("compressed"), "the compressed scale is labelled")
	await _save("2b_solar_system_compressed.png")
	_choose("Saturn")
	_check.ok(_bench.info().contains("Planet of the Sun"), "Saturn's figures are shown")
	_press("Centre view")
	await _bench.settle()
	_check.same(view.focus, "saturn", "centred on Saturn")
	await _save("2c_saturn.png")
	_bench.compress_toggle().button_pressed = false
	_choose("Jupiter")
	_press("Centre view")
	await _bench.settle()
	await _save("2d_jupiter.png")


# Frame rate while the view is flying, when every frame redraws everything.
func _measure_frames() -> void:
	var started := Time.get_ticks_usec()
	var frames := 0
	var undrawn := DisplayServer.get_name() == "headless"
	while Time.get_ticks_usec() - started < 1000000:
		await process_frame
		frames += 1
		undrawn = undrawn or not DisplayServer.window_can_draw()
	var note := " (nothing drawn)" if undrawn else ""
	print("  %d frames in one second of flight%s" % [frames, note])
	_check.ok(undrawn or frames >= 30, "the map keeps up while flying, %d frames" % frames)


func _test_stars() -> void:
	_press("Nearby stars")
	await _bench.settle()
	_check.near(_bench.map.view.galactic_weight(), 1.0, "among the stars", 0.001)
	await _save("3_nearby_stars.png")
	_choose("Sirius")
	_check.ok(_bench.info().contains("8.60"), "Sirius is 8.60 light-years away")
	_press("Kepler field")
	await _bench.settle()
	await _save("3b_kepler_field.png")


# From the Solar System, looking at the galactic centre: the band of the Milky Way
# must cross the view, with the stars of Scorpius and Sagittarius on it.
func _test_sky() -> void:
	_press("Solar System")
	var behind := -SceneAxes.vector(StarCatalog.galactic_center["direction"])
	_bench.map.view.space_turn = Vector2(atan2(behind.x, behind.z), asin(behind.y))
	await _bench.settle()
	var marked := _bench.marked()
	_check.ok(marked.has("star:HIP 80763") and marked.has("star:HIP 90185"),
			"Antares and Kaus Australis are toward the galactic centre")
	_check.ok(not marked.has("star:HIP 24608"), "Capella, at the anticentre, is behind the view")
	await _save("4_toward_galactic_centre.png")


func _test_kepler() -> void:
	_choose("Kepler-90")
	_check.ok(_bench.info().contains("Known planets: 8"), "Kepler-90 has eight planets")
	_press("Centre view")
	await _bench.settle()
	var marked := _bench.marked()
	_check.ok(marked.has(KEPLER_90 + "/h"), "Kepler-90 is open and its planets are marked")
	var sun_spot := _bench.spot(Model.SUN)
	_check.same(_bench.overlay().pick(sun_spot), Model.SUN, "the Sun is a star from there")
	_check.ok(not marked.has("neptune"), "the Sun's planets are not marked from there")
	await _save("3c_kepler_90.png")
	_choose("Kepler-22 b")
	_check.ok(_bench.info().contains("290 days"), "Kepler-22 b takes 290 days")
	_press("Earth")
	await _bench.settle()
	_check.same(_bench.map.view.focus, Ephemeris.EARTH, "back at Earth")
	await _save("1c_back_at_earth.png")


# Mouse events pushed into the panel, as the VR panel does.
func _test_input() -> void:
	var view := _bench.map.view
	var centre := _bench.centre()
	var before := view.globe_turn
	await _bench.drag(centre, centre + Vector2(120.0, 0.0))
	await _bench.settle()
	_check.ok(view.globe_turn.x < before.x, "dragging right turns the globe east")
	var span := view.goal_span
	_bench.click(centre, MOUSE_BUTTON_WHEEL_DOWN)
	await _bench.settle()
	_check.ok(view.goal_span > span, "the wheel zooms out")
	_choose("Sun")
	_bench.click(centre)
	await _bench.wait_frames(5)
	_check.ok(_bench.info().begins_with("Earth"), "a click selects the globe")
	await _save("1d_after_drag.png")
	var closed := [false]
	_bench.map.closed.connect(func() -> void: closed[0] = true)
	_bench.press_action("ui_cancel")
	await _bench.wait_frames(3)
	_check.ok(closed[0] and not _bench.map.is_open(), "Esc closes the map")


# A second, short panel driven by touch as well: pinches, the wheel and a tap.
func _test_panel() -> void:
	var small := Bench.new(self, PANEL_SIZE, _clock)
	small.map.open(_player_position())
	await small.settle()
	var centre := small.centre()
	var view := small.map.view
	var span := view.goal_span
	await small.pinch(centre, 300.0, 100.0)
	_check.near(view.goal_span / span, 3.0, "pinching to a third zooms out three times", 0.01)
	span = view.goal_span
	await small.pinch(centre, 100.0, 200.0)
	_check.near(view.goal_span / span, 0.5, "spreading to double zooms in twice", 0.01)
	span = view.goal_span
	small.click(centre, MOUSE_BUTTON_WHEEL_UP)
	_check.ok(view.goal_span < span, "the wheel zooms in inside a panel")
	_check.ok(small.side().get_global_rect().end.y <= PANEL_SIZE.y + 1.0,
			"the side panel fits a short panel")
	await small.settle()
	_check.ok(small.choose("Sun"), "list has 'Sun'")
	small.click(centre + Vector2(0.0, 5.0))
	await small.wait_frames(5)
	_check.ok(small.info().begins_with("Earth"), "a tap in the panel selects the globe")
	_check.ok(await small.save("5_in_panel.png"), "saved 5_in_panel.png")


# The model the map draws from, on its own: an open system's planets and the compression.
func _test_model() -> void:
	var model := Model.new()
	model.build()
	model.open_system = KEPLER_90
	model.update(_clock, 1.0)
	var planet: Dictionary = model.things[KEPLER_90 + "/h"]
	_check.near(SpaceMath.length(planet["offset"]) / SpaceMath.AU_M, 0.97,
			"Kepler-90 h is about 1 AU from its star", 0.06)
	_check.ok((planet["path"] as PackedVector3Array).size() > 100, "its orbit is drawn")
	var mercury := SpaceMath.length(model.things["mercury"]["offset"]) / SpaceMath.AU_M
	var neptune := SpaceMath.length(model.things["neptune"]["offset"]) / SpaceMath.AU_M
	_check.ok(mercury > 3.0, "compression spreads Mercury out to %.1f AU" % mercury)
	_check.near(neptune, 29.9, "compression leaves Neptune where it is, AU", 0.6)
