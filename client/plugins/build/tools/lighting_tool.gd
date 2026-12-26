# Lighting (U): puts a point light or a spotlight on the selected parts and sets how it shines.
extends "res://plugins/build/tools/tool.gd"

const KIND_LABELS := ["None", "Point", "Spot"]
const FACE_COLUMNS := 3
const NOTE := "Only the lights nearest to each player shine: %d at this quality."
const Lamps := preload("res://plugins/build/lamps.gd")

var _kinds: GridContainer
var _faces: GridContainer
var _fields := {}
var _color: Array[LineEdit] = []
var _spot_rows: Array[Control] = []
var _note: Label


func _init(owner: Node) -> void:
	super(owner)
	name = "lighting"
	title = "Lighting"
	key = KEY_U
	tint = Color8(17, 17, 17)


func build(into: VBoxContainer) -> void:
	_kinds = Widgets.choices(KIND_LABELS, _set_kind)
	into.add_child(Widgets.row("Light", [_kinds]))
	_add_field(into, "Range (studs)", "range")
	_add_field(into, "Brightness", "brightness")
	_color = _add_triple(into, "Colour RGB", "Colour", _set_channel)
	_spot_rows.append(_add_field(into, "Angle (degrees)", "angle"))
	_faces = Widgets.choices(Parts.FACE_LABELS, _set_face, FACE_COLUMNS)
	_spot_rows.append(Widgets.row("Face", [_faces]))
	into.add_child(_spot_rows[-1])
	_note = Widgets.caption("")
	into.add_child(_note)


func refresh() -> void:
	_note.text = NOTE % Lamps.most()
	var kind: Variant = _shared("kind")
	Widgets.set_choice(_kinds, Parts.LIGHT_KINDS.find(kind))
	for row in _spot_rows:
		row.visible = kind == Parts.SPOT
	var reach: Variant = _shared("range")
	Widgets.set_number(_fields["range"], null if reach == null else Units.studs(reach))
	Widgets.set_number(_fields["brightness"], _shared("brightness"))
	Widgets.set_number(_fields["angle"], _shared("angle"))
	var face: Variant = _shared("face")
	Widgets.set_choice(_faces, -1 if face == null else face)
	var color: Variant = _shared("color")
	for i in TRIPLE:
		var level: Variant = null if color == null else roundf(color[i] * Parts.BRIGHTEST_CHANNEL)
		Widgets.set_number(_color[i], level)


func _shared(field: String) -> Variant:
	return editor.common(func(part): return part["light"][field])


func _add_field(into: VBoxContainer, label: String, field: String) -> Control:
	_fields[field] = Widgets.number_field(_set_number.bind(field))
	_fields[field].name = field.capitalize()
	var line := Widgets.row(label, [_fields[field]])
	into.add_child(line)
	return line


# A light that is switched on for the first time starts as far-reaching as its kind usually is.
func _set_kind(index: int) -> void:
	var kind: String = Parts.LIGHT_KINDS[index]
	editor.alter(func(part):
		if part["light"]["kind"] == Parts.UNLIT and kind != Parts.UNLIT:
			part["light"]["range"] = Parts.SPOT_RANGE if kind == Parts.SPOT else Parts.POINT_RANGE
		part["light"]["kind"] = kind
	)


func _set_number(value: float, field: String) -> void:
	var limits := {
		"range": Parts.LONGEST_LIGHT, "brightness": Parts.BRIGHTEST_LIGHT,
		"angle": Parts.WIDEST_LIGHT,
	}
	var amount := Units.metres(value) if field == "range" else value
	editor.alter(func(part): part["light"][field] = clampf(amount, 0.0, limits[field]))


func _set_channel(value: float, index: int) -> void:
	var level := _channel(value)
	editor.alter(func(part):
		var color: Color = part["light"]["color"]
		color[index] = level
		part["light"]["color"] = color
	)


func _set_face(index: int) -> void:
	editor.alter(func(part): part["light"]["face"] = index)
