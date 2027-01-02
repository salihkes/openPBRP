# A Game whose clock stands where a render script sets it, so moving things pose the same each run.
extends "res://tests/core/stand_in_game.gd"

var now := 0.0


func clock() -> float:
	return now
