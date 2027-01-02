# The players, residents and sounds in another game's scene: all where they are on the web.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const SurfaceFrame := preload("res://src/planet/surface_frame.gd")
const SERVICES := "res://src/core/services.gd"
const PLANET := "res://tests/character/planet_stub.gd"
const PLAYERS := "res://src/character/players.gd"
const PLUGINS := "res://src/plugins/plugins.gd"
const SOUNDS := "res://src/sound/sounds.gd"
const SOUND_PACK := "res://src/sound/sound_pack.gd"
const COVERAGE := "res://src/ui/font_coverage.gd"
const FONT := "res://assets/fonts/arimo.ttf"
const THEME_FONT := "gui/theme/custom_font"
const FLAG_FILE := "res://../server/assets/flags/%s.png"
const STAND_INS := {
	"Game": "res://tests/core/stand_in_game.gd",
	"Net": "res://tests/core/stand_in_net.gd",
	"Packs": "res://tests/core/stand_in_packs.gd",
	"Settings": "res://tests/core/stand_in_settings.gd",
}
const UNUSED := ["Identity"]
const RADIUS := 637.494
const SPOT := Vector3.BACK * RADIUS
const HEAD := Vector3.BACK * 0.5
const EYE := SPOT + Vector3(0.0, -6.0, 1.0)
const EAST := PI / 2.0
const ME := 1
const GUEST := 7
const RESIDENT := 3
const LIFE := "life"
const LIFE_HALF := "res://plugins/life/plugin.gd"
const FLAG := "uk"
const GUEST_NAME := "Guest مرحبا"
const ARABIC_FONTS := "font_arabic"
# The floor the resident is set down on, and one on a layer that is not the world's.
const FLOOR_ABOVE := 0.8
const DECOY_ABOVE := 1.2
const REPORTED_ABOVE := 0.3
const SLAB := Vector3(4.0, 0.2, 4.0)
const WALL := Vector3(1.0, 1.0, 1.0)
const WEB_LAYER := 1
const HOST_LAYER := 1 << 18
const HOST_SCALE := 0.564711
const SETTLE := 0.8
const REPORT := 0.1
const STRIDES := 12
const STRIDE := 0.15
const TAG_RANGE := 90.0
const SPEECH := "speech_bubble"
const CLOSE := 0.002
const STAGINGS := 3
const CHECKS_EACH := 22
const CHECKS_BETWEEN := 6
const CHECKS_OF_MEMBERS := 4

var check := Checks.new()
var _services: Script
var _game: Node
var _packs: Node
var _settings: Node
var _stage: Node3D
var _planet: Node3D
var _camera: Camera3D
var _players: Node3D
var _plugins: Node3D
var _sounds: Node3D
var _heard := []
var _has_sounds := false
var _speech_reach := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	# The visit includes a plugin's residents, and plugins are not part of this repository.
	if not FileAccess.file_exists(LIFE_HALF):
		print("SKIPPED: this test plays a visit with the life plugin, which is not here")
		quit(0)
		return
	_services = load(SERVICES)
	_has_sounds = _sound_pack_is_here()
	# Run from a project that is not this game, there are no autoloads to begin with.
	var is_at_home := root.has_node(_services.GAME)
	if is_at_home:
		_has_the_members("the game's own")
	_replace_autoloads()
	_has_the_members("the stand-in")
	# The theme is another game's, so the name tags bring their own font.
	ProjectSettings.set_setting(THEME_FONT, "")
	var web := await _show("as on the web", Transform3D.IDENTITY, WEB_LAYER, true)
	var beside := await _show("beside a moved planet", host_place(), HOST_LAYER, true)
	var apart := await _show("apart from a moved planet", host_place(), HOST_LAYER, false)
	_compare("beside a moved planet", beside, web)
	_compare("apart from a moved planet", apart, web)
	var sound_checks := 6 if _has_sounds else 0
	var expected := STAGINGS * (CHECKS_EACH + sound_checks) + 2 * CHECKS_BETWEEN
	expected += CHECKS_OF_MEMBERS * (2 if is_at_home else 1)
	check.finish(self, "test_guest_scene.gd", expected)


# Where another game puts the planet: turned, shrunk and moved down.
static func host_place() -> Transform3D:
	var turned := Basis(Vector3(0.3, 1.0, 0.2).normalized(), 1.1)
	return Transform3D(turned.scaled(Vector3.ONE * HOST_SCALE), Vector3(0.0, -722.8, 0.0))


# The services hold every member the world's code is said to use of them.
func _has_the_members(whose: String) -> void:
	for path: NodePath in _services.MEMBERS:
		var service := root.get_node(path)
		var missing: Array = _services.MEMBERS[path].filter(
				func(member: String) -> bool: return not _has(service, member))
		check.same(missing, [], "%s %s has what is used of it" % [whose, service.name])


