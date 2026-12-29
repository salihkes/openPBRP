# Five leaning bars that light up with the share of a server's places that are taken.
extends HBoxContainer

const COUNT := 5
const BAR_SIZE := Vector2(14, 28)


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 7)
	for index in COUNT:
		add_child(bar(BAR_SIZE, false))


# One player already lights a bar; the last one lights only when the server is full.
static func lit(online: int, capacity: int) -> int:
	if online <= 0:
		return 0
	return COUNT if online >= capacity else mini(COUNT - 1, ceili(online * COUNT / float(capacity)))


static func bar(dimensions: Vector2, is_lit: bool) -> Panel:
	var made := Panel.new()
	made.custom_minimum_size = dimensions
	made.mouse_filter = MOUSE_FILTER_IGNORE
	made.theme_type_variation = _look(is_lit)
	return made


func fill(online: int, capacity: int) -> void:
	var count := lit(online, capacity)
	for index in COUNT:
		get_child(index).theme_type_variation = _look(index < count)


static func _look(is_lit: bool) -> StringName:
	return &"LitBar" if is_lit else &"UnlitBar"
