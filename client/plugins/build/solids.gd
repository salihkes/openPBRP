# The five part shapes: their meshes, the points of their colliders and where a ray meets them.
extends RefCounted

# Every shape fills the unit cube from -H to H; a part's size scales it.
const H := 0.5
const SEGMENTS := 24
const RINGS := 12
const HULL_SEGMENTS := 12
const HULL_RINGS := 5
const NEARLY := 1.0e-9
# Flat faces as corner lists, counter-clockwise seen from outside.
const WEDGE_FACES := [
	[Vector3(-H, -H, -H), Vector3(H, -H, -H), Vector3(H, -H, H), Vector3(-H, -H, H)],
	[Vector3(-H, -H, H), Vector3(H, -H, H), Vector3(H, H, H), Vector3(-H, H, H)],
	[Vector3(-H, -H, -H), Vector3(-H, H, H), Vector3(H, H, H), Vector3(H, -H, -H)],
	[Vector3(-H, -H, -H), Vector3(-H, -H, H), Vector3(-H, H, H)],
	[Vector3(H, -H, -H), Vector3(H, H, H), Vector3(H, -H, H)],
]
const CORNER_FACES := [
	[Vector3(-H, -H, -H), Vector3(H, -H, -H), Vector3(H, -H, H), Vector3(-H, -H, H)],
	[Vector3(H, -H, -H), Vector3(H, H, -H), Vector3(H, -H, H)],
	[Vector3(-H, -H, -H), Vector3(H, H, -H), Vector3(H, -H, -H)],
	[Vector3(H, H, -H), Vector3(-H, -H, H), Vector3(H, -H, H)],
	[Vector3(H, H, -H), Vector3(-H, -H, -H), Vector3(-H, -H, H)],
]
# Batches hold parts from all over the planet, so the renderer is told they fill this box.
const EVERYWHERE := AABB(Vector3(-1200, -1200, -1200), Vector3(2400, 2400, 2400))
const QUAD_UVS := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]

static var _meshes := {}
static var _planes := {}
static var _hulls := {}


static func mesh(shape: String) -> Mesh:
	if not _meshes.has(shape):
		_meshes[shape] = _build_mesh(shape)
	return _meshes[shape]


# The corners of a convex collider for the shape, for a part of this size.
static func hull(shape: String, size: Vector3) -> PackedVector3Array:
	if not _hulls.has(shape):
		_hulls[shape] = _build_hull(shape)
	var points := PackedVector3Array()
	for point: Vector3 in _hulls[shape]:
		points.append(point * size)
	return points


# Where a ray first enters the unit shape: [distance in units of dir, outward normal], or []
# when it misses or starts inside.
static func ray(shape: String, from: Vector3, dir: Vector3) -> Array:
	match shape:
		"sphere":
			return _enter(_ball_span(from, dir, Vector3.ONE))
		"cylinder":
			var side := _ball_span(from, dir, Vector3(0, 1, 1))
			var ends := _plane_span(_faces("block").slice(0, 2), from, dir)
			return _enter(_narrowed(side, ends))
	return _enter(_plane_span(_faces(shape), from, dir))


# The planes of a flat-faced shape as [normal, distance] pairs; the block's x faces come first.
static func _faces(shape: String) -> Array:
	if not _planes.has(shape):
		var planes := []
		for corners: Array in _polygons(shape):
			var normal := _normal(corners)
			planes.append([normal, normal.dot(corners[0])])
		_planes[shape] = planes
	return _planes[shape]


static func _polygons(shape: String) -> Array:
	match shape:
		"wedge":
			return WEDGE_FACES
		"corner":
			return CORNER_FACES
	var faces := []
	for i in 3:
		for side: float in [1.0, -1.0]:
			var out := Vector3.ZERO
			out[i] = side * H
			var across := Vector3.ZERO
			across[(i + (1 if side > 0.0 else 2)) % 3] = H
			var along := Vector3.ZERO
			along[(i + (2 if side > 0.0 else 1)) % 3] = H
			faces.append([out - across - along, out + across - along, out + across + along,
					out - across + along])
	return faces


static func _normal(corners: Array) -> Vector3:
	var first: Vector3 = corners[0]
	var edge: Vector3 = corners[1] - first
	return edge.cross(corners[2] - first).normalized()


