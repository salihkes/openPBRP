# A green ball under a plain sky: the world as the VR pictures and the web check show it.
extends RefCounted

const GROUND := Color(0.36, 0.55, 0.3)
const SKY := Color(0.45, 0.66, 0.9)
const LIGHT := Color(0.75, 0.78, 0.85)
const SUNK := 0.02
const SEGMENTS := 256
const RINGS := 128


static func add_to(parent: Node, radius: float) -> void:
	parent.add_child(_ground(radius))
	parent.add_child(_sky())


static func _ground(radius: float) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = radius - SUNK
	ball.height = ball.radius * 2.0
	ball.radial_segments = SEGMENTS
	ball.rings = RINGS
	var paint := StandardMaterial3D.new()
	paint.albedo_color = GROUND
	ball.material = paint
	var ground := MeshInstance3D.new()
	ground.mesh = ball
	return ground


static func _sky() -> WorldEnvironment:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = LIGHT
	var world := WorldEnvironment.new()
	world.environment = environment
	return world
