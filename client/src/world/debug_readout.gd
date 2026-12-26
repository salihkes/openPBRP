# A small readout for testing: frame rate, build, where the player stands and the weather there.
extends Label

const Frame := preload("res://src/planet/surface_frame.gd")
const Build := preload("res://src/core/build.gd")
const REFRESH := 0.25
const MARGIN := 12.0
const QUALITY_NAMES := ["low", "medium", "high"]
const BACKING := Color(0.0, 0.0, 0.0, 0.55)
const PADDING := 8.0
const LINES := """%d fps  %.1f ms  %d draws
quality %s  build %s
%s
%d players  %s
%.3f N  %.3f E  %.1f m up
cloud %.2f  rain %.2f  snow %.2f  %.1f C
lying: water %.2f  snow %.2f"""

var _planet: Node3D
var _player: Node3D
var _weather: Node
var _since := REFRESH


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(MARGIN, MARGIN)
	var backing := StyleBoxFlat.new()
	backing.bg_color = BACKING
	backing.set_content_margin_all(PADDING)
	add_theme_stylebox_override("normal", backing)


func setup(planet: Node3D, player: Node3D, weather: Node) -> void:
	_planet = planet
	_player = player
	_weather = weather


func toggle() -> void:
	visible = not visible
	_since = REFRESH


func _process(delta: float) -> void:
	if not visible or _planet == null:
		return
	_since += delta
	if _since < REFRESH:
		return
	_since = 0.0
	text = _lines()


func _lines() -> String:
	var fps := maxf(Engine.get_frames_per_second(), 1.0)
	var draws := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	var up := _player.global_position.normalized()
	var place: Vector2 = Frame.coordinates(up)
	var height: float = _player.global_position.length() - _planet.surface_radius(up)
	var here: Dictionary = _weather.here
	var build := Build.id() if Build.id() != "" else "editor"
	return LINES % [
		fps, 1000.0 / fps, draws,
		QUALITY_NAMES[Settings.value("quality")], build,
		RenderingServer.get_video_adapter_name(),
		Game.players.size(), "in VR" if get_viewport().use_xr else "on screen",
		place.x, place.y, height,
		here.get("cover", 0.0), here.get("rain", 0.0), here.get("snow", 0.0),
		here.get("temperature", 0.0),
		here.get("wetness", 0.0), here.get("snow_cover", 0.0),
	]
