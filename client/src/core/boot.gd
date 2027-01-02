# The first scene: the choice of server, sign-in, then the required content, then the world.
extends Node

const Controls := preload("res://src/core/controls.gd")
const EngineStart := preload("res://src/core/engine_start.gd")
const UiTheme := preload("res://src/ui/ui_theme.gd")
const WebInput := preload("res://src/ui/web_input.gd")
const ServerList := preload("res://src/ui/server_list.gd")
const Onboarding := preload("res://src/ui/onboarding.gd")
const Loading := preload("res://src/ui/loading.gd")
const World := preload("res://src/world/world.gd")
const Flags := preload("res://src/character/flags.gd")
const LoadingMusic := preload("res://src/sound/loading_music.gd")
const Build := preload("res://src/core/build.gd")
const DESIGN_SIZE := Vector2i(1152, 720)
const NARROWEST := 360.0
const CONTENT_UNTRUSTED := "This server's content list could not be verified."
const CONTENT_FAILED := "The game's content could not be downloaded."
const WORLD_UNREACHABLE := "The world could not be reached."
const UPDATED := "The game was updated. Press Try again to load the new version."
const STATUS := "/api/status"

var _layer: CanvasLayer
var _screen: Control
var _world: Node
var _music := LoadingMusic.new()
var _engine := EngineStart.new()


func _ready() -> void:
	_engine.report()
	Controls.install()
	WebInput.install(get_tree())
	get_tree().root.theme = UiTheme.make()
	get_tree().root.size_changed.connect(_fit_screen)
	_fit_screen()
	_layer = CanvasLayer.new()
	add_child(_layer)
	add_child(_music)
	_show_servers()


# Touch screens get one interface pixel per screen point, so the narrow layouts apply.
func _fit_screen() -> void:
	var window := get_tree().root
	if not DisplayServer.is_touchscreen_available():
		window.content_scale_size = DESIGN_SIZE
		return
	var points := Vector2(window.size) / DisplayServer.screen_get_scale()
	window.content_scale_size = Vector2i(points.max(Vector2(NARROWEST, NARROWEST)))


func _show(screen: Control) -> void:
	if _screen != null:
		_screen.queue_free()
	_screen = screen
	if screen != null:
		_layer.add_child(screen)


func _show_servers() -> void:
	_music.stop()
	var list := ServerList.new()
	list.awaited = _engine.take_heading()
	list.chosen.connect(_visit.bind(list))
	_show(list)


# A server that asks of the engine what only a start of the engine gives is gone to by starting
# the engine again; the list then chooses that server by itself.
func _visit(server: Dictionary, list: ServerList) -> void:
	if _engine.restarts_for(server):
		list.open(server)
		return
	Net.path = server["path"]
	Flags.change_server()
	_music.begin(server["music"])
	_show_onboarding()


func _show_onboarding() -> void:
	var onboarding := Onboarding.new()
	onboarding.other_server_wanted.connect(_show_servers)
	onboarding.signed_in.connect(func(_name): _load_world())
	_show(onboarding)


func _load_world() -> void:
	var loading := Loading.new()
	_show(loading)
	if await _is_outdated():
		loading.retry_requested.connect(_reload_page)
		loading.fail(UPDATED)
		return
	loading.retry_requested.connect(_load_world)
	if not await Packs.prepare():
		loading.fail(CONTENT_UNTRUSTED)
		return
	var ids := Packs.required()
	loading.track(ids)
	if not await Packs.need(ids):
		loading.fail(CONTENT_FAILED)
		return
	var refusal := await _enter_world(loading, ids)
	if refusal != "":
		loading.fail(refusal)
		return
	loading.finish()
	_music.fade_out()
	_show(null)


# True when the server is serving a newer build than this page holds.
func _is_outdated() -> bool:
	var mine := Build.id()
	if mine == "":
		return false
	var status: Dictionary = await Net.api(STATUS)
	var served := str(status["data"].get("build", ""))
	return served != "" and served != mine


func _reload_page() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("window").location.reload()
	else:
		_load_world()


# Returns "" once the player is in the world, otherwise why they are not.
func _enter_world(loading: Loading, ids: Array) -> String:
	_world = World.new()
	_world.map_needed.connect(func(map: String): loading.track(ids + [map]))
	_world.ground_awaited.connect(loading.await_ground)
	_world.left.connect(_on_left)
	add_child(_world)
	if await _world.start():
		return ""
	var refusal: String = _world.refusal
	_world.queue_free()
	_world = null
	return refusal if refusal != "" else WORLD_UNREACHABLE


func _on_left() -> void:
	Game.leave()
	_world.queue_free()
	_world = null
	_show_servers()
