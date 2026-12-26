# Builds with every tool through real pointer and key events against a running server.
extends SceneTree

const Harness := preload("res://tests/build/harness.gd")
const Parts := preload("res://plugins/build/parts.gd")
const Units := preload("res://plugins/build/units.gd")
const Moves := preload("res://plugins/build/moves.gd")
const Cues := preload("res://plugins/build/cues.gd")
const FakeSounds := preload("res://tests/build/fake_sounds.gd")
# Where on the screen each shape is placed: on the ground, clear of the windows on the right.
const SPOTS := {
	"block": Vector2(110, 500), "sphere": Vector2(280, 530), "cylinder": Vector2(350, 430),
	"wedge": Vector2(470, 600), "corner": Vector2(200, 620),
}
# A corner wedge is hollow at the middle of its box; it is clicked nearer its tall corner.
const SOLID_SPOT := {"corner": Vector3(0.3, -0.3, -0.3)}
const EMPTY_SKY := Vector2(300, 80)
const STUD := Units.STUD
const HANDLE_DRAG_STEPS := 12
# Where on a ring, in radians round it, the run takes hold.
const RING_GRAB := 0.6
const LAMP_RAISE_STEPS := 7
# How far on screen the block is dragged over the ground: short, to stay clear of the corner.
const BLOCK_SLIDE := Vector2(25, 45)
const STREAMING_FRAMES := 120
const RECTANGLE := [Vector2(60, 300), Vector2(1000, 640)]
const RECTANGLE_STEPS := 10
const CHECKS := 105

var run: Harness
var check: RefCounted
var editor: Node
var dock: Control
var store: RefCounted
var made := {}
# Stands in for the game's sounds, so the run is silent and what would have played is known.
var ear := FakeSounds.new()


# Run with -- --server=URL --name=ACCOUNT, and --state=FILE to write what was built.
func _initialize() -> void:
	run = Harness.new(self)
	check = run.check
	if not await run.enter(Harness.argument("name")):
		quit(1)
		return
	await run.frames(STREAMING_FRAMES)
	editor = run.plugin.editor
	dock = editor.dock
	store = run.plugin.sync.store
	check.ok(run.plugin.cues.sounds != null, "the plugin was handed the game's sounds")
	run.plugin.cues.sounds = ear
	await _enter_build_mode()
	await _make_every_shape()
	await _move()
	await _resize()
	await _rotate()
	await _paint()
	await _give_finishes()
	await _switch_collision()
	await _clone()
	await _delete_and_bring_back()
	await _group()
	await _select_by_rectangle()
	await _raise_the_lamps()
	await _light_the_sphere()
	await _light_the_cylinder()
	await _leave_build_mode()
	await _click_on_a_player()
	_write_state()
	run.finish("run_build", CHECKS)


func _part(shape: String) -> Dictionary:
	return store.confirmed(made[shape])


# The button with this text in the options of the tool in hand.
func _button(text: String) -> Button:
	return Harness.button(editor.tool.panel(), text)


# The number field with this name in the options of the tool in hand.
func _field(named: String) -> LineEdit:
	return editor.tool.panel().find_child(named, true, false)


# A point of the world inside a part: its middle, or a spot given in shares of its size.
func _inside(shape: String, spot := Vector3.ZERO) -> Vector3:
	var part := _part(shape)
	return part["at"] + Basis(part["turn"]) * (SOLID_SPOT.get(shape, spot) * part["size"])


func _select(shape: String, shift := false) -> void:
	await run.click(run.screen_point(_inside(shape)), shift)


func _enter_build_mode() -> void:
	check.ok(dock.build_button.visible and not dock.shows_tools(),
			"a builder sees the Build button, no dock yet")
	await run.key(KEY_Z)
	check.ok(not editor.active and ear.played.is_empty(), "tool keys do nothing outside build mode")
	await run.press(dock.build_button)
	check.ok(editor.active and dock.shows_tools(), "the Build button turns build mode on")
	check.ok(ear.played == [[Cues.TOOL, null]], "entering build mode plays the tool sound, flat")
	check.ok(editor.tool.name == "move", "the Move tool is in hand first")


