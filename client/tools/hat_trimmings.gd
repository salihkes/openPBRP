# The bent lathe, bow and jewel that civilian and ceremonial hats share.
extends "res://tools/wearable.gd"

const ROUND := 32
const SMOOTH := 48
const CREAM := "#fff0cc"
const BRASS := "#f0b942"


# A lathed profile whose points are then each moved by bend.
func _shape(solid: Solid, profile: Array, bend: Callable, steps := ROUND) -> void:
	var start := solid.points.size()
	solid.lathe(profile, steps)
	for i in range(start, solid.points.size()):
		solid.points[i] = bend.call(solid.points[i])


func _bow(at: Transform3D, cloth: String) -> void:
	var silk := _solid(cloth, at, FINE)
	for side: float in SIDES:
		var turn := Basis(Vector3.UP, side * 0.18) * Basis(Vector3.BACK, side * 0.09)
		silk.blob(Vector3(0.2 * side, 0.0, 0.0), Vector3(0.2, 0.15, 0.067), 10, 5, turn)
	silk.box(Vector3(0.0, 0.0, -0.04), Vector3(0.15, 0.21, 0.13))


func _jewel(at: Transform3D, colour: String, size: Vector2) -> void:
	var edge := Vector3(size.x, size.y, 0.08)
	_solid(BRASS, at, FINE).blob(Vector3.ZERO, edge, 10, 6)
	_solid(colour, at, BARE).blob(Vector3.FORWARD * 0.06, edge * 0.77, 8, 4)
	var light := Vector3(edge.x * 0.2, edge.y * 0.3, -0.109)
	_solid(CREAM, at, BARE).blob(light, Vector3(0.03, 0.032, 0.018), 6, 4)
