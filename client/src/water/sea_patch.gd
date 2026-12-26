# Builds a cap of sea surface that is finest under the viewer and reaches right around the planet.
extends RefCounted

const SEGMENTS := 72
const FIRST_RING := 0.4
const RING_GROWTH := 1.15


# A sphere of the given radius centred on the origin, its rings gathered around +Y.
static func build(radius: float) -> ArrayMesh:
	var arcs := PackedFloat32Array([0.0])
	var arc := FIRST_RING
	while arc < PI * radius:
		arcs.append(arc)
		arc *= RING_GROWTH
	arcs.append(PI * radius)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in arcs.size():
		var angle := arcs[ring] / radius
		for segment in SEGMENTS + 1:
			var turn := TAU * segment / SEGMENTS
			var direction := Vector3(sin(angle) * cos(turn), cos(angle), sin(angle) * sin(turn))
			tool.set_normal(direction)
			tool.add_vertex(direction * radius)
	for ring in arcs.size() - 1:
		for segment in SEGMENTS:
			_add_quad(tool, ring * (SEGMENTS + 1) + segment)
	return tool.commit()


# Two triangles between corner a on one ring and its neighbours on the next, fronting outward.
static func _add_quad(tool: SurfaceTool, a: int) -> void:
	var b := a + SEGMENTS + 1
	for index: int in [a, b, a + 1, a + 1, b, b + 1]:
		tool.add_index(index)
