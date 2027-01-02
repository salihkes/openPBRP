# Changing mood, flag, shape or items asks the game to wear the whole new look.
extends "res://tests/ui/ui_test.gd"

const MAX_ITEMS := 6
const PLAIN := {"flag": "", "shape": "ball", "mood": "neutral", "items": []}
const EQUIPPED := 1
const HATS := 2
const AWARDS := 7

var _hud: Control
var _bar: Control
var _card: Control
var _inventory: Control
# The interface's own look helpers, loaded once the autoloads they read are there.
var _looks: Variant


func run() -> void:
	fewest_checks = 42
	_hud = open("res://src/ui/hud.gd")
	_looks = load("res://src/ui/looks.gd")
	await settle()
	_bar = _hud.get_node("Toolbar")
	_card = _hud.get_node("PlayerCard")
	_inventory = _card.get_node("Inventory")
	_reads_looks()
	await _wears_moods()
	await _wears_items()
	await _filters_items()
	await _wears_flags_and_shapes()
	await _shows_other_players()
	await close(_hud)
	await _orders_morphs()


# Answers as the server does: the look comes back to everyone.
func _server_agrees() -> void:
	var look := last_worn()
	game.players[Fixtures.ME]["look"] = look
	game.look_changed.emit(Fixtures.ME, look)


func _tile(id: String) -> Button:
	return part(_inventory, "Tiles").get_node_or_null(id)


func _choose(id: String) -> void:
	_tile(id).pressed.emit()
	_server_agrees()
	await settle(2)


func _reads_looks() -> void:
	var moods: Dictionary = packs.catalog()["moods"]
	checks.same(_looks.clean("nonsense"), PLAIN, "what is no look becomes the plain look")
	checks.same(_looks.label(moods, "happy"), "Happy", "a label comes from the catalog")
	checks.same(_looks.label(moods, "odd_one"), "Odd One", "or from the key, in plain words")
	var look := {"flag": "uk", "shape": "ball", "mood": "happy", "items": ["top_hat"]}
	checks.same(_looks.changed(look, "mood", "sad")["mood"], "sad", "a look takes one change")
	checks.same(look["mood"], "happy", "and the look it came from is left alone")


func _mood_tiles() -> Control:
	return part(_hud.get_node("Moods"), "Tiles")


# Supply the completed pictures that the headless renderer cannot draw.
func _check_previews(tiles: Control) -> void:
	var painter: Node = _hud.get_children().filter(func(n): return n.has_signal("painted"))[0]
	for mood in Fixtures.MOODS:
		var preview := {"flag": "italy", "shape": "wide", "mood": mood, "items": []}
		var picture := GradientTexture1D.new()
		painter.painted.emit(painter.key_of(preview), picture)
		var tile := tiles.get_node(mood)
		var face: TextureRect = tile.find_children("*", "TextureRect", true, false)[0]
		checks.same(face.texture, picture, "%s shows my flag and shape without items" % mood)


func _wears_moods() -> void:
	game.me["look"] = {"flag": "italy", "shape": "wide", "mood": "happy", "items": ["crown"]}
	press(_bar, "Moods")
	await settle()
	var tiles := _mood_tiles()
	checks.same(tiles.get_child_count(), 5, "there is a tile for each mood in the catalog")
	_check_previews(tiles)
	checks.ok(tiles.get_node("happy").button_pressed and not tiles.get_node("sad").button_pressed,
			"the current mood is marked")
	press(tiles, "sad")
	checks.same(last_worn(), {"flag": "italy", "shape": "wide", "mood": "sad", "items": ["crown"]},
			"picking a mood wears the whole look with that mood")
	checks.ok(not _hud.get_node("Moods").visible, "picking a mood closes the menu")
	_server_agrees()
	press(_bar, "Moods")
	checks.ok(_mood_tiles().get_node("sad").button_pressed, "the menu follows the look reported")
	press(_bar, "Moods")
	await settle()


func _wears_items() -> void:
	_hud.show_player_card(Fixtures.ME)
	_card.toggle_inventory()
	await settle()
	checks.same(part(_inventory, "Tiles").get_child_count(), 6, "a page holds six tiles")
	await _choose("top_hat")
	checks.ok(last_worn()["items"] == ["top_hat"] and last_worn()["mood"] == "sad",
			"choosing an item wears it and keeps the rest of the look")
	checks.same(_tile("top_hat").theme_type_variation, "WornTile", "a worn item is marked")
	await _choose("crown")
	checks.same(last_worn()["items"], ["crown"], "an item replaces the one in its slot")
	await _choose("monocle")
	checks.same(last_worn()["items"], ["crown", "monocle"], "items in other slots add up")
	await _choose("crown")
	checks.same(last_worn()["items"], ["monocle"], "choosing a worn item takes it off")
	await _fills_every_slot()


