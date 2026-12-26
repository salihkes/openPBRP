# A stand-in for the node that shows the other players: its children are their balls.
extends Node3D

var balls := {}


func add_ball(id: int, at: Vector3) -> Node3D:
	var ball: Node3D = load("res://tests/sound/ball_stub.gd").new()
	add_child(ball)
	ball.global_position = at
	balls[id] = ball
	return ball


func node_for(id: int) -> Node3D:
	return balls.get(id)
