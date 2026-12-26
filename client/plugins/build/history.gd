# The builder's own changes in order, to undo and redo.
extends RefCounted

signal changed

const LONGEST := 300

var _records := []
var _done := 0


# A record holds each part it touched {before, after}, by id; null stands for "did not exist".
func add(record: Dictionary) -> void:
	_records.resize(_done)
	_records.append(record)
	if _records.size() > LONGEST:
		_records.pop_front()
	_done = _records.size()
	changed.emit()


# Takes back a record that the server refused whole.
func drop(record: Dictionary) -> void:
	var at := _records.find(record)
	if at < 0:
		return
	_records.remove_at(at)
	if at < _done:
		_done -= 1
	changed.emit()


func can_undo() -> bool:
	return _done > 0


func can_redo() -> bool:
	return _done < _records.size()


# The record to take back, or {} when there is none.
func undo() -> Dictionary:
	if not can_undo():
		return {}
	_done -= 1
	changed.emit()
	return _records[_done]


# The record to make again, or {} when there is none.
func redo() -> Dictionary:
	if not can_redo():
		return {}
	_done += 1
	changed.emit()
	return _records[_done - 1]


# A part that was made again has a new id; every record that knew the old one follows.
func rename(old: int, new: int) -> void:
	for record: Dictionary in _records:
		rename_in(record, old, new)


static func rename_in(record: Dictionary, old: int, new: int) -> void:
	for side: String in ["before", "after"]:
		var states: Dictionary = record[side]
		if not states.has(old):
			continue
		var state: Variant = states[old]
		states.erase(old)
		if state != null:
			state["id"] = new
		states[new] = state
