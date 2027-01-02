# The playable world: the planet with its sky, water and weather, the players and the interface.
extends Node3D

signal left
# Emitted before the map named by the server is fetched, and once only its ground is awaited.
signal map_needed(id: String)
signal ground_awaited

const Budget := preload("res://src/core/frame_budget.gd")
const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const GalaxyMap := preload("res://src/galaxy/galaxy_map.gd")
const SkySource := preload("res://src/galaxy/sky_source.gd")
const PlanetSky := preload("res://src/sky/sky.gd")
const Weather := preload("res://src/weather/weather.gd")
const Water := preload("res://src/water/water.gd")
const Player := preload("res://src/character/player.gd")
const Players := preload("res://src/character/players.gd")
const CameraRig := preload("res://src/character/camera_rig.gd")
const TouchControls := preload("res://src/character/touch_controls.gd")
const Hud := preload("res://src/ui/hud.gd")
const UiTheme := preload("res://src/ui/ui_theme.gd")
const Xr := preload("res://src/xr/xr.gd")
const Plugins := preload("res://src/plugins/plugins.gd")
const Solids := preload("res://src/core/solids.gd")
const WebSurface := preload("res://src/sky/web_surface.gd")
const Sounds := preload("res://src/sound/sounds.gd")
const DebugReadout := preload("res://src/world/debug_readout.gd")
const MAP_SCENE := "res://content/%s/%s.tscn"
const DETAIL_BY_QUALITY := [0.5, 0.75, 1.0]
const SLOW_INTERVAL := 1.0
const NOTICE_WARN := "warn"
const MAP_FAILED := "This world's map could not be downloaded."
const PLUGIN_FAILED := "This server needs a plugin that could not be loaded."

# Why the server turned us away, when it said.
var refusal := ""

var _planet: Node3D
var _sky_source: SkySource
var _sky: Node3D
var _weather: Node3D
var _water: Node3D
var _player: Node3D
var _players: Node3D
var _rig: Node3D
var _xr: Node3D
var _interface: Control
var _hud: Control
var _map: Control
var _touch: Control
var _sounds: Node
var _readout: Label
var _touch_shown := false
var _since_slow := SLOW_INTERVAL
var _solids_seen := -1


func _process(delta: float) -> void:
	if _planet == null:
		return
	var eye := _eye()
	_planet.set_viewer(eye)
	if _sky == null:
		return
	var clock := Game.clock()
	var sun := _sky_source.sun_direction(clock)
	_sky.sun_direction = sun
	_sky.star_basis = _sky_source.star_basis(clock)
	_sky.set_viewer(eye)
	_weather.sun_direction = sun
	if _solids_seen != Solids.revision:
		# Rain stops at whatever keeps it off: the world's own shapes, and those given since.
		_solids_seen = Solids.revision
		_weather.world_layers = Solids.cover()
	_weather.advance(clock)
	_water.advance(clock, sun)
	_since_slow += delta
	if _since_slow >= SLOW_INTERVAL:
		_since_slow = 0.0
		_update_slowly(clock)


func _unhandled_input(event: InputEvent) -> void:
	if _map == null or _map.is_open() or _hud.is_typing():
		return
	if event.is_action_pressed("toggle_debug"):
		_readout.toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_map"):
		_open_map()
		get_viewport().set_input_as_handled()


# Joins the server and builds the world around the player. False if the server turned us away.
func start() -> bool:
	if not await _join():
		return false
	map_needed.emit(Game.body)
	if not (await Packs.need([Game.body]) and _build_planet()):
		refusal = MAP_FAILED
		Game.leave()
		return false
	Ephemeris.load_data()
	_sky_source = SkySource.new(Packs.catalog())
	ground_awaited.emit()
	await _stand_ready()
	_build_air()
	_build_players()
	await _warm_shaders()
	_build_interface()
	_build_xr()
	_build_sounds()
	if not await _start_plugins():
		refusal = PLUGIN_FAILED
		Game.leave()
		return false
	_player.teleport(Game.me["p"], Game.me["yaw"])
	Game.entered.connect(_on_rejoined)
	Settings.changed.connect(_on_setting_changed)
	return true


# Still behind the loading screen, before anything of the interface shows: the shaders that the
# map's lamps are summed by are made, so that no frame of the world has them to make.
func _warm_shaders() -> void:
	var districts := _planet.get_node_or_null("Districts")
	if districts == null or not WebSurface.is_needed():
		return
	var arrival: Vector3 = Game.me["p"]
	if not arrival.is_finite() or arrival.is_zero_approx():
		arrival = _player.global_position
	await districts.note_shaders_near(arrival)
	await WebSurface.warmed(self)


func _join() -> bool:
	var outcome := []
	var on_entered := func(_welcome): outcome.append(true)
	var on_ended := func(reason):
		refusal = reason
		outcome.append(false)
	Game.entered.connect(on_entered)
	Game.ended.connect(on_ended)
	Game.enter()
	while outcome.is_empty():
		await get_tree().process_frame
	Game.entered.disconnect(on_entered)
	Game.ended.disconnect(on_ended)
	return outcome[0]


