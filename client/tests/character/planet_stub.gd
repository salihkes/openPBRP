# A stand-in for the planet: a smooth ball with an optional hill, a sea and nothing else.
extends Node3D

var radius := 637.494
var sea_radius := 637.494
var hill_height := 0.0
var hill_direction := Vector3.UP
var hill_width := 0.02
var basin_depth := 0.0
var basin_direction := Vector3.RIGHT
var basin_width := 0.05


func surface_radius(direction: Vector3) -> float:
	var hill := hill_height * _bump(direction, hill_direction, hill_width)
	var basin := basin_depth * _bump(direction, basin_direction, basin_width)
	return radius + hill - basin


func floor_radius(direction: Vector3, _height: float) -> float:
	return surface_radius(direction)


func ceiling_radius(_direction: Vector3, _height: float) -> float:
	return INF


func has_volume_at(_direction: Vector3) -> bool:
	return false


func water_radius(direction: Vector3) -> float:
	return sea_radius if surface_radius(direction) < sea_radius else 0.0


func surface_normal(direction: Vector3) -> Vector3:
	return direction.normalized()


func spawn_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, surface_radius(Vector3.BACK)))


static func _bump(direction: Vector3, centre: Vector3, width: float) -> float:
	var away := direction.normalized().angle_to(centre.normalized())
	return smoothstep(width, 0.0, away)
