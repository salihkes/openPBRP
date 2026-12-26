# Build mode: its tools and its selection, and what the tools may ask of it.
extends Node

const Parts := preload("res://plugins/build/parts.gd")
const Sync := preload("res://plugins/build/sync.gd")
const Store := preload("res://plugins/build/store.gd")
const Changes := preload("res://plugins/build/changes.gd")
const Selection := preload("res://plugins/build/selection.gd")
const Pointer := preload("res://plugins/build/pointer.gd")
const Handles := preload("res://plugins/build/handles.gd")
const Dock := preload("res://plugins/build/ui/dock.gd")
const Cues := preload("res://plugins/build/cues.gd")
const Actions := preload("res://plugins/build/actions.gd")
const Drags := preload("res://plugins/build/drags.gd")
const Clicks := preload("res://plugins/build/clicks.gd")
const Hotkeys := preload("res://plugins/build/hotkeys.gd")
const Marks := preload("res://plugins/build/marks.gd")
const TOOLS := [
	preload("res://plugins/build/tools/move_tool.gd"),
	preload("res://plugins/build/tools/resize_tool.gd"),
	preload("res://plugins/build/tools/rotate_tool.gd"),
	preload("res://plugins/build/tools/paint_tool.gd"),
	preload("res://plugins/build/tools/material_tool.gd"),
	preload("res://plugins/build/tools/collision_tool.gd"),
	preload("res://plugins/build/tools/new_part_tool.gd"),
	preload("res://plugins/build/tools/lighting_tool.gd"),
]
# The interface's own nodes that take the whole screen while they show.
const COVERS := ["Shade", "Notice"]
const STAFF := ["mod", "admin"]
const BUILDERS := ["builder", "mod", "admin"]
const SOON := 0.35
const FIRST_TOOL := "move"

var active := false
var selection := Selection.new()
var changes: Changes
var tools := []
var tool: RefCounted
var api: RefCounted
var store: Store
var pointer: Pointer
var cues: Cues
var handles := Handles.new()
var dock := Dock.new()
var actions: Actions
var drags: Drags
var clicks := Clicks.new()
var marks: Marks

var _hotkeys := Hotkeys.new()
var _is_stale := true
var _was_first_person := false
var _soon: Callable
var _soon_in := 0.0


func setup(plugin_api: RefCounted, sync: Sync, sounds: Cues) -> void:
	api = plugin_api
	store = sync.store
	cues = sounds
	pointer = Pointer.new(store, api.planet)
	changes = Changes.new(sync, selection)
	for script: Script in TOOLS:
		tools.append(script.new(self))
	add_child(handles)
	_add_dock()
	actions = Actions.new(self)
	drags = Drags.new(self)
	marks = Marks.new(self)
	clicks.setup(self)
	add_child(clicks)
	_hotkeys.setup(self)
	add_child(_hotkeys)
	_listen()
	equip(FIRST_TOOL)
	marks.refresh_actions()


static func may_build(role: String) -> bool:
	return role in BUILDERS


# Builders change the parts they made; moderators and administrators change any.
func may_edit(part: Dictionary) -> bool:
	return is_staff() or part["owner"] == own_name()


func is_staff() -> bool:
	return api.role() in STAFF


func own_name() -> String:
	return Game.me.get("name", "")


func set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	cues.play(Cues.TOOL)
	drags.cancel()
	clicks.forget()
	_soon_in = 0.0
	selection.clear()
	handles.hide_handles()
	marks.set_shown(on)
	dock.set_mode(on)
	if on:
		_was_first_person = api.camera_rig.first_person
		api.camera_rig.first_person = false
	else:
		api.camera_rig.first_person = _was_first_person
	_is_stale = true


# Takes a tool in hand; taking another than the one held is heard.
func equip(tool_name: String) -> void:
	var held := tool
	for i in tools.size():
		if tools[i].name == tool_name:
			tool = tools[i]
			dock.set_tool(i, tool.title, tool.panel())
	if held != null and held != tool:
		cues.play(Cues.TOOL)
	drags.cancel()
	_is_stale = true


func planet_radius() -> float:
	return api.planet.radius


# The selected parts as they are shown now, in the order they were selected.
func selected_parts() -> Array:
	var parts := []
	for id: int in selection.ids:
		var part := store.part(id)
		if not part.is_empty():
			parts.append(part)
	return parts


# The part selected last, or {}.
func focus_part() -> Dictionary:
	return store.part(selection.focus()) if not selection.is_empty() else {}


# What read (part -> value) gives for every selected part, or null when they differ or
# nothing is selected.
func common(read: Callable) -> Variant:
	var shared: Variant = null
	for part: Dictionary in selected_parts():
		var value: Variant = read.call(part)
		if shared != null and value != shared:
			return null
		shared = value
	return shared