# False when the server names a map this client does not have.
func _build_planet() -> bool:
	var path := MAP_SCENE % [Game.body, Game.body]
	if not ResourceLoader.exists(path):
		return false
	_planet = (load(path) as PackedScene).instantiate()
	add_child(_planet)
	_apply_quality()
	_apply_distances()
	return true


func _stand_ready() -> void:
	Budget.is_covered = true
	while not _planet.is_surface_ready():
		await get_tree().process_frame
	Budget.is_covered = false


func _build_air() -> void:
	_weather = Weather.new()
	add_child(_weather)
	_weather.setup(Game.weather_seed, _planet.radius)
	_weather.set_ground(_planet)
	_sky = PlanetSky.new()
	add_child(_sky)
	_sky.setup(_planet.radius, _planet.tall_peaks)
	_sky.set_weather(_weather)
	_sky_source.settle(_sky, _weather)
	_water = Water.new()
	add_child(_water)
	_water.setup(_planet)
	_water.set_weather(_weather)


func _build_players() -> void:
	_player = Player.new()
	add_child(_player)
	_player.setup(_planet)
	_rig = CameraRig.new()
	add_child(_rig)
	_rig.setup(_player, _planet)
	_players = Players.new()
	add_child(_players)
	_players.setup(_planet)
	_weather.set_viewer(_player)
	_water.set_viewer(_rig.camera)


func _build_interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_interface = Control.new()
	_interface.theme = UiTheme.make()
	_interface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interface.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_interface)
	_touch = TouchControls.new()
	_interface.add_child(_touch)
	_touch.setup(_player)
	_hud = Hud.new()
	_interface.add_child(_hud)
	_readout = DebugReadout.new()
	_interface.add_child(_readout)
	_readout.setup(_planet, _player, _weather)
	_map = GalaxyMap.new()
	_map.visible = false
	_interface.add_child(_map)
	_map.closed.connect(_player.clear_move_override)
	_hud.map_requested.connect(_open_map)
	_hud.reconnect_requested.connect(Game.enter)
	_hud.left.connect(left.emit)
	_players.player_clicked.connect(_hud.show_player_card)


func _build_xr() -> void:
	_xr = Xr.new()
	add_child(_xr)
	_xr.setup(_player, _rig, _players, _interface)
	_xr.availability_changed.connect(_hud.set_vr_available)
	_xr.player_pointed.connect(_hud.show_player_card)
	_xr.failed.connect(func(message): Game.notice_received.emit(message, NOTICE_WARN))
	_xr.entered.connect(_on_vr_entered)
	_xr.exited.connect(_on_vr_exited)
	_hud.vr_requested.connect(_xr.enter)
	_hud.set_vr_available(_xr.is_available())


func _build_sounds() -> void:
	_sounds = Sounds.new()
	add_child(_sounds)
	_sounds.setup(_player, _players, _interface, _water)


# False when a plugin the server requires could not start; the others load in the background.
func _start_plugins() -> bool:
	var plugins := Plugins.new()
	add_child(plugins)
	return await plugins.start({
		"planet": _planet,
		"player": _player,
		"players": _players,
		"camera_rig": _rig,
		"interface": _interface,
		"hud": _hud,
		"sounds": _sounds,
	})


# The player stands still while the map covers the world.
func _open_map() -> void:
	_player.set_move_override(Vector2.ZERO, false, false)
	_map.open(_player.global_position.normalized())


func _eye() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		return camera.global_position
	return Game.me.get("p", Vector3.UP * _planet.radius)


func _update_slowly(clock: float) -> void:
	_sky.set_bodies(_sky_source.sky_bodies(clock))
	_sky_source.tend(_sky, clock)
	var here: Dictionary = _weather.here
	_planet.set_terrain_parameter(&"local_rain", here["rain"])
	_planet.set_terrain_parameter(&"ground_wetness", here["wetness"])
	_planet.set_terrain_parameter(&"ground_snow", here["snow_cover"])


# The on-screen stick has no place on the headset's panel.
func _on_vr_entered() -> void:
	_touch_shown = _touch.visible
	_touch.visible = false


func _on_vr_exited() -> void:
	_touch.visible = _touch_shown


func _on_rejoined(_welcome: Dictionary) -> void:
	_player.teleport(Game.me["p"], Game.me["yaw"])


func _on_setting_changed(key: String) -> void:
	if key == "quality":
		_apply_quality()
	elif Settings.PRESETS.has(key):
		_apply_distances()


func _apply_quality() -> void:
	var quality: int = Settings.value("quality")
	_planet.detail = DETAIL_BY_QUALITY[quality]
	_planet.set_terrain_parameter(&"ground_quality", quality)


# How far off the buildings of a map that streams them are fetched and drawn.
func _apply_distances() -> void:
	var districts := _planet.get_node_or_null("Districts")
	if districts == null:
		return
	districts.set_reach("near", Settings.value("detail_download"))
	districts.set_reach("rooms", Settings.value("room_download"))
	var is_limited: bool = Settings.value("draw_limited")
	districts.draw_distance = Settings.value("draw_distance") if is_limited else INF
