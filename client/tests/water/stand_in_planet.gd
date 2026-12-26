# A small stand-in planet for tests: rolling hills and sea beds with the planet module's interface.
extends Node3D

const Frame := preload("res://src/planet/surface_frame.gd")
const GLOBE_COLUMNS := 256
const GLOBE_ROWS := 128
const PATCH_CELLS := 160
const PATCH_SPACING := 0.75
const RELIEF := 5.0
const LAND := Color(0.23, 0.42, 0.16)
const SAND := Color(0.72, 0.64, 0.44)
const ROCK := Color(0.36, 0.33, 0.30)

var radius := 637.494
var sea_radius := 637.494
# The fine patch of ground is built around this direction.
var focus := Vector3(0.0, 0.0, 1.0)


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.95
	for mesh: ArrayMesh in [_globe(), _patch()]:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = material
		add_child(node)


func surface_radius(direction: Vector3) -> float:
	var d := direction.normalized()
	var hills := sin(d.x * 43.0 + 1.3) * sin(d.y * 37.0 - 0.4) + 0.6 * sin(d.z * 71.0 + d.x * 29.0)
	var ripples := 0.12 * sin(d.x * 311.0) * sin(d.z * 287.0 + d.y * 263.0)
	return radius + RELIEF * (hills * 0.6 + ripples) + 0.8


func water_radius(direction: Vector3) -> float:
	return sea_radius if surface_radius(direction) < sea_radius else 0.0


func _globe() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in GLOBE_ROWS + 1:
		for column in GLOBE_COLUMNS + 1:
			var lat := PI * (0.5 - float(row) / GLOBE_ROWS)
			var lon := TAU * float(column) / GLOBE_COLUMNS
			_add_vertex(tool, Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon)), -0.6)
	_add_grid_faces(tool, GLOBE_COLUMNS, GLOBE_ROWS)
	tool.generate_normals()
	return tool.commit()


func _patch() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var east := Frame.east(focus)
	var north := Frame.north(focus)
	var half := PATCH_CELLS * PATCH_SPACING * 0.5
	for row in PATCH_CELLS + 1:
		for column in PATCH_CELLS + 1:
			var along := east * (column * PATCH_SPACING - half)
			var across := north * (half - row * PATCH_SPACING)
			_add_vertex(tool, (focus * radius + along + across).normalized(), 0.0)
	_add_grid_faces(tool, PATCH_CELLS, PATCH_CELLS)
	tool.generate_normals()
	return tool.commit()


func _add_vertex(tool: SurfaceTool, direction: Vector3, lift: float) -> void:
	var height := surface_radius(direction)
	var above := height - sea_radius
	var soil := SAND.lerp(LAND, smoothstep(0.2, 1.2, above))
	tool.set_color(soil.lerp(ROCK, smoothstep(3.5, 6.0, above)))
	tool.add_vertex(direction * (height + lift))


func _add_grid_faces(tool: SurfaceTool, columns: int, rows: int) -> void:
	for row in rows:
		for column in columns:
			_add_quad(tool, row * (columns + 1) + column, columns + 1)


func _add_quad(tool: SurfaceTool, a: int, row_length: int) -> void:
	var b := a + row_length
	for index: int in [a, a + 1, b, a + 1, b + 1, b]:
		tool.add_index(index)