# Changes every selected part with change (it alters the copy it is given) as one step.
func alter(change: Callable) -> void:
	var before := selected_parts()
	if before.is_empty():
		return
	var after := before.map(Parts.copy)
	for part: Dictionary in after:
		change.call(part)
	actions.commit(before, after)


# Moves, resizes or turns the selection by one step of the current tool, without the pointer.
func nudge(handle: int, amount: float) -> void:
	var before := selected_parts()
	if before.is_empty():
		return
	var axes := marks.find_axes(before)
	actions.commit(before, tool.dragged(before, axes["basis"], axes["centre"], handle, amount))


# Runs action once the player has stopped asking for it for a moment, as when sliding a slider.
func soon(action: Callable) -> void:
	_soon = action
	_soon_in = SOON


func refresh_handles() -> void:
	_is_stale = true


# The part under the pointer, whoever made it; {} when there is none.
func pointed_part() -> Dictionary:
	var beam := ray(get_viewport().get_mouse_position())
	var hit := pointer.part_under(beam[0], beam[1], func(_part): return true)
	return store.part(hit["id"]) if not hit.is_empty() else {}


func place_new_part(shape: String, at: Vector2) -> void:
	actions.place_new_part(shape, at)


func do_action(action: String) -> void:
	actions.run(action)


# The origin and the direction of the pointer's ray at a point of the screen.
func ray(at: Vector2) -> Array:
	return [camera().project_ray_origin(at), camera().project_ray_normal(at)]


func camera() -> Camera3D:
	return api.camera_rig.camera


# The frame and the box the handles sit on: {basis, centre, half}.
func axes() -> Dictionary:
	return marks.axes


# A part and, when it is grouped, the others of its group by the same maker.
func with_group(id: int) -> Array:
	var part := store.part(id)
	if part.is_empty() or part["group"] == 0:
		return [id]
	var groups := {}
	for other: int in store.ids():
		var candidate := store.part(other)
		if not candidate.is_empty() and candidate["owner"] == part["owner"]:
			groups[other] = candidate["group"]
	return Selection.with_group(id, part["group"], groups)


# Changes the selection as the pointer asked; a selection that really changed is heard.
func select_by_pointer(change: Callable) -> void:
	var before := selection.ids.duplicate()
	change.call()
	if selection.ids != before:
		cues.play(Cues.SELECT)


# The galactic map, or one of the interface's dialogs with the shade behind it, is open.
func is_covered() -> bool:
	for child in api.interface.get_children():
		if child.has_method("is_open") and child.is_open():
			return true
	for cover: String in COVERS:
		var shown := api.hud.get_node_or_null(cover) as Control
		if shown != null and shown.visible:
			return true
	return false


func _process(delta: float) -> void:
	var is_offered := not get_viewport().use_xr
	dock.set_build_offered(is_offered)
	if not is_offered:
		set_active(false)
	if not active:
		return
	if _soon_in > 0.0:
		_soon_in -= delta
		if _soon_in <= 0.0:
			_soon.call()
	drags.advance(delta)
	if _is_stale:
		_is_stale = false
		marks.redraw()


func _exit_tree() -> void:
	dock.queue_free()


func _listen() -> void:
	selection.changed.connect(_on_selection_changed)
	store.changed.connect(_on_part_changed)
	store.reset.connect(_on_parts_settled)
	changes.refused.connect(dock.say)
	changes.settled.connect(_on_parts_settled)
	changes.history.changed.connect(marks.refresh_actions)
	api.camera_rig.first_person_changed.connect(_on_first_person_changed)
	Game.ended.connect(func(_reason): set_active(false))


func _add_dock() -> void:
	api.interface.add_child(dock)
	api.interface.move_child(dock, api.hud.get_index() + 1)
	dock.setup(api.hud, tools.map(_dock_entry))
	dock.set_build_offered(true)
	dock.build_pressed.connect(func(): set_active(not active))
	dock.tool_pressed.connect(func(index): equip(tools[index].name))
	dock.action_pressed.connect(do_action)


# A tool's icon and tooltip for the dock: its name and its key.
static func _dock_entry(entry: RefCounted) -> Array:
	return [entry.name, "%s (%s)" % [entry.title, OS.get_keycode_string(entry.key)]]


# A change still waiting its moment was meant for the parts selected before.
func _on_selection_changed() -> void:
	_soon_in = 0.0
	_is_stale = true


func _on_part_changed(id: int) -> void:
	if id == clicks.hovered or selection.has(id):
		_is_stale = true
	if store.part(id).is_empty() and selection.has(id) and not store.is_held(id):
		selection.remove([id])


func _on_parts_settled() -> void:
	selection.prune(func(id): return not store.part(id).is_empty())
	_is_stale = true


# Build mode needs the pointer, which first person takes away.
func _on_first_person_changed(on: bool) -> void:
	if active and on:
		api.camera_rig.set_first_person.call_deferred(false)