func _fills_every_slot() -> void:
	for id in ["top_hat", "scarf", "cape", "shirt"]:
		await _choose(id)
	press(_inventory, "Next")
	await settle()
	checks.ok(_tile("badge") != null and _tile("scarf") == null, "the next page shows the rest")
	await _choose("badge")
	checks.same(last_worn()["items"].size(), MAX_ITEMS, "a badge can be worn over clothing")
	var before: int = net.sent.size()
	_tile("extra").pressed.emit()
	checks.same(net.sent.size(), before, "a seventh item is not sent")
	checks.ok(part(_inventory, "Status").text.contains("6 things at most"),
			"and the player is told why")
	press(_inventory, "Previous")
	await settle()


# Picks an entry of the filter menu as a player would.
func _show_only(filter: int) -> void:
	var menu: OptionButton = part(_inventory, "Filter")
	menu.select(filter)
	menu.item_selected.emit(filter)
	await settle()


func _filters_items() -> void:
	press(_inventory, "Next")
	await _show_only(HATS)
	checks.ok(_tile("crown") != null and _tile("shirt") == null, "hats start on their first page")
	await _show_only(EQUIPPED)
	checks.same(part(_inventory, "Tiles").get_child_count(), MAX_ITEMS, "all worn items together")
	await _choose("badge")
	checks.ok(_tile("badge") == null, "taking an item off updates the equipped list")
	await _show_only(AWARDS)
	await _choose("badge")


func _wears_flags_and_shapes() -> void:
	press(_inventory, "Flags")
	await settle(4)
	checks.ok(not part(_inventory, "Filter").visible, "items filter only appears for items")
	checks.ok(net.calls.any(func(entry): return entry[0] == "/api/flags"),
			"flags come from the server")
	checks.same(_tile("italy").theme_type_variation, "WornTile", "the flag worn is marked")
	await _choose("germany")
	checks.ok(last_worn()["flag"] == "germany" and last_worn()["items"].size() == MAX_ITEMS,
			"choosing a flag wears it and keeps the items")
	press(_inventory, "Next")
	await settle()
	checks.ok(_tile("france") != null and _tile("japan") != null, "flags are paged six at a time")
	press(_inventory, "Shapes")
	await settle()
	await _choose("cube")
	checks.ok(last_worn()["shape"] == "cube" and last_worn()["flag"] == "germany",
			"choosing a shape wears it and keeps the flag")
	checks.same(part(_card, "Summary").text, "Germany  •  Sad  •  Cube", "the card says the look")
	var shown := Fixtures.stand_in_under(part(_card, "Portrait"))
	checks.same(shown.look, last_worn(), "the portrait wears the look")
	checks.same(shown.mood, "sad", "the portrait shows the mood")


# Morphs are listed as the catalog orders them, and flags it does not know after them.
func _orders_morphs() -> void:
	packs.catalog_entries["morphs"] = {"poland": {"label": "Poland"}, "france": {"label": "France"}}
	_hud = open("res://src/ui/hud.gd")
	_hud.show_player_card(Fixtures.ME)
	_hud.get_node("PlayerCard").toggle_inventory()
	await settle(4)
	var tiles := part(_hud.get_node("PlayerCard/Inventory"), "Tiles").get_children()
	var ids := tiles.map(func(tile: Node) -> String: return tile.name)
	checks.same(ids.slice(0, 3), ["poland", "france", "uk"], "morphs keep the catalog's order")
	await close(_hud)


func _shows_other_players() -> void:
	_hud.show_player_card(8)
	await settle()
	var player_name: Label = part(_card, "PlayerName")
	checks.same(player_name.text, "Reichtangle", "the card names the player")
	checks.ok(not part(_card, "InventoryButton").visible and not _inventory.visible,
			"another player's card has no inventory")
	game.players.erase(8)
	game.player_left.emit(8)
	checks.same(player_name.text, "PLAYER LEFT", "the card says when its player leaves")
	part(_hud.get_node("Corner/Windows/Players"), "Names").get_child(1).pressed.emit()
	checks.same(player_name.text, "pasta_lover", "a name in the player list opens that card")