# member is written as its declaration: "signal name(...)", "var name: ..." or "func name(...)".
static func _has(service: Node, member: String) -> bool:
	var kind := member.get_slice(" ", 0)
	var title := member.get_slice(" ", 1).get_slice("(", 0).get_slice(":", 0)
	if kind == "signal":
		return service.has_signal(title)
	return service.has_method(title) if kind == "func" else title in service


func _sound_pack_is_here() -> bool:
	var pack: RefCounted = load(SOUND_PACK).new()
	if not pack.load_table() or not pack.has(SPEECH):
		return false
	_speech_reach = pack.event(SPEECH)["distance"]
	return true


# Plays the same visit with the planet somewhere in the scene and the three nodes added beside
# it or at the root. Returns what was seen, every place in the planet's own metres.
func _show(title: String, place: Transform3D, layer: int, beside: bool) -> Dictionary:
	_replace_autoloads()
	await load(COVERAGE).forget()
	_services.world_layer = layer
	_build(place, layer, beside)
	await physics_frame
	await physics_frame
	check.ok(await _plugins.start({"planet": _planet, "players": _players, "sounds": _sounds}),
			"%s: the plugin the server insists on starts" % title)
	check.same(_game.sent, [[LIFE, "ready", {}]], "%s: it tells the server it is ready" % title)
	await _hears_nothing_until_unlocked(title)
	_arrive()
	await _wait(SETTLE)
	_change_and_speak()
	await _wait(SETTLE * 0.5)
	var seen := await _observe(title)
	await _watch_them_walk(title)
	await _leave(title)
	await _strike()
	return seen


func _strike() -> void:
	_stage.queue_free()
	for node: Node in [_camera, _players, _plugins, _sounds]:
		node.queue_free()
	await process_frame


# The real autoloads go: code that still named one would now reach a freed node.
func _replace_autoloads() -> void:
	for title: String in STAND_INS.keys() + UNUSED:
		var old := root.get_node_or_null(title)
		if old != null:
			root.remove_child(old)
			old.queue_free()
	for title: String in STAND_INS:
		var stand_in: Node = load(STAND_INS[title]).new()
		stand_in.name = title
		root.add_child(stand_in)
	_game = root.get_node("Game")
	_packs = root.get_node("Packs")
	_settings = root.get_node("Settings")
	root.get_node("Net").flags = [FLAG]
	_game.me = {"id": ME, "role": "player"}
	_game.plugins = [LIFE]
	_game.required_plugins = [LIFE]


func _build(place: Transform3D, layer: int, beside: bool) -> void:
	_stage = Node3D.new()
	_stage.transform = place
	root.add_child(_stage)
	_planet = load(PLANET).new()
	_stage.add_child(_planet)
	var up := _resident_up()
	_add_box(SLAB, up * (RADIUS + FLOOR_ABOVE - SLAB.y * 0.5), layer)
	_add_box(SLAB, up * (RADIUS + DECOY_ABOVE - SLAB.y * 0.5), layer ^ (WEB_LAYER | HOST_LAYER))
	_camera = Camera3D.new()
	root.add_child(_camera)
	_camera.look_at_from_position(place * EYE, place * (SPOT + HEAD), place.basis * Vector3.BACK)
	_camera.make_current()
	var home: Node = _stage if beside else root
	_players = load(PLAYERS).new()
	home.add_child(_players)
	_players.setup(_planet)
	_sounds = load(SOUNDS).new()
	home.add_child(_sounds)
	_heard = []
	_sounds.played.connect(func(event: String, _file: String): _heard.append(event))
	_sounds.setup(null, _players, null)
	_plugins = load(PLUGINS).new()
	home.add_child(_plugins)


