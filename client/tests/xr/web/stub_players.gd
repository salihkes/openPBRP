# A stand-in for the other players in the web check: there are none to point at.
extends Node3D

const NOBODY := 0


func pick(_origin: Vector3, _direction: Vector3, _reach := 0.0) -> int:
	return NOBODY
