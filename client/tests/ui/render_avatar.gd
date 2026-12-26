# Draws the player card, inventory and mood menu with the real countryball into output/ui.
extends "res://tests/ui/ui_test.gd"

const WindowWake := preload("res://tests/support/window.gd")
const Canvas := preload("res://tests/ui/render_canvas.gd")
const PACKS := "res://src/packs/packs.gd"
const SIZE := Vector2i(1152, 720)
const FRAMES := 30
const LOOK := {"flag": "uk", "shape": "ball", "mood": "happy", "items": ["gentleman_hat"]}

var _canvas: SubViewport


func run() -> void:
	fewest_checks = 0
	WindowWake.stay_awake(self)
	load(Fixtures.AVATAR_STAGE).avatar_script = null
	packs.set_script(load(PACKS))
	await packs.prepare()
	game.me["look"] = LOOK.duplicate(true)
	_canvas = Canvas.new(SIZE)
	root.add_child(_canvas)
	var hud := open("res://src/ui/hud.gd", _canvas)
	var card: Control = hud.get_node("PlayerCard")
	hud.show_player_card(Fixtures.ME)
	card.toggle_inventory()
	await _canvas.save("real_inventory_items", FRAMES)
	press(card, "Shapes")
	await _canvas.save("real_inventory_shapes", FRAMES)
	press(card, "Flags")
	await _canvas.save("real_inventory_flags", FRAMES)
	card.hide()
	press(hud.get_node("Toolbar"), "Moods")
	await _canvas.save("real_moods", FRAMES)