func _make_every_shape() -> void:
	for shape: String in SPOTS:
		await run.key(KEY_J)
		check.ok(editor.tool.name == "new_part", "J takes the New Part tool")
		await run.press(_button(Parts.SHAPE_LABELS[shape]))
		await run.click(SPOTS[shape])
		await run.settle()
		await run.pause()
		made[shape] = editor.selection.focus()
		var part := _part(shape)
		check.ok(not part.is_empty() and part["shape"] == shape, "a click made a %s" % shape)
		check.ok(editor.tool.name == "move" and editor.selection.ids.size() == 1,
				"the new %s is selected and Move takes over" % shape)
		check.ok(part["owner"] == Harness.argument("name"), "it belongs to its builder")
		var size: Vector3 = part["size"] / STUD
		check.ok(size.is_equal_approx(Parts.DEFAULT_SIZES[shape]),
				"it has the usual size %s" % size)
	check.ok(store.count() == 5, "five parts stand")
	check.ok(ear.count(Cues.PLACE) == 5, "each new part played the place sound once")
	check.ok(ear.played.all(func(call): return call[0] != Cues.PLACE or call[1] is Vector3),
			"at the place where it stands")
	check.ok(ear.count(Cues.TOOL) == 11,
			"taking New Part and being handed Move played the tool sound")
	check.ok(ear.count(Cues.SELECT) == 0,
			"a new part being selected for the builder is not a click")
	await run.capture("build_five_shapes")


# Drags the handle at a world point to another world point.
func _drag_handle(from: Vector3, to: Vector3) -> void:
	await run.drag(run.screen_point(from), run.screen_point(to), false, HANDLE_DRAG_STEPS)
	await run.settle()


func _move() -> void:
	await _select("block")
	check.ok(editor.selection.ids == [made["block"]], "a click selects the block")
	check.ok(ear.count(Cues.SELECT) == 1, "and plays the select sound")
	await _select("block")
	await run.key(KEY_Z)
	check.ok(ear.count(Cues.SELECT) == 1 and ear.count(Cues.TOOL) == 11,
			"clicking what is selected and taking the tool in hand again are silent")
	var before: Vector3 = _part("block")["at"]
	var camera := root.get_camera_3d()
	var up := before.normalized()
	var grip: Vector3 = editor.handles.grip_position(2, camera)
	await _drag_handle(grip, grip + up * 3.0 * STUD)
	var moved: Vector3 = _part("block")["at"] - before
	check.ok(absf(moved.dot(up) - 3.0 * STUD) < 0.002 and moved.slide(up).length() < 0.002,
			"dragging the up arrow raised it three studs (%.3f m)" % moved.dot(up))
	await run.capture("build_move_handles")
	await run.key(KEY_KP_8)
	await run.settle()
	check.ok(absf((_part("block")["at"] - before).dot(up) - 4.0 * STUD) < 0.002,
			"number pad 8 nudges it up one more stud")
	var field: LineEdit = _field("Increment")
	field.grab_focus()
	await run.key(KEY_Z)
	check.ok(editor.tool.name == "move" and field.has_focus(), "keys are left alone while typing")
	await run.type_into(field, "0.5")
	await run.key(KEY_KP_2)
	await run.settle()
	check.ok(absf((_part("block")["at"] - before).dot(up) - 3.5 * STUD) < 0.002,
			"a typed increment of half a stud is used")
	await run.press(_button("Local"))
	check.ok(editor.tool.mode == Moves.LOCAL, "Local axes chosen")
	await run.press(_button("Global"))
	var grabbed := run.screen_point(_inside("block", Vector3(0.3, 0, 0)))
	await run.drag(grabbed, grabbed + BLOCK_SLIDE, false, HANDLE_DRAG_STEPS)
	await run.settle()
	var height: float = _part("block")["at"].length() - before.length()
	check.ok(absf(height) < 0.3 and _part("block")["at"].distance_to(before) > 0.2,
			"dragging the block itself slid it over the ground (%.2f m up)" % height)
	await run.type_into(field, "1")


