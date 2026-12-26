# Draws the font showcase into output/ui: every script's line in the chat history and in bubbles.
extends "res://tests/ui/ui_test.gd"

const WindowWake := preload("res://tests/support/window.gd")
const Canvas := preload("res://tests/ui/render_canvas.gd")
const SHOWCASE := "res://tests/ui/font_showcase.gd"
const COVERAGE := "res://src/ui/font_coverage.gd"
const SIZE := Vector2i(1152, 720)
const FRAMES := 40
const LATE_FRAMES := 120


func run() -> void:
	fewest_checks = 0
	WindowWake.stay_awake(self)
	var first := await _show()
	await first.save("fonts_native", FRAMES)
	first.queue_free()
	await load(COVERAGE).forget()
	await settle()
	packs.frames = LATE_FRAMES
	packs.quick = ["countryball"]
	var late := await _show()
	await late.save("fonts_native_before", FRAMES)
	await late.save("fonts_native_after", LATE_FRAMES * 2)


# A canvas showing the showcase.
func _show() -> SubViewport:
	var canvas := Canvas.new(SIZE)
	root.add_child(canvas)
	canvas.add_child(load(SHOWCASE).new())
	await settle()
	return canvas
