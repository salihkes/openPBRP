# A stand-in for the player's own countryball: a real ball whose state the test sets by hand.
extends Node3D

signal teleported

const Countryball := preload("res://src/character/countryball.gd")

var body: Node3D = Countryball.new()
var state := 0


func _init() -> void:
	add_child(body)


func state_bits() -> int:
	return state
