# Follows the other players within earshot and says which just did something worth a sound.
extends RefCounted

const Movement := preload("res://src/sound/movement.gd")
const ROW_LENGTH := 6
const SHORTEST_STEP := 0.02
const LONGEST_STEP := 0.5

var _near := {}


# rows are [id, x, y, z, yaw, state]. Returns [id, event, strength] for each moment; players
# farther from ear than reach are not followed.
func follow(rows: Variant, ear: Vector3, reach: float, clock: float) -> Array:
	var moments := []
	if not rows is Array:
		return moments
	for row: Variant in rows:
		if not row is Array or row.size() != ROW_LENGTH or not row.all(_is_number):
			continue
		var at := Vector3(row[1], row[2], row[3])
		if at.is_zero_approx() or at.distance_to(ear) > reach:
			_near.erase(int(row[0]))
			continue
		for event: Array in _step(int(row[0]), at, int(row[5]), clock):
			moments.append([int(row[0]), event[0], event[1]])
	return moments


func forget(id: int) -> void:
	_near.erase(id)


func clear() -> void:
	_near.clear()


func _step(id: int, at: Vector3, state: int, clock: float) -> Array:
	if not _near.has(id):
		_near[id] = {"movement": Movement.new(), "at": at, "when": clock - LONGEST_STEP}
	var seen: Dictionary = _near[id]
	var before: Vector3 = seen["at"]
	var delta := clampf(clock - seen["when"], SHORTEST_STEP, LONGEST_STEP)
	var rise := (at.length() - before.length()) / delta
	var pace := (at - before).slide(at.normalized()).length() / delta
	seen["at"] = at
	seen["when"] = clock
	return seen["movement"].step(state, rise, pace, delta)


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)