func _resize() -> void:
	await run.key(KEY_X)
	check.ok(editor.tool.name == "resize", "X takes the Resize tool")
	await _select("cylinder")
	var before := _part("cylinder")
	var camera := root.get_camera_3d()
	var own := Basis(before["turn"])
	var grip: Vector3 = editor.handles.grip_position(2, camera)
	await _drag_handle(grip, grip + own.y * 2.0 * STUD)
	var after := _part("cylinder")
	check.ok(absf(after["size"].y - before["size"].y - 2.0 * STUD) < 0.002,
			"Normal: the pulled side grew two studs")
	check.ok((after["at"] - before["at"]).distance_to(own.y * STUD) < 0.002,
			"Normal: the centre moved one stud, the far face stayed")
	await run.capture("build_resize_handles")
	await run.press(_button("Both"))
	grip = editor.handles.grip_position(0, camera)
	await _drag_handle(grip, grip + own.x * 1.0 * STUD)
	var both := _part("cylinder")
	check.ok(absf(both["size"].x - after["size"].x - 2.0 * STUD) < 0.002,
			"Both: one stud pulled grows the side by two")
	check.ok(both["at"].distance_to(after["at"]) < 0.002, "Both: the centre stayed")
	await run.press(_button("Normal"))
	await run.type_into(_field("Size2"), "3")
	check.ok(absf(_part("cylinder")["size"].z - 3.0 * STUD) < 0.001,
			"a typed size of 3 studs is set")


func _rotate() -> void:
	await run.key(KEY_C)
	check.ok(editor.tool.name == "rotate", "C takes the Rotate tool")
	await _select("wedge")
	var before := _part("wedge")
	var around: Vector3 = editor.axes()["basis"].y
	var arm: Vector3 = Moves.square_to(around) * editor.handles.ring_radius()
	var centre: Vector3 = editor.axes()["centre"]
	var grabbed := centre + arm.rotated(around, RING_GRAB)
	await _drag_handle(grabbed, centre + arm.rotated(around, RING_GRAB + PI / 4))
	var turned: Quaternion = _part("wedge")["turn"] * before["turn"].inverse()
	var angle := rad_to_deg(turned.get_angle())
	check.ok(absf(angle - 45.0) < 0.5 and absf(turned.get_axis().dot(around)) > 0.99,
			"dragging the ring turned it %.1f degrees about up, in steps of 15" % angle)
	await run.capture("build_rotate_rings")
	await run.key(KEY_KP_6)
	await run.settle()
	turned = _part("wedge")["turn"] * before["turn"].inverse()
	check.ok(absf(rad_to_deg(turned.get_angle()) - 60.0) < 0.5, "number pad 6 turns one more step")
	await run.press(_button("Local"))
	check.ok(editor.tool.mode == Moves.LOCAL, "Local pivot chosen")
	await run.press(_button("Center"))


func _swatch(index: int) -> Button:
	return editor.tool.panel().find_children("*", "GridContainer", true, false)[0].get_child(index)


func _paint() -> void:
	await run.key(KEY_V)
	check.ok(editor.tool.name == "paint" and not run.plugin.api.camera_rig.first_person,
			"V takes the Paint tool, not first person")
	await _select("sphere")
	await run.press(_swatch(43))
	await run.settle()
	check.ok(_part("sphere")["color"] == Color8(255, 0, 0), "a swatch paints the selection red")
	await _select("corner")
	await run.settle()
	check.ok(_part("corner")["color"] == Color8(255, 0, 0),
			"with a colour chosen, a clicked part is painted")
	await run.press(_swatch(5))
	await run.settle()
	check.ok(_part("corner")["color"] == Color8(13, 105, 172), "another swatch repaints it")
	await run.capture("build_paint")


func _give_finishes() -> void:
	await run.key(KEY_N)
	check.ok(editor.tool.name == "material", "N takes the Material tool")
	for pair: Array in [["sphere", "Neon"], ["cylinder", "Metal"], ["corner", "Glass"],
			["wedge", "Foil"], ["block", "Ice"]]:
		await _select(pair[0])
		await run.press(_button(pair[1]))
		await run.settle()
		var wanted: String = Parts.MATERIAL_LABELS.find_key(pair[1])
		check.ok(_part(pair[0])["material"] == wanted, "the %s is now %s" % [pair[0], wanted])
	await run.key(KEY_V)
	for pair: Array in [["cylinder", 1], ["wedge", 7], ["block", 29]]:
		await _select(pair[0])
		await run.press(_swatch(pair[1]))
		await run.settle()
	check.ok(_part("wedge")["color"] == Color8(75, 151, 75), "every part has its own colour")
	await run.key(KEY_N)
	await _select("corner")
	await run.type_into(_field("Transparency"), "0.5")
	check.ok(absf(_part("corner")["transparency"] - 0.5) < 0.001, "the glass corner is half clear")


