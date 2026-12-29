# Every screen of the interface builds, fills the screen and opens each of its parts.
extends "res://tests/ui/ui_test.gd"

const JsonFile := preload("res://src/core/json_file.gd")
const PASSWORD := "correct horse battery"
const SOURCE := "https://example.org/source"
const LONGER_THAN_PROMPT := 0.6
const LOST := "The connection has been lost.\nThank you for playing %s.\nSee you soon!"


func run() -> void:
	fewest_checks = 48
	await _onboarding()
	await _loading()
	await _hud()


func _onboarding() -> void:
	var screen := open("res://src/ui/onboarding.gd")
	await settle(5)
	checks.same(screen.size, screen.get_viewport_rect().size, "onboarding fills the screen")
	checks.ok(part(screen, "ServerRow") != null, "welcome shows the server row")
	checks.ok(part(screen, "Logo") != null, "welcome shows the logo")
	press(screen, "Recover account")
	checks.ok(part(screen, "code") != null, "the recovery form opens")
	press(screen, "Back to sign in")
	press(screen, "Create an account")
	net.replies["/api/register"] = {"code": 200, "data": {"recovery_codes": Fixtures.CODES}}
	type(screen, "name", "New_Ball")
	type(screen, "password", PASSWORD)
	type(screen, "again", PASSWORD)
	press(screen, "Create account")
	await settle(4)
	checks.same(part(screen, "Codes").text.count("\n"), 7, "eight codes are listed")
	await close(screen)


func _loading() -> void:
	var screen := open("res://src/ui/loading.gd")
	await settle()
	checks.same(screen.size, screen.get_viewport_rect().size, "loading fills the screen")
	packs.sizes = {"earth": 900, "countryball": 100}
	screen.track(["earth", "countryball"])
	packs.download_progress.emit("earth", 450, 900)
	checks.near(part(screen, "Bar").value, 45.0, "the bar shows the bytes fetched of all packs")
	packs.download_progress.emit("stranger", 5, 10)
	checks.near(part(screen, "Bar").value, 45.0, "a pack that is not tracked moves nothing")
	packs.download_finished.emit("earth")
	checks.same(part(screen, "Count").text, "1 / 2 ready", "finished packs are counted")
	var retried := [false]
	screen.retry_requested.connect(func(): retried[0] = true)
	screen.fail("That did not work.")
	var again: Button = part(screen, "Try again")
	checks.ok(again.visible, "a failure offers to try again")
	checks.same(part(screen, "Detail").text, "That did not work.", "a failure says why")
	again.pressed.emit()
	checks.ok(retried[0] and not again.visible, "try again asks for a retry and hides")
	screen.finish()
	checks.ok(not screen.visible, "loading hides when finished")
	packs.sizes = {}
	await close(screen)


func _hud() -> void:
	var hud := open("res://src/ui/hud.gd")
	var bar := hud.get_node("Toolbar")
	await settle()
	checks.same(hud.size, hud.get_viewport_rect().size, "the HUD fills the screen")
	checks.ok(not hud.get_node("ChatHistory").visible, "the chat history starts closed")
	for button in ["History", "Moods", "Card", "Players", "Help"]:
		press(bar, button)
		await settle()
	checks.ok(hud.get_node("Help").visible, "help opens")
	press(hud.get_node("Help"), "Settings")
	await settle()
	checks.ok(hud.get_node("Settings").visible, "settings opens from help")
	checks.ok(not hud.get_node("Help").visible, "and takes help's place")
	hud.get_node("Settings").close.pressed.emit()
	hud.show_player_card(Fixtures.ME)
	hud.get_node("PlayerCard").toggle_inventory()
	for tab in ["Flags", "Shapes", "Items"]:
		press(hud.get_node("PlayerCard/Inventory"), tab)
		await settle(4)
	hud.show_player_card(8)
	checks.ok(not part(hud, "EnterVR").visible, "no VR button without VR")
	hud.set_vr_available(true)
	checks.ok(part(hud, "EnterVR").visible, "the VR button shows when VR is there")
	packs.download_progress.emit("galaxy", 0, 10)
	await create_timer(LONGER_THAN_PROMPT).timeout
	packs.download_progress.emit("galaxy", 5, 10)
	checks.ok(part(hud, "Downloads").visible, "a download that takes time shows its card")
	packs.download_finished.emit("galaxy")
	checks.ok(not part(hud, "Downloads").visible, "the card leaves when done")
	_offers_the_source(hud.get_node("Help"))
	await _player_list(hud)
	await _hud_signals(hud)
	await close(hud)
	await _places()


