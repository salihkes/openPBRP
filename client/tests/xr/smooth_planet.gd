# A stand-in for the planet: a smooth dry ball of the real size.
extends Node3D

const RADIUS := 637.494


func surface_radius(_direction: Vector3) -> float:
	return RADIUS


func water_radius(_direction: Vector3) -> float:
	return 0.0


func surface_normal(direction: Vector3) -> Vector3:
	return direction.normalized()


func spawn_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, RADIUS))
