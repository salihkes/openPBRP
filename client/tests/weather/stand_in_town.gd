# A few plain building shapes on the stand-in planet, standing in for the planet's placed scenes.
extends Node3D

# The placed-scenes node emits this when its scenes are solid; weather listens for it.
signal settled

const Rig := preload("res://tests/sky/rig.gd")
const Frame := preload("res://src/planet/surface_frame.gd")
const WORLD_LAYER := 1
const WALL_COLOR := Color(0.62, 0.50, 0.40)
const ROOF_COLOR := Color(0.45, 0.20, 0.16)
const STONE_COLOR := Color(0.42, 0.43, 0.45)
const SHED_POSTS := [Vector2(-2.7, -2.7), Vector2(2.7, -2.7), Vector2(-2.7, 2.7), Vector2(2.7, 2.7)]
const BLOCK_FIELD_NORTH := 60.0

# The slab under the shed's roof, which no weather should reach.
var shed_floor: MeshInstance3D

var _planet: Node3D
var _focus := Vector3.BACK


# Stands the shapes around a spot of the planet. Call before the planet enters the tree.
func build(planet: Node3D, focus: Vector3) -> void:
	name = "Placements"
	_planet = planet
	_focus = focus.normalized()
	planet.add_child(self)
	_house(Vector2(-9.0, 14.0))
	_solid(_box(Vector3(6.0, 4.0, 6.0), WALL_COLOR), Vector2(0.0, 16.0), 2.0, 25.0)
	_solid(_box(Vector3(9.0, 3.0, 0.4), STONE_COLOR), Vector2(9.0, 13.0), 1.5, -20.0)
	_shed(Vector2(0.0, 0.0))


func is_settled() -> bool:
	return true


func meshes() -> Array[Node]:
	return find_children("*", "MeshInstance3D", true, false)


# The weather overlay the shapes wear, or null while none wears one.
func overlay() -> Material:
	for mesh: MeshInstance3D in meshes():
		if mesh.material_overlay != null:
			return mesh.material_overlay
	return null


func dressed_count() -> int:
	var count := 0
	for mesh: MeshInstance3D in meshes():
		count += 1 if mesh.material_overlay != null else 0
	return count


# A field of boxes for measuring the cost of the overlay.
func add_block_field(count: int, spacing: float) -> void:
	var side := ceili(sqrt(count))
	for i in count:
		var cell := Vector2(i % side - side * 0.5, i / side - side * 0.5)
		var height := 3.0 + (i % 5)
		var block := _box(Vector3(3.0, height, 3.0), WALL_COLOR)
		_solid(block, cell * spacing + Vector2(0.0, BLOCK_FIELD_NORTH), height * 0.5, i * 17.0)


func _house(at: Vector2) -> void:
	_solid(_box(Vector3(7.0, 3.0, 5.0), WALL_COLOR), at, 1.5, 0.0)
	var roof := PrismMesh.new()
	roof.size = Vector3(7.6, 2.2, 5.6)
	_solid(_colored(roof, ROOF_COLOR), at, 4.1, 0.0)


# A flat roof on four posts over its own floor slab: somewhere to stand out of the rain.
func _shed(at: Vector2) -> void:
	_solid(_box(Vector3(6.0, 0.25, 6.0), ROOF_COLOR), at, 3.0, 0.0)
	shed_floor = _box(Vector3(5.6, 0.1, 5.6), STONE_COLOR)
	_solid(shed_floor, at, 0.05, 0.0)
	for corner: Vector2 in SHED_POSTS:
		_solid(_box(Vector3(0.3, 3.0, 0.3), STONE_COLOR), at + corner, 1.5, 0.0)


func _box(size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _colored(mesh, color)


func _colored(mesh: Mesh, color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	return instance


# Stands a mesh upright on the ground at an offset (east, north) in metres, with a collider.
func _solid(instance: MeshInstance3D, at: Vector2, height: float, heading: float) -> void:
	var up := Rig.offset(_focus, _planet.radius, at)
	var east := Frame.east(up)
	var basis := Basis(east, up, east.cross(up)).rotated(up, deg_to_rad(heading))
	var ground: float = _planet.surface_radius(up)
	instance.transform = Transform3D(basis, up * (ground + height))
	var body := StaticBody3D.new()
	body.collision_layer = WORLD_LAYER
	var shape := CollisionShape3D.new()
	shape.shape = instance.mesh.create_convex_shape()
	body.add_child(shape)
	instance.add_child(body)
	add_child(instance)
