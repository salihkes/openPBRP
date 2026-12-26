# Writes the flat scene the save tests place on the Earth: a long floor with a wall on it.
extends RefCounted

# What the planet generates around a placed scene; none of it may reach a saved file.
const GENERATED := ["ArrayMesh", "BentCollision", "Foundation", "Terrain", "Tiles", "Water", "Sea_",
		"Lakes"]
const FLOOR := "Floor"


static func write(path: String) -> void:
	var house := Node3D.new()
	house.name = "House"
	var floor_node := MeshInstance3D.new()
	floor_node.name = FLOOR
	floor_node.mesh = PlaneMesh.new()
	floor_node.mesh.size = Vector2(80, 30)
	house.add_child(floor_node)
	floor_node.owner = house
	var wall := MeshInstance3D.new()
	wall.name = "Wall"
	wall.mesh = BoxMesh.new()
	wall.mesh.size = Vector3(60, 5, 1)
	wall.position = Vector3(0, 2.5, 10)
	house.add_child(wall)
	wall.owner = house
	var packed := PackedScene.new()
	packed.pack(house)
	ResourceSaver.save(packed, path)
	house.free()
