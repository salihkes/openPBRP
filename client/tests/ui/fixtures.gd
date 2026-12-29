# What the interface tests share: a fake server, a small catalog and a world with people in it.
extends RefCounted

const FakeNet := preload("res://tests/ui/fake_net.gd")
const FakePacks := preload("res://tests/ui/fake_packs.gd")
const StandIn := preload("res://tests/ui/stand_in_countryball.gd")
const UiTheme := preload("res://src/ui/ui_theme.gd")
const Controls := preload("res://src/core/controls.gd")
const AVATAR_STAGE := "res://src/ui/avatar_stage.gd"
const ITEM_SCENE := "res://content/hats/%s.tscn"
const ITEM_SLOTS := {
	"top_hat": "head", "crown": "head", "monocle": "face", "scarf": "neck",
	"cape": "outerwear", "shirt": "chest", "badge": "decoration", "extra": "extra",
}
const SHAPES := ["ball", "cube", "wide"]
const MOODS := ["neutral", "happy", "sad", "serious", "angry"]
const FLAGS := ["uk", "germany", "italy", "israel", "turkey", "poland", "france", "japan"]
const ME := 7
const STATUS := {"code": 200, "data": {"title": "Test server", "online": 3, "capacity": 100}}
const SERVERS := [
	{"title": "Test server", "description": "The main one", "path": "", "online": 3,
			"capacity": 100, "building": true, "music": ""},
	{"title": "Second", "description": "", "path": "/second", "online": 0,
			"capacity": 50, "building": false, "music": ""},
	{"title": "A server with quite a long name", "description": "", "path": "/third",
			"online": 40, "capacity": 40, "building": false, "music": ""},
]
const SIGNED_OUT := {"code": 401, "data": {}}
const CODES := ["abcd-efgh-1234", "ijkl-mnop-5678", "qrst-uvwx-9012", "yzab-cdef-3456",
		"ghij-klmn-7890", "opqr-stuv-1234", "wxyz-abcd-5678", "efgh-ijkl-9012"]


# Swaps the Net autoload's script for the fake and returns it; the node itself stays.
static func fake_net(tree: SceneTree) -> Node:
	var net := tree.root.get_node("Net")
	net.set_script(FakeNet)
	net.replies = {"/api/status": STATUS, "/api/me": SIGNED_OUT, "/api/flags": flags_reply(),
			"/api/servers": servers_reply(SERVERS)}
	return net


# Swaps the Packs autoload's script for the fake, holding the small catalog, and returns it.
static func fake_packs(tree: SceneTree) -> Node:
	var packs := tree.root.get_node("Packs")
	packs.set_script(FakePacks)
	packs.catalog_entries = catalog()
	return packs


static func catalog() -> Dictionary:
	var entries := {"shapes": {}, "moods": {}, "items": {}}
	for shape: String in SHAPES:
		entries["shapes"][shape] = {"label": shape.capitalize()}
	for mood: String in MOODS:
		entries["moods"][mood] = {"label": mood.capitalize()}
	for item: String in ITEM_SLOTS:
		entries["items"][item] = {"label": item.capitalize(), "slot": ITEM_SLOTS[item],
				"pack": "hats", "scene": ITEM_SCENE % item}
	return entries


static func flags_reply() -> Dictionary:
	var rows := []
	for id in FLAGS:
		rows.append({"id": id, "label": id.capitalize(), "sha256": "0".repeat(64)})
	return {"code": 200, "data": {"flags": rows}}


static func servers_reply(servers: Array) -> Dictionary:
	return {"code": 200, "data": {"servers": servers}}


static func prepare(tree: SceneTree) -> Node:
	Controls.install()
	load(AVATAR_STAGE).avatar_script = StandIn
	fake_packs(tree)
	tree.root.theme = UiTheme.make()
	return fake_net(tree)


static func player(id: int, player_name: String, flag: String) -> Dictionary:
	var look := {"flag": flag, "shape": "ball", "mood": "happy", "items": []}
	return {"id": id, "name": player_name, "role": "player", "look": look,
			"p": Vector3.ZERO, "yaw": 0.0, "s": 1}


static func enter_world(tree: SceneTree) -> void:
	var game := tree.root.get_node("Game")
	game.players = {
		ME: player(ME, "Guest1", "uk"),
		8: player(8, "Reichtangle", "germany"),
		9: player(9, "pasta_lover", "italy"),
	}
	game.me = game.players[ME]
	game.in_world = true


static func settle(tree: SceneTree, frames := 3) -> void:
	for i in frames:
		await tree.process_frame


# The stand-in countryball drawn somewhere under this node.
static func stand_in_under(node: Node) -> Node3D:
	for found in node.find_children("*", "Node3D", true, false):
		if found.get_script() == StandIn:
			return found
	return null
