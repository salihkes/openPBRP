# The interface inside a small viewport, driven by synthetic mouse events, at VR and phone sizes.
extends "res://tests/ui/ui_test.gd"

const HUD := "res://src/ui/hud.gd"
const VR_PANEL := Vector2i(960, 600)
const WIDTHS := [360, 390, 600, 606, 667, 844, 960, 1152, 1920]
const SIZES := [Vector2i(360, 640), Vector2i(390, 844), Vector2i(844, 390), VR_PANEL]
const FORMS := {"the welcome": "", "create": "Create an account", "recover": "Recover account"}
const TOUCH := 44.0
const SLACK := 0.01
const CARD_EDGE := Vector2(8, 8)
const SOURCE := "https://example.org/source"
const LONGER_THAN_PROMPT := 0.6

var _hud: Control
var _bar: Control
var _view: Viewport


func run() -> void:
	fewest_checks = 634
	for width in WIDTHS:
		await _keeps_buttons_touchable(width)
	for size in SIZES:
		await _fits_every_window(size)
		await _keeps_the_corner_clear(size)
		await _fits_onboarding(size)
	await _works_by_synthetic_mouse()
	await _browses_moods()


func _start(size: Vector2i) -> void:
	_hud = open_in_viewport(HUD, size)
	_bar = _hud.get_node("Toolbar")
	_view = _hud.get_viewport()
	await settle()


func _screen() -> Rect2:
	return Rect2(Vector2.ZERO, _view.size).grow(SLACK)


func _sockets() -> Array:
	return _bar.find_children("*", "Button", true, false).filter(
			func(button): return button.theme_type_variation == "SocketButton")


func _keeps_buttons_touchable(width: int) -> void:
	await _start(Vector2i(width, 600))
	var rects := _sockets().map(func(button): return button.get_global_rect())
	checks.same(rects.size(), 9, "the toolbar's buttons at %d wide" % width)
	for i in rects.size():
		var hit: Rect2 = rects[i]
		checks.ok(hit.size.x >= TOUCH - SLACK and hit.size.y >= TOUCH - SLACK,
				"button %d is at least %d px at %d wide (it is %s)" % [i, TOUCH, width, hit.size])
		checks.ok(_screen().encloses(hit), "button %d is on screen at %d wide" % [i, width])
		_stands_apart(hit, rects.slice(i + 1), "button %d at %d wide" % [i, width])
	var field: Rect2 = part(_hud, "ChatField").get_global_rect()
	checks.ok(field.size.y >= TOUCH and field.size.x >= TOUCH * 2.0 and _screen().encloses(field),
			"the chat field is touchable at %d wide (it is %s)" % [width, field.size])
	await close(_hud)


func _stands_apart(hit: Rect2, others: Array, what: String) -> void:
	for other: Rect2 in others:
		checks.ok(not hit.grow(-SLACK).intersects(other), "%s overlaps no other" % what)


func _on_screen(window: Control, what: String) -> void:
	var area := window.get_global_rect()
	checks.ok(_screen().encloses(area) and area.end.y <= _bar.top() + SLACK,
			"%s fits above the toolbar at %s (it is %s)" % [what, _view.size, area])


func _fits_every_window(size: Vector2i) -> void:
	await _start(size)
	press(_bar, "History")
	press(_bar, "Help")
	await settle(4)
	_on_screen(_hud.get_node("ChatHistory"), "the chat history")
	_on_screen(_hud.get_node("Help"), "help")
	_hud.get_node("Help").show_source(SOURCE)
	await settle(4)
	_on_screen(_hud.get_node("Help"), "help with its Source button")
	var source := part(_hud.get_node("Help"), "Source").get_global_rect()
	checks.ok(source.size.y >= TOUCH and source.position.x >= 0.0 and source.end.x <= size.x,
			"the Source button is touchable within a %s screen (it is %s)" % [size, source])
	press(_hud.get_node("Help"), "Settings")
	await settle(4)
	_on_screen(_hud.get_node("Settings"), "settings")
	_hud.get_node("Settings").close.pressed.emit()
	press(_bar, "History")
	press(_bar, "Moods")
	await settle(4)
	_on_screen(_hud.get_node("Moods"), "the mood menu")
	press(_bar, "Players")
	await settle(4)
	_on_screen(_hud.get_node("Corner/Windows/Players"), "the player list")
	_hud.show_player_card(Fixtures.ME)
	await settle(4)
	_on_screen(_hud.get_node("PlayerCard"), "the player card")
	_hud.get_node("PlayerCard").toggle_inventory()
	await settle(4)
	_on_screen(_hud.get_node("PlayerCard"), "the card with its inventory")
	game.notice_received.emit("x ".repeat(200), "warn")
	await settle(4)
	var panels := _hud.get_node("Notice").find_children("*", "PanelContainer", true, false)
	checks.ok(_screen().encloses(panels[0].get_global_rect()), "a long notice fits at %s" % size)
	await close(_hud)


