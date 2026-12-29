# How deep the ground's quadtree goes: as deep on a larger planet as the same detail needs.
extends SceneTree

const Checks := preload("res://tests/support/checks.gd")
const Cube := preload("res://src/planet/cube_sphere.gd")


func _init() -> void:
	var checks := Checks.new()
	checks.same(Cube.level_for(637.494, 16.0), 6, "16 m cells on the usual planet")
	checks.same(Cube.level_for(1280.0, 16.0), 7, "one level more at twice the size")
	checks.same(Cube.level_for(637.494, 8.0), 7, "one level more for half the cell")
	checks.same(Cube.level_for(1.0, 16.0), 0, "a whole face where that is small enough")
	checks.finish(self, get_script().resource_path.get_file(), 4)