# A server with places to go to: its home button offers them, and its pads open windows.
func _places() -> void:
	game.locations = [{"id": "town", "title": "Town"}, {"id": "harbour", "title": "Harbour"}]
	var hud := open("res://src/ui/hud.gd")
	await settle()
	var teleport: Control = hud.get_node("Teleport")
	checks.same(part(hud, "Home").tooltip_text, "Teleport", "the home button is named for it")
	net.sent.clear()
	press(hud.get_node("Toolbar"), "Home")
	checks.ok(teleport.visible and net.sent.is_empty(), "it opens the list of places")
	press(teleport, "harbour")
	checks.same(net.sent.back(), ["chat", {"text": "/home harbour"}], "choosing one goes there")
	checks.ok(not teleport.visible, "and closes the list")
	game.window_opened.emit("help")
	checks.ok(hud.get_node("Help").visible, "a pad can open the help window")
	hud.get_node("Help").close.pressed.emit()
	game.window_opened.emit("inventory")
	checks.ok(hud.get_node("PlayerCard/Inventory").visible, "and the inventory")
	await close(hud)
	game.locations = []


# The source address this machine's identity file names, or "" when it names none.
func _stated_source() -> String:
	var identity := root.get_node("Identity")
	var personal := FileAccess.file_exists(identity.PERSONAL)
	return JsonFile.read(identity.PERSONAL if personal else identity.TEMPLATE).get("source", "")


func _offers_the_source(help: Control) -> void:
	var source: Button = part(help, "Source")
	var opened := []
	help.open_address = opened.append
	checks.same(source.visible, _stated_source() != "", "the source shows when identity names one")
	checks.same(JsonFile.read("res://data/identity.example.json").get("source", "").left(8),
			"https://", "the shipped identity names a source address")
	help.show_source(SOURCE)
	checks.ok(source.visible, "with an address there is a Source button")
	checks.ok(source.tooltip_text.contains("GNU AGPL"), "its tip names the licence")
	source.pressed.emit()
	checks.same(opened, [SOURCE], "pressing it opens the source's address")
	help.show_source("")
	checks.ok(not source.visible, "with no address there is no button")
	help.show_source(_stated_source())


func _player_list(hud: Control) -> void:
	var list: Control = hud.get_node("Corner/Windows/Players")
	list.hide()
	press_key(KEY_TAB)
	checks.ok(list.visible, "the players key opens the player list")
	var help_base: Script = hud.get_node("Help").get_script().get_base_script()
	checks.same(list.get_script().get_base_script(), help_base,
			"the player list is built on the same window as the other windows")
	checks.same(list.title.text, "PLAYERS", "the player list is titled PLAYERS")
	checks.same(part(list, "Count").text, "3 online", "it says how many are online")
	var rows := part(list, "Names").get_children()
	var names := rows.map(func(row): return row.text)
	checks.same(names, ["Guest1", "pasta_lover", "Reichtangle"], "names are listed in order")
	checks.ok(rows.all(func(row): return row.theme_type_variation == "ListButton"),
			"names are rows in the shared list style")
	checks.ok(rows.all(func(row): return row.size.y >= 44.0), "each name is tall enough to touch")
	var newcomer := Fixtures.player(10, "Aaron", "poland")
	game.players[10] = newcomer
	game.player_joined.emit(newcomer)
	checks.same(part(list, "Count").text, "4 online", "the count follows who joins")
	checks.same(part(list, "Names").get_child(0).text, "Aaron", "and so do the names")
	game.players.erase(10)
	game.player_left.emit(10)
	press(hud.get_node("Toolbar"), "Players")
	checks.ok(not list.visible, "the players button closes the list again")
	press(hud.get_node("Toolbar"), "Players")
	await settle()
	list.close.pressed.emit()
	checks.ok(not list.visible, "the close button closes the player list")


func _hud_signals(hud: Control) -> void:
	var heard := []
	hud.map_requested.connect(heard.append.bind("map"))
	hud.vr_requested.connect(heard.append.bind("vr"))
	hud.reconnect_requested.connect(heard.append.bind("reconnect"))
	press(hud.get_node("Toolbar"), "Map")
	press(hud, "EnterVR")
	press(hud.get_node("Toolbar"), "Home")
	checks.same(part(hud, "Home").tooltip_text, "Go home", "with nowhere else to go it is home")
	checks.same(net.sent.back(), ["chat", {"text": "/home"}], "home sends the /home command")
	var notice: Control = hud.get_node("Notice")
	var answer: Button = part(notice, "Answer")
	var message: Label = part(notice, "Message")
	game.notice_received.emit("Server restarts in five minutes.", "info")
	checks.ok(notice.visible and answer.text == "Okay", "a server notice opens")
	answer.pressed.emit()
	checks.ok(not notice.visible, "okay closes the notice")
	game.notice_received.emit("You were removed.", "kick")
	checks.ok(not notice.visible, "a kick waits for the connection to end")
	game.ended.emit("You were removed.")
	checks.same(message.text, "You were removed.", "a kick shows its reason")
	game.ended.emit("")
	await settle()
	var title: String = root.get_node("Identity").value("short_title")
	checks.same(message.text, LOST % title, "a lost connection says so, naming the game")
	checks.same(answer.text, "Reconnect", "a lost connection offers to reconnect")
	press_key(KEY_ESCAPE)
	checks.ok(notice.visible, "escape does not dismiss a lost connection")
	answer.pressed.emit()
	checks.same(heard, ["map", "vr", "reconnect"], "map, VR and reconnect requests are signalled")