# With VR offered and a download running, the player list and the chat history still have room.
func _keeps_the_corner_clear(size: Vector2i) -> void:
	await _start(size)
	_hud.set_vr_available(true)
	packs.download_progress.emit("galaxy", 0, 10)
	await create_timer(LONGER_THAN_PROMPT).timeout
	packs.download_progress.emit("galaxy", 5, 10)
	press(_bar, "Players")
	await settle(4)
	var list: Control = _hud.get_node("Corner/Windows/Players")
	var card: Control = part(_hud, "Downloads")
	_on_screen(list, "the player list beside a download")
	_on_screen(card, "the download card beside the player list")
	checks.ok(not list.get_global_rect().intersects(card.get_global_rect()),
			"the player list and the download card do not overlap at %s" % size)
	var rows: Control = part(list, "Names")
	var window: Rect2 = rows.get_parent().get_parent().get_global_rect()
	var shown := window.intersection(rows.get_global_rect())
	checks.ok(shown.size.y >= TOUCH, "at least one name shows at %s (%s px)" % [size, shown.size.y])
	press(_bar, "History")
	await settle(4)
	var history: Control = _hud.get_node("ChatHistory")
	_on_screen(history, "the chat history beside a download")
	for other: Control in [card, part(_hud, "EnterVR"), list]:
		var apart := not history.get_global_rect().intersects(other.get_global_rect())
		checks.ok(not other.visible or apart,
				"the chat history is clear of %s at %s" % [other.name, size])
	await close(_hud)


func _fits_onboarding(size: Vector2i) -> void:
	var screen := open_in_viewport("res://src/ui/onboarding.gd", size)
	await settle(6)
	for form: String in FORMS:
		if FORMS[form] != "":
			press(screen, FORMS[form])
		await settle(4)
		for field: Control in screen.find_children("*", "LineEdit", true, false):
			var area := field.get_global_rect()
			checks.ok(area.position.x >= 0.0 and area.end.x <= size.x,
					"%s fits the width of a %s screen (a field spans %s)" % [form, size, area])
		if FORMS[form] != "":
			press(screen, "Back to sign in")
	await close(screen)


func _works_by_synthetic_mouse() -> void:
	await _start(VR_PANEL)
	checks.ok(_hud.theme != null, "inside a viewport the HUD brings the theme itself")
	click(center_of(part(_bar, "Help")), _view)
	await settle()
	var help: Control = _hud.get_node("Help")
	checks.ok(help.visible, "a synthetic click on the help button opens help")
	var opened := []
	help.open_address = opened.append
	help.show_source(SOURCE)
	await settle()
	click(center_of(part(help, "Source")), _view)
	checks.same(opened, [SOURCE], "a synthetic click on Source opens the source")
	click(center_of(help.close), _view)
	checks.ok(not help.visible, "a synthetic click on close closes it")
	click(center_of(part(_hud, "ChatField")), _view)
	checks.ok(_hud.is_typing(), "a synthetic click in the chat field starts typing")
	press_key(KEY_ESCAPE, _view)
	checks.ok(not _hud.is_typing(), "escape pushed into the viewport stops typing")
	await _drags_the_card()
	await close(_hud)


func _drags_the_card() -> void:
	_hud.show_player_card(Fixtures.ME)
	await settle(4)
	var card: Control = _hud.get_node("PlayerCard")
	var before := card.position
	drag(center_of(part(card, "PlayerName")), Vector2(-120, 0), _view)
	await settle()
	checks.ok(card.position.is_equal_approx(before + Vector2(-120, 0)),
			"dragging the name moves the card (from %s to %s)" % [before, card.position])
	drag(center_of(part(card, "PlayerName")), Vector2(-2000, -2000), _view)
	await settle()
	checks.ok(card.position.is_equal_approx(CARD_EDGE), "the card cannot be dragged off the screen")
	var portrait := part(card, "Portrait")
	drag(center_of(portrait), Vector2(50, 0), _view)
	checks.ok(Fixtures.stand_in_under(portrait).rotation.y > 0.5,
			"dragging the portrait turns the countryball")
	checks.ok(card.position.is_equal_approx(CARD_EDGE), "turning the portrait leaves the card be")


func _browses_moods() -> void:
	for i in 40:
		packs.catalog_entries["moods"]["extra_%d" % i] = {"label": "Extra %d" % i}
	var phone := Vector2i(360, 640)
	await _start(phone)
	var menu: Control = _hud.get_node("Moods")
	press(_bar, "Moods")
	await settle(4)
	_on_screen(menu, "a long mood menu")
	var tiles := part(menu, "Tiles")
	var last := tiles.get_child(-1) as Button
	checks.ok(not menu.scroll.get_global_rect().intersects(last.get_global_rect()),
			"a long list scrolls under the heading")
	_scroll_down(center_of(tiles.get_child(0)))
	await settle()
	checks.ok(menu.scroll.scroll_vertical > 0, "the wheel scrolls over a mood tile")
	menu.scroll.scroll_vertical = int(menu.scroll.get_v_scroll_bar().max_value)
	await settle()
	checks.ok(menu.scroll.get_global_rect().encloses(last.get_global_rect()),
			"the last mood fits on screen")
	click(center_of(last), _view)
	checks.same(last_worn().get("mood"), "extra_39", "the last mood can be picked")
	game.me["look"] = last_worn()
	menu.scroll.scroll_vertical = 0
	press(_bar, "Moods")
	await settle(4)
	last = tiles.get_child(-1)
	checks.ok(last.button_pressed, "the worn mood is marked when the menu reopens")
	checks.ok(menu.scroll.get_global_rect().encloses(last.get_global_rect()),
			"the menu opens at the chosen mood")
	for size in [Vector2i(844, 390), phone]:
		_view.size = size
		await settle(4)
		_on_screen(menu, "the mood menu after turning the phone")
		checks.ok(menu.scroll.get_global_rect().encloses(last.get_global_rect()),
				"the chosen mood stays visible at %s" % size)
	click(center_of(menu.close), _view)
	checks.ok(not menu.visible, "the mood menu closes without another choice")
	await close(_hud)


func _scroll_down(at: Vector2) -> void:
	move_mouse(at, _view)
	var wheel := InputEventMouseButton.new()
	wheel.position = at
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	for pressed in [true, false]:
		wheel.pressed = pressed
		_view.push_input(wheel)
