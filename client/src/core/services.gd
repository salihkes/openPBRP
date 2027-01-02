# Where the game's shared services are found, and the values the whole world agrees on.
extends RefCounted

const GAME := ^"/root/Game"
const NET := ^"/root/Net"
const PACKS := ^"/root/Packs"
# This one may be left out of another game's scene: name tags then show, at medium quality.
const SETTINGS := ^"/root/Settings"
# All that the world's code uses of each. Another game's scene cannot declare the autoloads:
# it puts nodes of its own with these members at the paths before it adds any of this code.
const MEMBERS := {
	GAME: [
		"signal entered(welcome: Dictionary)",
		"signal ended(reason: String)",
		"signal player_joined(player: Dictionary)  # a player as in players",
		"signal player_left(id: int)",
		"signal players_moved(rows: Array)  # [id, x, y, z, yaw, s] each, the viewer's left out",
		"signal look_changed(id: int, look: Dictionary)",
		"signal chat_received(id: int, speaker: String, text: String)",
		"signal notice_received(text: String, kind: String)",
		"signal plugin_received(id: String, message: String, data: Dictionary)",
		"var me: Dictionary  # the viewer's own player, or {}; its id an int, its role a String",
		"var players: Dictionary  # by id, an int: {id: int, name: String, look: Dictionary,"
		+ " p: Vector3 in metres from the planet's centre, +Y its north pole, yaw: float, s: int}",
		"var plugins: Array  # the ids of the plugins the server runs",
		"var required_plugins: Array  # those of them nobody may stay without",
		"func clock() -> float  # seconds since 1970 as the server counts them",
		"func send_plugin(id: String, message: String, data: Dictionary) -> void",
		"func wear(look: Dictionary) -> void  # asks the server to change the viewer's own look",
	],
	PACKS: [
		"func catalog() -> Dictionary  # the catalog of the server's manifest",
		"func has_pack(id: String) -> bool",
		"func need(ids: Array) -> bool  # awaited: every one of the packs is mounted",
		"func verified(path: String, sha: String) -> PackedByteArray  # awaited: a file of the"
		+ " server, empty unless its SHA-256 is sha",
		"func is_local() -> bool  # the content is in this machine's project folder",
		"func blob(sha: String, extension: String) -> PackedByteArray  # awaited",
	],
	NET: [
		"func api(path: String) -> Dictionary  # awaited: {code: int, data: Dictionary,"
		+ " retry_after}",
	],
	SETTINGS: [
		"signal changed(key: String)",
		"func value(key: String) -> Variant  # of show_name_tags, a bool, quality, 0 to 2,"
		+ " players_limited, a bool, players_distance, metres, and lamps_near, a bool or null",
	],
}
# The bits of a player's state, s.
const ON_FLOOR := 1
const RUNNING := 2
const SWIMMING := 4
const IN_VR := 8
# The group of whatever lays controls of its own over the picture; each has covers(point).
const SCREEN_CONTROLS := "touch_controls"

# The physics layers the world's solid shapes answer on. A host that moves them to a layer of
# its own sets this once, before anything here is built.
static var world_layer := 1


static func game() -> Node:
	return _root().get_node(GAME)


static func net() -> Node:
	return _root().get_node(NET)


static func packs() -> Node:
	return _root().get_node(PACKS)


# null where nobody keeps settings.
static func settings() -> Node:
	return _root().get_node_or_null(SETTINGS)


static func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root