# A box of the world, placed in the planet's own metres.
func _add_box(size: Vector3, centre: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.collision_layer = layer
	body.collision_mask = 0
	var up := centre.normalized()
	body.transform = Transform3D(SurfaceFrame.basis_along(up, SurfaceFrame.true_north(up)), centre)
	_planet.add_child(body)
	return body


func _resident_up() -> Vector3:
	return (SPOT + SurfaceFrame.true_east(Vector3.BACK) * -3.0).normalized()


func _goal() -> Vector3:
	return (SPOT + SurfaceFrame.true_east(Vector3.BACK) * 2.0).normalized() * RADIUS


func _hears_nothing_until_unlocked(title: String) -> void:
	if not _has_sounds:
		return
	_sounds.play("ui_click")
	await process_frame
	check.ok(_heard.is_empty(), "%s: no sound before the scene says it may start" % title)
	_sounds.unlock()


func _arrive() -> void:
	var look := {"flag": FLAG, "shape": "ball", "mood": "neutral", "items": []}
	var guest := {"id": GUEST, "name": GUEST_NAME, "role": "player", "look": look, "p": SPOT,
			"yaw": 0.0, "s": 1}
	_game.players[GUEST] = guest
	_game.player_joined.emit(guest)
	_game.player_joined.emit(_game.me.merged(guest))
	var goal := _goal()
	_game.players_moved.emit([[GUEST, goal.x, goal.y, goal.z, EAST, 1]])
	var who := [{"n": RESIDENT, "name": "Ada Ward", "flag": FLAG}]
	_game.plugin_received.emit(LIFE, "people", {"who": who})
	_report_resident()


func _report_resident() -> void:
	var at := _resident_up() * (RADIUS + REPORTED_ABOVE)
	_game.plugin_received.emit(LIFE, "bodies", {"m": [[RESIDENT, at.x, at.y, at.z, 0.0, 1]]})


func _change_and_speak() -> void:
	_game.look_changed.emit(GUEST, {"flag": FLAG, "shape": "cube", "mood": "happy", "items": []})
	_game.chat_received.emit(GUEST, GUEST_NAME, "hello")
	_report_resident()
	_game.plugin_received.emit(LIFE, "said", {"n": RESIDENT, "text": "Good day"})


# Only those near the viewer are animated, and walking is a row of hops.
func _watch_them_walk(title: String) -> void:
	var hops := {GUEST: 0, RESIDENT: 0}
	var balls := {GUEST: _players.node_for(GUEST), RESIDENT: _residents().node_for(RESIDENT)}
	for id: int in balls:
		balls[id].hopped.connect(func(_running: bool): hops[id] += 1)
	var east := SurfaceFrame.true_east(Vector3.BACK)
	var starts := {GUEST: _goal(), RESIDENT: _resident_up() * (RADIUS + REPORTED_ABOVE)}
	for i in STRIDES:
		var guest: Vector3 = starts[GUEST] + east * STRIDE * i
		var resident: Vector3 = starts[RESIDENT] + east * STRIDE * i
		_game.players_moved.emit([[GUEST, guest.x, guest.y, guest.z, EAST, 1]])
		var rows := [[RESIDENT, resident.x, resident.y, resident.z, EAST, 1]]
		_game.plugin_received.emit(LIFE, "bodies", {"m": rows})
		await create_timer(REPORT).timeout
	check.ok(hops[GUEST] > 0 and hops[RESIDENT] > 0,
			"%s: the player and the resident hop as they walk by: %s" % [title, hops])


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout
	await process_frame


func _residents() -> Node3D:
	return _plugins.get_node(LIFE).residents


# Where a node of the scene is in the planet's own metres.
func _place(node: Node3D) -> Vector3:
	return _planet.to_local(node.global_position)


func _observe(title: String) -> Dictionary:
	var guest: Node3D = _players.node_for(GUEST)
	var resident: Node3D = _residents().node_for(RESIDENT)
	check.ok(guest != null and _players.get_child_count() == 1,
			"%s: one ball for the one other player, none for the viewer" % title)
	check.ok(resident != null, "%s: the resident is shown" % title)
	if guest == null or resident == null:
		return {}
	var unit := _planet.global_basis.get_scale().x
	var seen := {"guest": _place(guest), "resident": _place(resident)}
	check.ok(seen["guest"].distance_to(_goal()) < CLOSE, "%s: the player is where reported" % title)
	var floor_at := _resident_up() * (RADIUS + FLOOR_ABOVE)
	check.ok(seen["resident"].distance_to(floor_at) < CLOSE,
			"%s: the resident stands on the floor the world's layer has: %s" % [title, seen])
	seen["guest_up"] = _planet.global_basis.inverse() * guest.global_basis.y
	seen["guest_faces"] = _planet.global_basis.inverse() * -guest.global_basis.z
	check.near(guest.global_basis.get_scale().x, unit, "%s: the ball is the planet's size" % title)
	_observe_looks(title, guest, resident, seen)
	_observe_tags(title, guest, unit)
	await _observe_picking(title, guest)
	_observe_sound(title, guest, unit, seen)
	return seen


func _observe_looks(title: String, guest: Node3D, resident: Node3D, seen: Dictionary) -> void:
	check.same([guest.shape_id(), guest.look()["mood"]], ["cube", "happy"],
			"%s: a change of look is shown" % title)
	var balloons := [_balloon(guest), _balloon(resident)]
	check.ok(balloons.all(func(balloon: Node3D): return balloon.seconds_left() > 0.0),
			"%s: both speak" % title)
	seen["balloon"] = balloons[0].scale.x
	check.ok(seen["balloon"] > 1.05, "%s: speech grows with metres away: %s" % [title, seen])
	if FileAccess.file_exists(FLAG_FILE % FLAG):
		var skin: ShaderMaterial = _skin(resident)
		var flag: Texture2D = skin.get_shader_parameter("flag")
		check.ok(flag is ImageTexture, "%s: the flag came from the server's pages" % title)
	else:
		check.ok(true, "%s: no flag files here" % title)


func _observe_tags(title: String, guest: Node3D, unit: float) -> void:
	var tag := _tag(guest)
	check.near(tag.visibility_range_end, TAG_RANGE * unit, "%s: the tag's range is metres" % title)
	check.same(tag.font, load(FONT), "%s: the tag is drawn in the font brought along" % title)
	check.ok(_packs.asked.has(ARABIC_FONTS), "%s: a name in another script gets its font" % title)
	check.same(tag.font.fallbacks.is_empty(), not _packs.has_pack(ARABIC_FONTS),
			"%s: and the font is given to the tag" % title)
	check.ok(tag.visible, "%s: the tag shows" % title)
	_settings.put("show_name_tags", false)
	check.ok(not tag.visible, "%s: and hides when the viewer says so" % title)
	_settings.put("show_name_tags", true)


# A ray of the scene at the ball picks it, and not through a wall of the world.
func _observe_picking(title: String, guest: Node3D) -> void:
	var from := _camera.global_position
	var head := guest.to_global(Vector3.UP * 0.5)
	var aim := from.direction_to(head)
	check.same(_players.pick(from, aim), GUEST, "%s: a ray of the scene picks the ball" % title)
	check.same(_players.pick(from, aim.rotated(_camera.global_basis.y, 0.5)), 0,
			"%s: a ray past it picks nobody" % title)
	var wall := _add_box(WALL, _planet.to_local(from.lerp(head, 0.5)), _services.world_layer)
	await physics_frame
	await physics_frame
	check.same(_players.pick(from, aim), 0, "%s: a ball behind a wall is not picked" % title)
	wall.queue_free()


func _observe_sound(title: String, guest: Node3D, unit: float, seen: Dictionary) -> void:
	if not _has_sounds:
		return
	seen["heard"] = _heard.duplicate()
	check.ok(_heard.has("player_join") and _heard.has(SPEECH),
			"%s: the arrival and the speech are heard: %s" % [title, _heard])
	var busy := _sounds.find_children("*", "AudioStreamPlayer3D", true, false).filter(
			func(voice: AudioStreamPlayer3D): return voice.stream != null)
	check.same(busy.size(), 1, "%s: one sound has a place" % title)
	if busy.is_empty():
		return
	var voice: AudioStreamPlayer3D = busy[0]
	check.ok(voice.global_position.distance_to(guest.global_position) < CLOSE * unit,
			"%s: it sounds where the speaker is in the scene" % title)
	check.near(voice.max_distance, _speech_reach * unit, "%s: it carries as many metres" % title,
			0.001)


func _leave(title: String) -> void:
	_game.players.erase(GUEST)
	_game.player_left.emit(GUEST)
	await process_frame
	check.ok(_players.node_for(GUEST) == null and _players.get_child_count() == 0,
			"%s: the ball leaves with the player" % title)
	if _has_sounds:
		check.ok(_heard.has("player_leave"), "%s: and is heard leaving" % title)


func _compare(title: String, seen: Dictionary, web: Dictionary) -> void:
	for key: String in ["guest", "resident", "guest_up", "guest_faces"]:
		var here: Vector3 = seen.get(key, Vector3.INF)
		var there: Vector3 = web.get(key, Vector3.ZERO)
		check.ok(here.distance_to(there) < CLOSE,
				"%s: %s is as on the web: %s, %s" % [title, key, here, there])
	check.near(seen.get("balloon", 0.0), web.get("balloon", 1.0),
			"%s: the balloon is as large as on the web" % title, 0.01)
	check.same(seen.get("heard"), web.get("heard"), "%s: the same is heard" % title)


func _tag(ball: Node3D) -> Label3D:
	return ball.get_children().filter(func(child: Node): return child is Label3D)[0]


func _balloon(ball: Node3D) -> Node3D:
	return ball.get_children().filter(func(child: Node): return child.has_method("say"))[0]


# The material that carries the flag.
func _skin(ball: Node3D) -> ShaderMaterial:
	for mesh: MeshInstance3D in ball.find_children("*", "MeshInstance3D", true, false):
		if mesh.material_override is ShaderMaterial:
			return mesh.material_override
	return null
