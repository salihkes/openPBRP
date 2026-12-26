# Tests the selection rules: click, Shift-click, groups, focus and tidying.
extends SceneTree

const Check := preload("res://tests/support/checks.gd")
const Selection := preload("res://plugins/build/selection.gd")

var check := Check.new()
var changes := 0


func _initialize() -> void:
	_test_clicks()
	_test_focus_and_order()
	_test_groups()
	_test_tidying()
	check.finish(self, "test_selection", 25)


func _fresh() -> Selection:
	var selection := Selection.new()
	changes = 0
	selection.changed.connect(func(): changes += 1)
	return selection


func _test_clicks() -> void:
	var selection := _fresh()
	selection.click([4], false)
	check.same(selection.ids, [4] as Array[int], "click selects")
	selection.click([7], false)
	check.same(selection.ids, [7] as Array[int], "click replaces")
	selection.click([4], true)
	check.same(selection.ids, [7, 4] as Array[int], "Shift-click adds")
	selection.click([7], true)
	check.same(selection.ids, [4] as Array[int], "Shift-click on a selected part removes it")
	selection.click([], true)
	check.same(selection.ids, [4] as Array[int], "Shift-click on nothing keeps the selection")
	selection.click([], false)
	check.ok(selection.is_empty(), "click on nothing clears")
	check.same(changes, 5, "one signal per real change")
	selection.click([], false)
	check.same(changes, 5, "no signal when nothing changed")


func _test_focus_and_order() -> void:
	var selection := _fresh()
	check.same(selection.focus(), 0, "no focus when empty")
	selection.add([1, 2, 3])
	check.same(selection.focus(), 3, "the last added is the focus")
	selection.add([1])
	check.same(selection.ids, [2, 3, 1] as Array[int], "adding again moves to the end")
	check.same(selection.focus(), 1, "and makes it the focus")
	selection.add([5, 5, 6])
	check.same(selection.ids, [2, 3, 1, 5, 6] as Array[int], "no part twice")
	selection.remove([1, 6])
	check.same(selection.focus(), 5, "focus falls back when the last goes")
	selection.replace([9, 9, 8])
	check.same(selection.ids, [9, 8] as Array[int], "replace keeps each once")


func _test_groups() -> void:
	var groups := {1: 0, 2: 5, 3: 5, 4: 6, 5: 5}
	check.same(Selection.with_group(1, 0, groups), [1], "an ungrouped part comes alone")
	check.same(Selection.with_group(2, 5, groups), [2, 3, 5], "a grouped part brings its group")
	check.same(Selection.with_group(4, 6, groups), [4], "a group of one")
	check.same(Selection.with_group(9, 5, groups), [9], "a part outside the listing comes alone")
	var selection := _fresh()
	selection.click(Selection.with_group(3, 5, groups), false)
	selection.click([1], true)
	selection.click(Selection.with_group(2, 5, groups), true)
	check.same(selection.ids, [1] as Array[int],
			"Shift-click on a selected group removes all of it")
	selection.click([2], true)
	selection.click(Selection.with_group(3, 5, groups), true)
	check.same(selection.ids, [1, 2, 3, 5] as Array[int], "a half-selected group is completed")


func _test_tidying() -> void:
	var selection := _fresh()
	selection.replace([1, 2, 3, 4])
	selection.prune(func(id): return id % 2 == 0)
	check.same(selection.ids, [2, 4] as Array[int], "prune forgets what no longer exists")
	selection.rename(2, 20)
	check.same(selection.ids, [20, 4] as Array[int], "rename follows a part to its new id")
	selection.rename(99, 1)
	check.same(selection.ids, [20, 4] as Array[int], "renaming an unknown part changes nothing")
	selection.clear()
	check.ok(selection.is_empty() and not selection.has(20), "clear")
