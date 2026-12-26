# Renders the game's real interface on the headset's panel into output/xr, to be looked at.
extends "res://tests/xr/render_views.gd"

const HUD := "res://src/ui/hud.gd"
const ME := 7
const FRIEND := 8


func make_interface() -> Control:
	Fixtures.fake_net(self)
	game.players = {
		ME: Fixtures.player(ME, "Guest1", "uk"),
		FRIEND: Fixtures.player(FRIEND, "Reichtangle", "germany"),
	}
	game.me = game.players[ME]
	game.in_world = true
	return load(HUD).new()


func run() -> void:
	begin()
	await stand(Vector3.BACK, 0.0)
	game.chat_received.emit(FRIEND, "Reichtangle", "Guten Tag from the panel")
	await save("hud_on_panel")
	await save_screen(xr.panel, "screen_hud")
	var chat: LineEdit = interface.find_children("*", "LineEdit", true, false)[0]
	await aim(xr.panel, chat)
	await pull(true)
	await pull(false)
	look(-0.35)
	await strike([key_word(ENGLISH, Layouts.SHIFT), "H", "i"])
	await save("hud_chat_with_keyboard")
	await save_screen(xr.panel, "screen_hud_typing")
	await strike([key_word(ENGLISH, Layouts.ENTER)])
	xr.leave()
	await save("hud_after_leaving")
