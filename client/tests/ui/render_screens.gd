# Draws every screen of the interface at several sizes into output/ui, to be looked at.
extends "res://tests/ui/ui_test.gd"

const WindowWake := preload("res://tests/support/window.gd")
const Canvas := preload("res://tests/ui/render_canvas.gd")
const SIZES := [Vector2i(1152, 720), Vector2i(960, 600), Vector2i(390, 844), Vector2i(844, 390)]
const PASSWORD := "correct horse battery"
const FRAMES := 20
const EARTH_BYTES := 9000000
const GALAXY_BYTES := 18454938
const LONGER_THAN_PROMPT := 0.6

var _canvas: SubViewport
var _screen: Control


func run() -> void:
	fewest_checks = 0
	WindowWake.stay_awake(self)
	root.theme = null
	net.servers = Fixtures.SERVERS
	for size in SIZES:
		await _servers(size)
		await _onboarding(size)
		await _loading(size)
		await _hud(size)


func _open(path: String, size: Vector2i) -> void:
	_canvas = Canvas.new(size)
	root.add_child(_canvas)
	_screen = open(path, _canvas)
	await settle(FRAMES)


func _save(picture: String) -> void:
	await _canvas.save("%s_%dx%d" % [picture, _canvas.size.x, _canvas.size.y], FRAMES)


func _servers(size: Vector2i) -> void:
	await _open("res://src/ui/server_list.gd", size)
	await _save("servers")
	press(_screen, "MoreServers")
	await _save("servers_address")
	net.replies.erase("/api/servers")
	_screen.arrive()
	await _save("servers_unreachable")
	net.replies["/api/servers"] = Fixtures.servers_reply(Fixtures.SERVERS)
	await close(_screen)


func _onboarding(size: Vector2i) -> void:
	await _open("res://src/ui/onboarding.gd", size)
	await _save("onboarding_welcome")
	type(_screen, "name", "x")
	press(_screen, "Sign in")
	await _save("onboarding_welcome_problem")
	press(_screen, "Recover account")
	await _save("onboarding_recover")
	press(_screen, "Back to sign in")
	press(_screen, "Create an account")
	await _save("onboarding_register")
	net.replies["/api/register"] = {"code": 200, "data": {"recovery_codes": Fixtures.CODES}}
	type(_screen, "name", "New_Ball")
	type(_screen, "password", PASSWORD)
	type(_screen, "again", PASSWORD)
	press(_screen, "Create account")
	await _save("onboarding_codes")
	part(_screen, "Saved").button_pressed = true
	await _save("onboarding_codes_saved")
	net.replies.erase("/api/status")
	_screen.arrive()
	await _save("onboarding_unreachable")
	net.replies["/api/status"] = Fixtures.STATUS
	await close(_screen)


func _loading(size: Vector2i) -> void:
	await _open("res://src/ui/loading.gd", size)
	packs.sizes = {"earth": EARTH_BYTES, "countryball": EARTH_BYTES / 3}
	_screen.track(["earth", "countryball"])
	packs.download_progress.emit("earth", EARTH_BYTES * 7 / 10, EARTH_BYTES)
	await _save("loading")
	_screen.fail("The download did not finish. Check your connection.")
	await _save("loading_failed")
	packs.sizes = {}
	await close(_screen)


func _hud(size: Vector2i) -> void:
	await _open("res://src/ui/hud.gd", size)
	var bar := _screen.get_node("Toolbar")
	await _save("hud_bare")
	game.chat_received.emit(Fixtures.ME, "Guest1", "Hi there! Welcome aboard.")
	press(bar, "History")
	press(bar, "Moods")
	await _save("hud_chat_moods")
	press(bar, "History")
	press(bar, "Moods")
	await _hud_card()
	await _hud_corner(bar)
	press(bar, "Help")
	await _save("hud_help")
	press(_screen.get_node("Help"), "Settings")
	await _save("hud_settings")
	_screen.get_node("Settings").close.pressed.emit()
	game.notice_received.emit("The server restarts in five minutes. See you after!", "info")
	await _save("hud_notice")
	game.ended.emit("")
	await _save("hud_lost")
	await close(_screen)


func _hud_card() -> void:
	var card: Control = _screen.get_node("PlayerCard")
	_screen.show_player_card(8)
	await _save("hud_card_other")
	_screen.show_player_card(Fixtures.ME)
	await _save("hud_card")
	card.toggle_inventory()
	await _save("hud_inventory_items")
	for tab in ["Flags", "Shapes"]:
		press(card.get_node("Inventory"), tab)
		await _save("hud_inventory_" + tab.to_lower())
	card.hide()


func _hud_corner(bar: Control) -> void:
	var players: Control = _screen.get_node("Corner/Windows/Players")
	press(bar, "Players")
	_screen.set_vr_available(true)
	packs.download_progress.emit("galaxy", 0, GALAXY_BYTES)
	await create_timer(LONGER_THAN_PROMPT).timeout
	packs.download_progress.emit("galaxy", GALAXY_BYTES * 5 / 11, GALAXY_BYTES)
	await _save("hud_players_downloads_vr")
	press(bar, "History")
	await _save("hud_players_history")
	press(bar, "History")
	if players.visible:
		press(bar, "Players")
	packs.download_finished.emit("galaxy")
	_screen.set_vr_available(false)
