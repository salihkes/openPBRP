# Shared stage for the VR tests: a stand-in world with the real player, and a faked headset.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const Hand := preload("res://src/xr/hand.gd")
const Pointer := preload("res://src/xr/pointer.gd")
const Layouts := preload("res://src/xr/keyboard_layouts.gd")
const ENGLISH := 0
const TURKISH := 1
const STEP := 1.0 / 60.0
const SETTLE_FRAMES := 4
const AIM_FRAMES := 3

var check := Checks.new()
# The fewest checks a full run makes; a test sets it so that stopping early cannot pass.
var at_least := 1
var planet: Node3D
var player: Node3D
var camera_rig: Node3D
var players: Node3D
var layer := CanvasLayer.new()
var interface: Control
var xr: Node3D
var game: Node
var settings: Node


func _initialize() -> void:
	_begin.call_deferred()


# The test itself; override it.
func run() -> void:
	pass


func build_world() -> void:
	planet = load("res://tests/xr/smooth_planet.gd").new()
	root.add_child(planet)
	player = load("res://src/character/player.gd").new()
	root.add_child(player)
	player.setup(planet)
	camera_rig = load("res://src/character/camera_rig.gd").new()
	root.add_child(camera_rig)
	camera_rig.setup(player, planet)
	players = load("res://src/character/players.gd").new()
	root.add_child(players)
	players.setup(planet)
	root.add_child(layer)
	layer.add_child(Control.new())
	interface = make_interface()
	layer.add_child(interface)
	layer.add_child(Control.new())
	xr = load("res://src/xr/xr.gd").new()
	root.add_child(xr)
	xr.setup(player, camera_rig, players, interface)


func make_interface() -> Control:
	return load("res://tests/xr/stand_in_interface.gd").new()


func settle() -> void:
	for i in SETTLE_FRAMES:
		await process_frame


# Puts the faked headset on, posed and stepped by the test rather than by the engine.
func enter_simulated() -> Node:
	xr.simulate(true)
	xr.simulator.manual = true
	xr.enter()
	player.set_process(false)
	xr.set_process(false)
	return xr.simulator


# One frame of the player and then of the headset, as the engine would run them.
func step(frames := 1) -> void:
	for i in frames:
		player.advance(STEP)
		xr.advance(STEP)


func place(up: Vector3, yaw: float) -> void:
	player.teleport(up * planet.surface_radius(up), yaw)
	step(12)


func point_at(screen: Node3D, pixel: Vector2) -> void:
	xr.simulator.aim_hand("right", screen.point_of(pixel))
	step()


# Presses and lets go of a button of the faked controllers, a frame each.
func tap(side: String, button: StringName) -> void:
	xr.simulator.set_button(side, button, true)
	step()
	xr.simulator.set_button(side, button, false)
	step()


# Points the laser at a control of a floating screen and pulls the trigger once.
func click(screen: Node3D, control: Control) -> void:
	point_at(screen, control.get_global_rect().get_center())
	step(AIM_FRAMES)
	tap("right", Hand.TRIGGER_INPUT)


# The key now showing on a floating screen with this written on it, or null.
func key_marked(screen: Node3D, caption: String) -> Button:
	for key: Button in screen.viewport.find_children("*", "Button", true, false):
		if key.text == caption and key.is_visible_in_tree():
			return key
	return null


# What a keyboard layout writes on one of its working keys.
func key_word(layout: int, key: String) -> String:
	return Layouts.LAYOUTS[layout][Layouts.LABELS][key]


# What the keyboard's switching key says when it offers a layout.
func layout_offer(layout: int) -> String:
	return Layouts.LAYOUTS[layout][Layouts.TAG]


# The dot the laser shows where it lands on a screen.
func laser_cursor() -> Node3D:
	return xr.pointer.get_node(Pointer.CURSOR_NAME)


func head() -> Camera3D:
	return xr.rig.camera


func _begin() -> void:
	await process_frame
	await root.get_node("Packs").prepare()
	load("res://src/core/controls.gd").install()
	game = root.get_node("Game")
	settings = root.get_node("Settings")
	game.me = {"id": 1, "name": "You", "look": {}}
	build_world()
	await settle()
	await run()
	check.finish(self, get_script().resource_path.get_file(), at_least)
