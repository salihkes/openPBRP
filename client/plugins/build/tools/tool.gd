# What every building tool is: a name, a key, a colour, options, and answers to keys and drags.
extends RefCounted

const Parts := preload("res://plugins/build/parts.gd")
const Units := preload("res://plugins/build/units.gd")
const Moves := preload("res://plugins/build/moves.gd")
const Handles := preload("res://plugins/build/handles.gd")
const Widgets := preload("res://plugins/build/ui/widgets.gd")
# The number pad keys that nudge, by the handle they stand for: up, down, right, left,
# forward and back.
const NUDGE_KEYS := {
	KEY_KP_8: 2, KEY_KP_2: 3, KEY_KP_6: 0, KEY_KP_4: 1, KEY_KP_9: 5, KEY_KP_1: 4,
}
const INCREMENT_KEYS := [KEY_MINUS, KEY_KP_SUBTRACT]
const INCREMENT_TIP := "Press - to type here"
const TRIPLE := 3
const CHOICE_COLUMNS := 2

# Tools reach the selection and the parts through the editor.
var editor: Node
var name := ""
var title := ""
var key := KEY_NONE
var tint := Color.BLACK
var handles := ""
# The step of handle drags and nudges, in the unit its field shows.
var step := 1.0

var _panel: VBoxContainer
var _increment_field: LineEdit
var _modes: GridContainer
var _mode_note: Label
var _mode_notes := []


func _init(owner: Node) -> void:
	editor = owner


# The tool's options, built once.
func panel() -> Control:
	if _panel == null:
		_panel = VBoxContainer.new()
		_panel.add_theme_constant_override("separation", Widgets.GAP)
		build(_panel)
	return _panel


func build(_into: VBoxContainer) -> void:
	pass


# The selection or one of its parts changed.
func refresh() -> void:
	pass


# A click before the selection sees it; true uses the click up.
func clicked(_press: Dictionary) -> bool:
	return false


# A click has just selected parts.
func picked() -> void:
	pass


func key_pressed(code: Key) -> bool:
	var nudge := nudge_of(code)
	if nudge.is_empty():
		return false
	editor.nudge(nudge[0], nudge[1])
	return true


# The handle a number pad key nudges and by how much, or [] when the key does nothing here.
func nudge_of(code: Key) -> Array:
	if handles == "" or not NUDGE_KEYS.has(code):
		return []
	return [NUDGE_KEYS[code], increment()]


func key_released(code: Key) -> bool:
	if _increment_field == null or not code in INCREMENT_KEYS:
		return false
	if not _increment_field.is_visible_in_tree():
		return false
	_increment_field.grab_focus()
	_increment_field.select_all()
	return true


func drags_freely() -> bool:
	return false


# The step handle drags and nudges snap to, in metres or radians.
func increment() -> float:
	return 0.0


# The axes the handles sit on.
func frame(parts: Array, focus: Dictionary) -> Basis:
	return Moves.frame(Moves.LAST, parts, focus)


# The parts the handles' box surrounds.
func boxed(_parts: Array, focus: Dictionary) -> Array:
	return [focus]


# What a handle drag of amount makes of parts.
func dragged(parts: Array, _basis: Basis, _pivot: Vector3, _handle: int, _amount: float) -> Array:
	return parts


# Chooses one of the modes added with _add_modes; a tool with modes keeps its own on top.
func set_mode(index: int) -> void:
	Widgets.set_choice(_modes, index)
	_mode_note.text = _mode_notes[index]
	editor.refresh_handles()


# A row of modes to choose from, with a line under it that explains the one chosen.
func _add_modes(into: VBoxContainer, label: String, labels: Array, notes: Array) -> void:
	_mode_notes = notes
	_modes = Widgets.choices(labels, set_mode)
	into.add_child(Widgets.row(label, [_modes]))
	_mode_note = Widgets.caption("")
	into.add_child(_mode_note)


func _add_increment(into: VBoxContainer, unit: String) -> void:
	_increment_field = Widgets.number_field(func(value): step = absf(value))
	_increment_field.name = "Increment"
	_increment_field.tooltip_text = INCREMENT_TIP
	Widgets.set_number(_increment_field, step)
	into.add_child(Widgets.row("Increment (%s)" % unit, [_increment_field]))


# Three number fields in a row under one label, named `named` and their place in the row.
# on_change gets the number typed and which of the three it was typed into.
func _add_triple(into: VBoxContainer, label: String, named: String,
		on_change: Callable) -> Array[LineEdit]:
	var fields: Array[LineEdit] = []
	for i in TRIPLE:
		fields.append(Widgets.number_field(on_change.bind(i)))
		fields[i].name = "%s%d" % [named, i]
	into.add_child(Widgets.row(label, fields))
	return fields


# A colour channel typed as 0 to 255, as the share of full brightness it stands for.
static func _channel(typed: float) -> float:
	return clampf(roundf(typed), 0.0, Parts.BRIGHTEST_CHANNEL) / Parts.BRIGHTEST_CHANNEL


# The labels of keys, in the keys' order.
static func _labels_of(keys: Array, labels: Dictionary) -> Array:
	return keys.map(func(entry): return labels[entry])
