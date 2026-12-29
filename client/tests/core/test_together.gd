# Calls run side by side start together and give their results in the order they were listed.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const Together := preload("res://src/core/together.gd")

var _started := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var check := Checks.new()
	var calls: Array[Callable] = [
		_after.bind(6, "slow"), _after.bind(0, "at once"), _after.bind(2, ""),
	]
	var from := get_frame()
	var found: Array = await Together.results(self, calls)
	check.same(found, ["slow", "at once", ""], "results keep the order of the calls")
	check.ok(get_frame() - from <= 8, "the wait is that of the slowest, not of all together")
	_started = 0
	var pending: Array[Callable] = [_after.bind(3, 1), _after.bind(3, 2)]
	Together.results(self, pending)
	check.same(_started, 2, "every call starts before the first has finished")
	var none: Array[Callable] = []
	check.same(await Together.results(self, none), [], "nothing to run gives nothing")
	check.finish(self, "test_together.gd", 4)


func _after(frames: int, value: Variant) -> Variant:
	_started += 1
	for i in frames:
		await process_frame
	return value
