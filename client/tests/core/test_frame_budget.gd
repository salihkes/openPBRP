# The shared allowance runs out within a frame, returns with the next, and is longer when covered.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const Budget := preload("res://src/core/frame_budget.gd")


func _initialize() -> void:
	_run()


func _run() -> void:
	var check := Checks.new()
	await process_frame
	check.ok(Budget.remains(), "a frame starts with time to spare")
	OS.delay_usec(Budget.ALLOWANCE_USEC)
	check.ok(not Budget.remains(), "which runs out")
	await process_frame
	check.ok(Budget.remains(), "and is back in the next frame")
	Budget.is_covered = true
	OS.delay_usec(Budget.ALLOWANCE_USEC)
	check.ok(Budget.remains(), "behind the loading screen the same work leaves time over")
	OS.delay_usec(Budget.COVERED_ALLOWANCE_USEC)
	check.ok(not Budget.remains(), "though not without end")
	Budget.is_covered = false
	check.finish(self, "test_frame_budget.gd", 5)
