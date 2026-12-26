# The Planet dock: a planet's settings, and seating, bending and locating the selected nodes.
@tool
extends VBoxContainer

const Frame := preload("res://src/planet/surface_frame.gd")
const PLACEMENTS := "Placements"
const META_CURVE := &"curve"
const NO_PLANET := "Select a node of a planet scene."
const PREVIEW_HINT := "Show curved scenes bent in the editor. Scenes are saved flat either way."
# Planet property -> [lowest, highest, step] of its field.
const SETTINGS := {
	"radius": [1.0, 100000.0, 0.001],
	"relief": [0.0, 1000.0, 0.1],
	"detail": [0.25, 2.0, 0.05],
}

var undo_redo: EditorUndoRedoManager

var _planet: Node3D
var _title := Label.new()
var _fields := {}
var _readout := Label.new()
var _latitude := SpinBox.new()
var _longitude := SpinBox.new()
var _preview := CheckButton.new()
var _curve := CheckBox.new()


func _init() -> void:
	add_child(_title)
	add_child(_settings_grid())
	add_child(HSeparator.new())
	_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_readout)
	add_child(_move_row())
	add_child(_button("Seat selection", seat_selection,
		"Snap the selected nodes onto the ground under them, upright, keeping heading and scale."))
	_curve.text = "Bend selection round the planet"
	_curve.tooltip_text = "Sets the 'curve' metadata of the selected placed scenes."
	_curve.toggled.connect(set_curve)
	add_child(_curve)
	_preview.text = "Curvature preview"
	_preview.tooltip_text = PREVIEW_HINT
	_preview.toggled.connect(set_preview)
	add_child(_preview)


func _process(_delta: float) -> void:
	var nodes := selected()
	_planet = planet_of(nodes[0]) if not nodes.is_empty() else _edited_planet()
	_title.text = "Planet: %s" % _planet.name if _planet != null else NO_PLANET
	for property: String in _fields:
		_show_setting(property)
	_readout.text = _describe(nodes[0]) if not nodes.is_empty() else ""
	var placements := _placements()
	_preview.disabled = placements == null
	if placements != null:
		_preview.set_pressed_no_signal(placements.preview_curvature)
	_curve.disabled = nodes.is_empty() or placements == null
	if not _curve.disabled:
		_curve.set_pressed_no_signal(placements.is_curved(nodes[0]))


# What the dock says about the first selected node: where it is and how high it stands.
func readout() -> String:
	return _readout.text


# The selected 3D nodes that stand on a planet.
func selected() -> Array[Node3D]:
	var found: Array[Node3D] = []
	for node in EditorInterface.get_selection().get_selected_nodes():
		if node is Node3D and planet_of(node) != null and planet_of(node) != node:
			found.append(node)
	return found


# The planet a node belongs to: itself or the nearest ancestor that is one.
func planet_of(node: Node) -> Node3D:
	while node != null:
		if node.has_method("spawn_transform"):
			return node
		node = node.get_parent()
	return null


func seat_selection() -> void:
	for node in selected():
		_move(node, _direction_of(node), "Seat on planet")


func move_selection_to(latitude: float, longitude: float) -> void:
	for node in selected():
		_move(node, Frame.direction(latitude, longitude), "Move on planet")


func set_preview(is_shown: bool) -> void:
	var placements := _placements()
	if placements != null:
		placements.preview_curvature = is_shown


func set_curve(is_curved: bool) -> void:
	undo_redo.create_action("Bend round planet")
	for node in selected():
		undo_redo.add_do_method(node, "set_meta", META_CURVE, is_curved)
		undo_redo.add_undo_method(node, "set_meta", META_CURVE, node.get_meta(META_CURVE, false))
	undo_redo.commit_action()


func _settings_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	for property: String in SETTINGS:
		var title := Label.new()
		title.text = property.capitalize()
		grid.add_child(title)
		var field := SpinBox.new()
		field.min_value = SETTINGS[property][0]
		field.max_value = SETTINGS[property][1]
		field.step = SETTINGS[property][2]
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.value_changed.connect(_set_setting.bind(property))
		grid.add_child(field)
		_fields[property] = field
	return grid


func _move_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	for field: SpinBox in [_latitude, _longitude]:
		field.step = 0.0001
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(field)
	_latitude.min_value = -90.0
	_latitude.max_value = 90.0
	_latitude.prefix = "lat"
	_longitude.min_value = -180.0
	_longitude.max_value = 180.0
	_longitude.prefix = "lon"
	var move := func() -> void: move_selection_to(_latitude.value, _longitude.value)
	row.add_child(_button("Move there", move,
		"Move the selected nodes to this latitude and longitude and seat them."))
	return row


func _button(title: String, pressed: Callable, hint: String) -> Button:
	var button := Button.new()
	button.text = title
	button.tooltip_text = hint
	button.pressed.connect(pressed)
	return button


func _show_setting(property: String) -> void:
	var field: SpinBox = _fields[property]
	field.editable = _planet != null
	if _planet != null and not field.get_line_edit().has_focus():
		field.set_value_no_signal(_planet.get(property))


func _set_setting(value: float, property: String) -> void:
	if _planet == null:
		return
	undo_redo.create_action("Set planet %s" % property)
	undo_redo.add_do_property(_planet, property, value)
	undo_redo.add_undo_property(_planet, property, _planet.get(property))
	undo_redo.commit_action()


func _edited_planet() -> Node3D:
	var edited := EditorInterface.get_edited_scene_root()
	return edited as Node3D if edited != null and edited.has_method("spawn_transform") else null


func _placements() -> Node:
	var found := _planet.get_node_or_null(PLACEMENTS) if _planet != null else null
	return found if found != null and found.has_method("is_curved") else null


func _direction_of(node: Node3D) -> Vector3:
	return planet_of(node).to_local(node.global_position).normalized()


func _describe(node: Node3D) -> String:
	var planet := planet_of(node)
	var from_centre := planet.to_local(node.global_position)
	if from_centre.is_zero_approx():
		return "%s is at the planet's centre." % node.name
	var place := Frame.coordinates(from_centre.normalized())
	planet.load_detail_at(from_centre.normalized())
	return "%s\nLatitude %.4f°  Longitude %.4f°\n%.2f m above the ground, %.2f m above the sea" % [
		node.name, place.x, place.y,
		from_centre.length() - planet.surface_radius(from_centre.normalized()),
		from_centre.length() - planet.sea_radius,
	]


# Stands a node on the ground at a direction, upright, keeping its heading and scale.
func _move(node: Node3D, direction: Vector3, action: String) -> void:
	var planet := planet_of(node)
	if direction.is_zero_approx():
		return
	planet.load_detail_at(direction)
	var facing := (planet.global_basis.inverse() * node.global_basis).orthonormalized()
	var size := Basis.from_scale(node.global_basis.get_scale())
	var upright := Frame.upright(direction, facing) * size
	var on_ground: Vector3 = direction * planet.base_surface_radius(direction)
	var seated: Transform3D = planet.global_transform * Transform3D(upright, on_ground)
	undo_redo.create_action(action)
	undo_redo.add_do_property(node, "global_transform", seated)
	undo_redo.add_undo_property(node, "global_transform", node.global_transform)
	undo_redo.commit_action()
