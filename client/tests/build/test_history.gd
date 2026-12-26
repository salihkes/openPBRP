# Tests the undo and redo history on its own: order, the redo tail, renames and its length.
extends SceneTree

const Check := preload("res://tests/support/checks.gd")
const History := preload("res://plugins/build/history.gd")

var check := Check.new()


func _initialize() -> void:
	_test_undo_and_redo_in_order()
	_test_a_new_change_drops_the_redo_tail()
	_test_drop()
	_test_rename()
	_test_length()
	check.finish(self, "test_history", 24)


static func _record(label: String) -> Dictionary:
	return {"before": {1: {"id": 1, "label": label + " before"}}, "after": {1: {"id": 1}}}


func _test_undo_and_redo_in_order() -> void:
	var history := History.new()
	check.ok(not history.can_undo() and not history.can_redo(), "empty history")
	check.same(history.undo(), {}, "undo on empty gives nothing")
	check.same(history.redo(), {}, "redo on empty gives nothing")
	var a := _record("a")
	var b := _record("b")
	var c := _record("c")
	for record: Dictionary in [a, b, c]:
		history.add(record)
	check.ok(is_same(history.undo(), c), "undo gives the newest")
	check.ok(is_same(history.undo(), b), "then the one before")
	check.ok(history.can_undo() and history.can_redo(), "in the middle both ways are open")
	check.ok(is_same(history.redo(), b), "redo gives back the last undone")
	check.ok(is_same(history.redo(), c), "then the next")
	check.ok(not history.can_redo(), "nothing left to redo")
	check.ok(is_same(history.undo(), c), "undo again")
	check.ok(is_same(history.undo(), b), "undo again")
	check.ok(is_same(history.undo(), a), "down to the first")
	check.ok(not history.can_undo(), "nothing left to undo")


func _test_a_new_change_drops_the_redo_tail() -> void:
	var history := History.new()
	var a := _record("a")
	var d := _record("d")
	history.add(a)
	history.add(_record("b"))
	history.add(_record("c"))
	history.undo()
	history.undo()
	history.add(d)
	check.ok(not history.can_redo(), "undone changes cannot be redone after a new one")
	check.ok(is_same(history.undo(), d), "the new change is the newest")
	check.ok(is_same(history.undo(), a), "and the first is still under it")


func _test_drop() -> void:
	var history := History.new()
	var a := _record("a")
	var b := _record("b")
	history.add(a)
	history.add(b)
	history.drop(b)
	check.ok(not history.can_redo(), "a dropped record cannot be redone")
	check.ok(is_same(history.undo(), a), "the one before it is next to undo")
	history.drop(_record("never added"))
	check.ok(history.can_redo(), "dropping an unknown record changes nothing")


func _test_rename() -> void:
	var history := History.new()
	var made := {"before": {7: null}, "after": {7: {"id": 7}}}
	var moved := {"before": {7: {"id": 7}, 8: {"id": 8}}, "after": {7: {"id": 7}, 8: {"id": 8}}}
	history.add(made)
	history.add(moved)
	history.rename(7, 70)
	check.ok(made["before"].has(70) and made["before"][70] == null, "a missing part is renamed")
	check.same(made["after"][70]["id"], 70, "a part is renamed inside its state")
	check.ok(not moved["before"].has(7) and moved["after"][70]["id"] == 70, "in every record")
	check.same(moved["after"][8]["id"], 8, "others are left alone")


func _test_length() -> void:
	var history := History.new()
	for i in History.LONGEST + 25:
		history.add(_record(str(i)))
	var undone := 0
	while history.can_undo():
		history.undo()
		undone += 1
	check.same(undone, History.LONGEST, "the history keeps only so many changes")