# [enter, exit, normal at enter] of a ray through the unit ball, or through the unit tube when
# mask leaves an axis out; [] when it misses.
static func _ball_span(from: Vector3, dir: Vector3, mask: Vector3) -> Array:
	var start := from * mask
	var step := dir * mask
	var a := step.length_squared()
	if a < NEARLY:
		return [-INF, INF, Vector3.ZERO] if start.length_squared() <= H * H else []
	var b := start.dot(step)
	var root := b * b - a * (start.length_squared() - H * H)
	if root < 0.0:
		return []
	var enter := (-b - sqrt(root)) / a
	return [enter, (-b + sqrt(root)) / a, ((start + step * enter) / H).normalized()]


# The same for the space inside a set of planes.
static func _plane_span(planes: Array, from: Vector3, dir: Vector3) -> Array:
	var span := [-INF, INF, Vector3.ZERO]
	for plane: Array in planes:
		if not _clip(span, plane, from, dir):
			return []
	return span if span[0] <= span[1] else []


# Cuts a span down to the side of one plane the shape is on; false when a ray that runs
# along the plane lies wholly outside it.
static func _clip(span: Array, plane: Array, from: Vector3, dir: Vector3) -> bool:
	var approach := dir.dot(plane[0])
	var outside: float = from.dot(plane[0]) - plane[1]
	if absf(approach) < NEARLY:
		return outside <= 0.0
	var at := -outside / approach
	if approach < 0.0 and at > span[0]:
		span[0] = at
		span[2] = plane[0]
	elif approach > 0.0:
		span[1] = minf(span[1], at)
	return true


static func _narrowed(a: Array, b: Array) -> Array:
	if a.is_empty() or b.is_empty():
		return []
	var later: Array = a if a[0] >= b[0] else b
	var span := [later[0], minf(a[1], b[1]), later[2]]
	return span if span[0] <= span[1] else []


static func _enter(span: Array) -> Array:
	if span.is_empty() or span[0] < 0.0 or span[0] == -INF:
		return []
	return [span[0], span[2]]


static func _build_mesh(shape: String) -> Mesh:
	match shape:
		"sphere":
			var ball := SphereMesh.new()
			ball.radius = H
			ball.height = 2.0 * H
			ball.radial_segments = SEGMENTS
			ball.rings = RINGS
			return ball
		"cylinder":
			var tube := CylinderMesh.new()
			tube.top_radius = H
			tube.bottom_radius = H
			tube.height = 2.0 * H
			tube.radial_segments = SEGMENTS
			tube.rings = 1
			return _turned(tube, Basis(Vector3.BACK, -PI * 0.5))
	return _flat_mesh(_polygons(shape))


# A mesh of flat faces, each with its own normal and a 0 to 1 texture square.
static func _flat_mesh(polygons: Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corners: Array in polygons:
		for i in range(1, corners.size() - 1):
			_add_triangle(tool, corners, [0, i + 1, i])
	return tool.commit()


# Adds three of a face's corners, in the order that makes the face look outward.
static func _add_triangle(tool: SurfaceTool, corners: Array, order: Array) -> void:
	var normal := _normal(corners)
	for corner: int in order:
		tool.set_normal(normal)
		tool.set_uv(QUAD_UVS[corner])
		tool.add_vertex(corners[corner])


# A copy of a built-in mesh with its points and normals turned.
static func _turned(source: PrimitiveMesh, turn: Basis) -> ArrayMesh:
	var arrays := source.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in points.size():
		points[i] = turn * points[i]
		normals[i] = turn * normals[i]
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _build_hull(shape: String) -> PackedVector3Array:
	match shape:
		"sphere":
			return _ball_hull()
		"cylinder":
			return _rings_at([-H, H], H)
	var points := []
	for corners: Array in _polygons(shape):
		_add_new(points, corners)
	return PackedVector3Array(points)


# Adds the corners that points does not hold yet.
static func _add_new(points: Array, corners: Array) -> void:
	for corner: Vector3 in corners:
		if not corner in points:
			points.append(corner)


# Both poles and rings of points between them; the rings lie around the y axis.
static func _ball_hull() -> PackedVector3Array:
	var points := PackedVector3Array([Vector3(0, H, 0), Vector3(0, -H, 0)])
	for ring in range(1, HULL_RINGS + 1):
		var tilt := PI * ring / (HULL_RINGS + 1)
		for point: Vector3 in _rings_at([cos(tilt) * H], sin(tilt) * H):
			points.append(Vector3(point.y, point.x, point.z))
	return points


# Circles of points around the x axis, one at each of the given places along it.
static func _rings_at(places: Array, radius: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for along: float in places:
		for i in HULL_SEGMENTS:
			var turn := TAU * i / HULL_SEGMENTS
			points.append(Vector3(along, cos(turn) * radius, sin(turn) * radius))
	return points