func _switch_collision() -> void:
	await run.key(KEY_K)
	check.ok(editor.tool.name == "collision", "K takes the Collision tool")
	await run.press(_button("Off"))
	await run.settle()
	check.ok(not _part("corner")["collide"], "collision switched off")
	await run.press(_button("On"))
	await run.settle()
	check.ok(_part("corner")["collide"], "and on again")
	await run.click(EMPTY_SKY)
	check.ok(editor.selection.is_empty(), "a click on nothing clears the selection")
	await run.frames(20)
	await run.capture("build_every_shape_and_material")


func _clone() -> void:
	await run.key(KEY_Z)
	await _select("sphere")
	await run.pause()
	await run.key(KEY_C, true)
	await run.settle()
	var clone: int = editor.selection.focus()
	check.ok(store.count() == 6 and clone != made["sphere"], "Shift+C made a clone and selected it")
	check.ok(ear.count(Cues.PLACE) == 6 and ear.count(Cues.DELETE) == 0,
			"the clone played the place sound")
	check.ok(store.confirmed(clone)["at"] == _part("sphere")["at"]
			and store.confirmed(clone)["material"] == "neon",
					"the clone is the same, in the same place")
	await run.key(KEY_KP_8)
	await run.key(KEY_KP_8)
	await run.settle()
	check.ok(store.confirmed(clone)["at"].length() - _part("sphere")["at"].length() > 1.9 * STUD,
			"the clone was nudged up, the original stayed")


func _delete_and_bring_back() -> void:
	var clone: int = editor.selection.focus()
	await run.key(KEY_X, true)
	await run.settle()
	await run.pause()
	check.ok(store.count() == 5 and store.confirmed(clone).is_empty(), "Shift+X deleted the clone")
	check.ok(ear.count(Cues.DELETE) == 1 and ear.played[-1][1] is Vector3,
			"and played the delete sound where it stood")
	await run.key(KEY_Z, true)
	await run.settle()
	check.ok(store.count() == 6, "Shift+Z brought it back")
	check.ok(ear.count(Cues.PLACE) == 7, "with the place sound")
	await run.key(KEY_Z, true)
	await run.key(KEY_Z, true)
	await run.settle()
	var revived: Array = store.ids().filter(func(id): return not id in made.values())
	check.ok(revived.size() == 1 and store.confirmed(revived[0])["at"] == _part("sphere")["at"],
			"two more undos took its nudges back")
	await run.key(KEY_Y, true)
	await run.settle()
	check.ok(store.confirmed(revived[0])["at"] != _part("sphere")["at"],
			"Shift+Y made one nudge again")
	made["clone"] = revived[0]


# Done with a tool that has no handles, as a handle under the pointer takes the click.
func _group() -> void:
	await run.key(KEY_K)
	await _select("block")
	await _select("wedge", true)
	check.ok(editor.selection.ids.size() == 2, "Shift-click adds to the selection")
	await run.key(KEY_G, true)
	await run.settle()
	check.ok(_part("block")["group"] != 0 and _part("block")["group"] == _part("wedge")["group"],
			"Shift+G grouped the two")
	await run.click(EMPTY_SKY)
	await _select("wedge")
	check.ok(editor.selection.ids.size() == 2, "a click on one part of a group selects the group")
	await run.key(KEY_U, true)
	await run.settle()
	check.ok(_part("block")["group"] == 0 and _part("wedge")["group"] == 0,
			"Shift+U ungrouped them")
	await run.key(KEY_R, true)
	check.ok(editor.selection.is_empty(), "Shift+R clears the selection")


func _select_by_rectangle() -> void:
	await run.mouse_move(RECTANGLE[0])
	await run.mouse_button(RECTANGLE[0], true, true)
	for step in RECTANGLE_STEPS:
		var along := (step + 1) / float(RECTANGLE_STEPS)
		await run.mouse_move(RECTANGLE[0].lerp(RECTANGLE[1], along))
	await run.capture("build_selection_rectangle")
	var selects := ear.count(Cues.SELECT)
	await run.mouse_button(RECTANGLE[1], false, true)
	await run.frames(3)
	check.ok(editor.selection.ids.size() == 6, "a Shift-dragged rectangle selected all six parts")
	check.ok(ear.count(Cues.SELECT) == selects + 1, "with one select sound")
	await run.capture("build_all_selected")
	await run.click(EMPTY_SKY)


