# A stand-in for the flat camera in the web check: one camera that never steers.
extends Node3D

var camera := Camera3D.new()


func _init() -> void:
	add_child(camera)


func set_active(_active: bool) -> void:
	pass
