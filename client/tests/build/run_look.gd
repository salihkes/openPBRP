# Saves pictures of the dock and each tool's options window, as a builder on a running server.
extends SceneTree

const Harness := preload("res://tests/build/harness.gd")
const TOOL_KEYS := {
	"move": KEY_Z, "resize": KEY_X, "rotate": KEY_C, "paint": KEY_V, "material": KEY_N,
	"collision": KEY_K, "new_part": KEY_J, "lighting": KEY_U,
}
const HISTORY_TIP := "Chat history"
const TOOLBAR := "Toolbar"


# Run with -- --server=URL --name=ACCOUNT.
func _initialize() -> void:
	var run := Harness.new(self)
	if not await run.enter(Harness.argument("name")):
		quit(1)
		return
	await run.frames(120)
	await run.capture("hud_with_build_button")
	var editor: Node = run.plugin.editor
	await run.press(editor.dock.build_button)
	await run.frames(20)
	for tool_name: String in TOOL_KEYS:
		await run.key(TOOL_KEYS[tool_name])
		await run.frames(10)
		await run.capture("tool_" + tool_name)
	await run.key(KEY_Z)
	var hud: Control = run.plugin.api.hud
	await run.press(Harness.button_tipped(hud.get_node(TOOLBAR), HISTORY_TIP))
	hud.show_player_card(int(root.get_node("/root/Game").me["id"]))
	await run.frames(30)
	await run.capture("dock_with_chat_history_and_player_card")
	quit(0)