# The sphere becomes a lamp held high, and the cylinder a spotlight shining down.
func _raise_the_lamps() -> void:
	await run.key(KEY_Z)
	for shape: String in ["sphere", "cylinder"]:
		await run.click(EMPTY_SKY)
		var before: float = _part(shape)["at"].length()
		await _select(shape)
		for step in LAMP_RAISE_STEPS:
			await run.key(KEY_KP_8)
		await run.settle()
		var raised: float = _part(shape)["at"].length() - before
		check.ok(absf(raised - LAMP_RAISE_STEPS * STUD) < 0.002,
				"number pad 8 raised the %s seven studs" % shape)


func _light_the_sphere() -> void:
	await run.key(KEY_U)
	check.ok(editor.tool.name == "lighting", "U takes the Lighting tool")
	await _select("sphere")
	await run.press(_button("Point"))
	await run.settle()
	check.ok(_part("sphere")["light"]["kind"] == "point", "the sphere carries a point light")
	check.ok(absf(_part("sphere")["light"]["range"] - 8.0 * STUD) < 0.001,
			"reaching 8 studs to begin with")
	await run.type_into(_field("Range"), "40")
	check.ok(absf(_part("sphere")["light"]["range"] - 40.0 * STUD) < 0.001,
			"its range is set to 40 studs")
	await run.type_into(_field("Brightness"), "2")
	await run.type_into(_field("Colour2"), "140")
	check.ok(_part("sphere")["light"]["color"] == Color8(255, 255, 140), "its colour is set")


func _light_the_cylinder() -> void:
	await _select("cylinder")
	await run.press(_button("Spot"))
	await run.settle()
	await run.press(_button("Bottom"))
	await run.settle()
	var lamp: Dictionary = _part("cylinder")["light"]
	check.ok(lamp["kind"] == "spot" and lamp["face"] == 5,
			"the cylinder carries a spotlight on its bottom face")
	await run.type_into(_field("Range"), "50")
	await run.type_into(_field("Angle"), "80")
	check.ok(absf(_part("cylinder")["light"]["angle"] - 80.0) < 0.001, "its angle is set")
	await run.capture("build_lighting_window")
	await run.click(EMPTY_SKY)
	await run.frames(90)
	check.ok(run.plugin.lamps.shining() == 2, "both lights shine")
	await run.capture("build_lights")


func _leave_build_mode() -> void:
	var switches := ear.count(Cues.TOOL)
	await run.press(dock.build_button)
	check.ok(not editor.active and not dock.shows_tools(), "the Build button leaves build mode")
	check.ok(ear.count(Cues.TOOL) == switches + 1, "with the tool sound")
	check.ok(ear.count(Cues.PLACE) == 7 and ear.count(Cues.DELETE) == 1,
			"in all, seven place sounds and one delete sound")
	await run.frames(10)
	await run.capture("build_mode_off")


# In build mode a click on another player selects nothing and opens no card; outside it the
# same click opens that player's card. Skipped when nobody else is near.
func _click_on_a_player() -> void:
	var game := root.get_node("/root/Game")
	var others: Array = game.players.keys().filter(func(id): return id != game.me["id"])
	if others.is_empty():
		print("RUN skipped: nobody else is here to click on")
		return
	var ball: Node3D = run.plugin.api.players.node_for(others[0])
	var card: Control = run.plugin.api.hud.get_node("PlayerCard")
	var at := run.screen_point(ball.global_position + ball.global_basis.y * 0.4)
	await run.press(dock.build_button)
	await run.press(dock.options.close)
	check.ok(not dock.options.visible, "the options window closes with its button")
	await run.click(at)
	await run.frames(5)
	check.ok(editor.active and not card.visible, "in build mode a click on a player opens no card")
	await run.press(dock.build_button)
	await run.click(at)
	await run.frames(5)
	check.ok(not editor.active and card.visible, "outside build mode the same click opens the card")
	card.hide()


func _write_state() -> void:
	var path := Harness.argument("state")
	if path == "":
		return
	var state := {}
	for id: int in store.ids():
		state[str(id)] = Harness.described(store.confirmed(id))
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(state))
