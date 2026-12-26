# A stand-in for the player in the web check: slides over a smooth ball as it is told to.
extends Node3D

signal teleported

const SurfaceFrame := preload("res://src/planet/surface_frame.gd")
const SPEED := 4.0


class Body:
	extends Node3D

	var first_person := false


var body := Body.new()

var _view := Vector3.UP
var _move := Vector2.ZERO


func _init() -> void:
	add_child(body)


func _process(delta: float) -> void:
	var up := global_position.normalized()
	var radius := global_position.length()
	var step := (_view * _move.y + _view.cross(up) * _move.x) * SPEED * delta
	var to := (global_position + step).normalized()
	_view = SurfaceFrame.carry(_view, up, to)
	global_position = to * radius


func view_forward() -> Vector3:
	return _view


func set_view_forward(direction: Vector3) -> void:
	_view = SurfaceFrame.level(direction, global_position.normalized(), _view)


func set_move_override(vector: Vector2, _run: bool, _jump: bool) -> void:
	_move = vector


func clear_move_override() -> void:
	_move = Vector2.ZERO


func set_in_vr(_active: bool) -> void:
	pass
