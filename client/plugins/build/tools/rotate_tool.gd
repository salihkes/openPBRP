# Rotate (C): rings turn the selection in steps about its centre, each part, or the last part.
extends "res://plugins/build/tools/tool.gd"

const MODES := [Moves.CENTER, Moves.LOCAL, Moves.LAST]
const MODE_LABELS := ["Center", "Local", "Last"]
const MODE_NOTES := [
	"Center: about the middle of the selection, on the east, up and south axes there.",
	"Local: each part about its own middle and axes.",
	"Last: about the part selected last, on its axes.",
]
# The number pad keys that turn by one step: the axis and the way round.
const TURN_KEYS := {
	KEY_KP_8: [0, 1.0], KEY_KP_2: [0, -1.0], KEY_KP_6: [1, 1.0], KEY_KP_4: [1, -1.0],
	KEY_KP_9: [2, 1.0], KEY_KP_1: [2, -1.0],
}
const DEFAULT_STEP := 15.0
const ANGLE_STEP := 0.01
const ANGLES_NOTE := "Degrees from upright and facing north."

var mode: String = Moves.CENTER

var _angles: Array[LineEdit] = []


func _init(owner: Node) -> void:
	super(owner)
	name = "rotate"
	title = "Rotate"
	key = KEY_C
	tint = Color8(75, 151, 75)
	handles = Handles.RINGS
	step = DEFAULT_STEP


func build(into: VBoxContainer) -> void:
	_add_modes(into, "Pivot", MODE_LABELS, MODE_NOTES)
	_add_increment(into, "degrees")
	_angles = _add_triple(into, "Rotation", "Rotation", _set_angle)
	into.add_child(Widgets.caption(ANGLES_NOTE))
	set_mode(0)


func refresh() -> void:
	for i in _angles.size():
		var angle: Variant = editor.common(func(part): return snappedf(_tilt(part)[i], ANGLE_STEP))
		Widgets.set_number(_angles[i], angle)


func increment() -> float:
	return deg_to_rad(step)


func frame(parts: Array, focus: Dictionary) -> Basis:
	return Moves.frame(mode, parts, focus)


func boxed(parts: Array, focus: Dictionary) -> Array:
	return parts if mode == Moves.CENTER else [focus]


func dragged(parts: Array, basis: Basis, pivot: Vector3, handle: int, amount: float) -> Array:
	return Moves.rotated(parts, mode, basis, pivot, handle, amount)


func nudge_of(code: Key) -> Array:
	if not TURN_KEYS.has(code):
		return []
	return [TURN_KEYS[code][0], TURN_KEYS[code][1] * increment()]


func set_mode(index: int) -> void:
	mode = MODES[index]
	super(index)


# A part's turn away from upright at its own spot, in degrees about x, y and z.
static func _tilt(part: Dictionary) -> Vector3:
	var upright := Units.frame(part["at"])
	var tilt := (upright.inverse() * Basis(part["turn"])).get_euler()
	return Vector3(rad_to_deg(tilt.x), rad_to_deg(tilt.y), rad_to_deg(tilt.z))


func _set_angle(degrees: float, axis_index: int) -> void:
	editor.alter(func(part):
		var tilt := _tilt(part)
		tilt[axis_index] = degrees
		var turned := Basis.from_euler(tilt * (PI / 180.0))
		part["turn"] = (Units.frame(part["at"]) * turned).get_rotation_quaternion()
	)
