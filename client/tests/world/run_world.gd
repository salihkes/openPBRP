# Registers a fresh account against a running server, enters the real world and saves captures.
extends SceneTree

# Scripts that name autoloads are loaded at run time, once the autoloads exist.
const WORLD := "res://src/world/world.gd"
const CONTROLS := "res://src/core/controls.gd"
const THEME := "res://src/ui/ui_theme.gd"
const OUT := "res://../output/world/"
const PASSWORD_BYTES := 18


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	load(CONTROLS).install()
	root.theme = load(THEME).make()
	var net := root.get_node("/root/Net")
	var packs := root.get_node("/root/Packs")
	var game := root.get_node("/root/Game")
	var name := "Tester%d" % (Time.get_ticks_usec() % 100000)
	var password := Crypto.new().generate_random_bytes(PASSWORD_BYTES).hex_encode()
	var reply: Dictionary = await net.api("/api/register", {"name": name, "password": password})
	print("WORLD register=", reply["code"])
	print("WORLD prepare=", await packs.prepare(), " local=", packs.is_local())
	print("WORLD need=", await packs.need(packs.required()))
	var world: Node = load(WORLD).new()
	root.add_child(world)
	var started: bool = await world.start()
	print("WORLD start=", started, " refusal=", world.refusal)
	if not started:
		quit(1)
		return
	print("WORLD me=", game.me["name"], " p=", game.me["p"], " players=", game.players.size())
	await _frames(180)
	_capture("native_spawn")
	game.say("Hello from the world test!")
	await _frames(60)
	_capture("native_chat")
	game.wear({"flag": "italy", "shape": "cube", "mood": "happy", "items": ["fez", "glasses"]})
	await _frames(180)
	_capture("native_look")
	quit(0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _capture(label: String) -> void:
	root.get_texture().get_image().save_png(OUT + label + ".png")
	print("WORLD captured ", label)
