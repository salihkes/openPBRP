# The parts the builder has selected, in the order they were picked; the last is the focus.
extends RefCounted

signal changed

var ids: Array[int] = []

var _members := {}


func focus() -> int:
	return ids[-1] if not ids.is_empty() else 0


func has(id: int) -> bool:
	return _members.has(id)


func is_empty() -> bool:
	return ids.is_empty()


func replace(picked: Array) -> void:
	_adopt(_distinct(picked))


# Adds parts; one already selected moves to the end and so becomes the focus.
func add(picked: Array) -> void:
	var again := _lookup(picked)
	_adopt(_distinct(ids.filter(func(id): return not again.has(id)) + picked))


func remove(picked: Array) -> void:
	var gone := _lookup(picked)
	_adopt(ids.filter(func(id): return not gone.has(id)))


func clear() -> void:
	_adopt([])


# What a click does: on nothing it clears; on a part it selects just that part and those
# grouped with it; with Shift held it adds them, or removes them when already selected.
func click(picked: Array, extend: bool) -> void:
	if not extend:
		replace(picked)
	elif picked.is_empty():
		return
	elif picked.all(has):
		remove(picked)
	else:
		add(picked)


# Forgets parts that are gone.
func prune(exists: Callable) -> void:
	_adopt(ids.filter(exists))


func rename(old: int, new: int) -> void:
	var at := ids.find(old)
	if at < 0:
		return
	ids[at] = new
	_members = _lookup(ids)
	changed.emit()


# The parts picked together with one part: its whole group among the parts given, or itself.
static func with_group(id: int, group: int, groups: Dictionary) -> Array:
	if group == 0:
		return [id]
	var together := []
	for other: int in groups:
		if groups[other] == group:
			together.append(other)
	return together if id in together else [id]


func _adopt(next: Array) -> void:
	var typed: Array[int] = []
	typed.assign(next)
	if typed == ids:
		return
	ids = typed
	_members = _lookup(ids)
	changed.emit()


static func _lookup(picked: Array) -> Dictionary:
	var found := {}
	for id: int in picked:
		found[id] = true
	return found


static func _distinct(picked: Array) -> Array:
	return _lookup(picked).keys()
