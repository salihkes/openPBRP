# Move (Z): arrows move the selection in steps, and a part can be dragged over what is under it.
extends "res://plugins/build/tools/tool.gd"

const MODES := [Moves.GLOBAL, Moves.LOCAL, Moves.LAST]
const MODE_LABELS := ["Global", "Local", "Last"]
const MODE_NOTES := [
	"Global: east, north and up where the selection stands.",
	"Local: each part's own axes.",
	"Last: the axes of the part selected last.",
]
const PLACE := "Lat %.4f\u00b0  Lon %.4f\u00b0  Height %.1f studs"

var mode: String = Moves.GLOBAL

var _place: Label


func _init(owner: Node) -> void:
	super(owner)
	name = "move"
	title = "Move"
	key = KEY_Z
	tint = Color8(255, 176, 0)
	handles = Handles.ARROWS


func build(into: VBoxContainer) -> void:
	_add_modes(into, "Axes", MODE_LABELS, MODE_NOTES)
	_add_increment(into, "studs")
	_place = Widgets.caption("")
	into.add_child(_place)
	set_mode(0)


func refresh() -> void:
	var focus: Dictionary = editor.focus_part()
	_place.visible = not focus.is_empty()
	if not focus.is_empty():
		var place := Units.coordinates(focus["at"], editor.planet_radius())
		_place.text = PLACE % [place.x, place.y, Units.studs(place.z)]


func drags_freely() -> bool:
	return true


func increment() -> float:
	return Units.metres(step)


func frame(parts: Array, focus: Dictionary) -> Basis:
	return Moves.frame(mode, parts, focus)


func boxed(parts: Array, focus: Dictionary) -> Array:
	return parts if mode == Moves.GLOBAL else [focus]


func dragged(parts: Array, basis: Basis, _pivot: Vector3, handle: int, amount: float) -> Array:
	return Moves.moved(parts, mode, basis, handle, amount)


func set_mode(index: int) -> void:
	mode = MODES[index]
	super(index)
