# Shared geometry, skin measurements and mesh export for wearable content packs.
extends RefCounted

const BALL := "res://content/countryball/body.res"
const CONTENT := "res://content/%s/"
const PAINT := "plain.tres"
const INK := 0.085
const FINE := 0.035
const BARE := 0.0
const NODE_NAMES := {INK: "Body", FINE: "Trim", BARE: "Bare"}
const BLACK := "#17171b"
const NO_OUTLINE := "no_outline"
const OUTLINE_WIDTH := "outline_width"
const SUNK := -0.06
const FAR := 10.0
const WOODLAND := ["#647847", "#384c32", "#916940", "#292d28"]
const DESERT := ["#ebd3a2", "#c7a26a", "#735239"]
const TOP_PROBES := 12
const TOP_STEP := 0.02
const SIDES := [-1.0, 1.0]
const EYE_HEIGHT := -0.18


# One solid piece being built, in the ball's own units with the ball's middle at the origin.
class Solid:
	const TINY := 1e-9
	const BLOB_AXIS := 1e-4
	const NEARLY_ALONG := 0.2
	const BOX_CORNERS := [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]
	const BOX_FACES := [
		[Vector3.RIGHT, Vector3.UP, Vector3.BACK],
		[Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
		[Vector3.UP, Vector3.BACK, Vector3.RIGHT],
		[Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
		[Vector3.BACK, Vector3.UP, Vector3.LEFT],
		[Vector3.FORWARD, Vector3.UP, Vector3.RIGHT],
	]

	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var given := {}

	func at(point: Vector3, normal := Vector3.ZERO) -> int:
		points.append(point)
		normals.append(normal)
		if normal != Vector3.ZERO:
			given[points.size() - 1] = true
		return points.size() - 1

	# The triangle's front is turned to the side `out` points to.
	func tri(a: int, b: int, c: int, out: Vector3) -> void:
		var facing := (points[c] - points[a]).cross(points[b] - points[a])
		if facing.length_squared() < TINY * TINY:
			return
		indices.append_array([a, c, b] if facing.dot(out) < 0.0 else [a, b, c])

	func quad(a: int, b: int, c: int, d: int, out: Vector3) -> void:
		tri(a, b, c, out)
		tri(a, c, d, out)

	# A surface through rows of points, its front away from the axis from axis_a to axis_b.
	func grid(rows: Array, axis_a: Vector3, axis_b: Vector3, closed: bool) -> void:
		var base := points.size()
		var across: int = rows[0].size()
		var axis := axis_b - axis_a
		var span := maxf(axis.length_squared(), TINY)
		for row: PackedVector3Array in rows:
			for point in row:
				at(point)
		for j in rows.size() - 1:
			for i in (across if closed else across - 1):
				var a := base + j * across + i
				var b := base + j * across + (i + 1) % across
				var c := b + across
				var d := a + across
				var middle := (points[a] + points[b] + points[c] + points[d]) * 0.25
				var along := clampf((middle - axis_a).dot(axis) / span, 0.0, 1.0)
				quad(a, b, c, d, middle - (axis_a + axis * along))

	func box(centre: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
		var half := size * 0.5
		for face: Array in BOX_FACES:
			var corners := []
			for sign: Array in BOX_CORNERS:
				var across: Vector3 = face[1] * half * sign[0] + face[2] * half * sign[1]
				var point: Vector3 = face[0] * half + across
				corners.append(at(centre + turn * point, (turn * face[0]).normalized()))
			quad(corners[0], corners[1], corners[2], corners[3], turn * face[0])

	func blob(
		centre: Vector3, radii: Vector3, around := 10, rings := 6, turn := Basis.IDENTITY
	) -> void:
		var rows := []
		for j in rings + 1:
			var a := PI * j / rings
			var row := PackedVector3Array()
			for i in around:
				var b := TAU * i / around
				var out := Vector3(sin(a) * cos(b), cos(a), sin(a) * sin(b))
				row.append(centre + turn * (radii * out))
			rows.append(row)
		grid(rows, centre, centre + Vector3(0.0, BLOB_AXIS, 0.0), true)

	# Round a path of points, each with its radius, closed to a point at both ends.
	func tube(path: Array, radii: Array, around := 8, squash := 1.0) -> void:
		var base := points.size()
		var side := Vector3.RIGHT
		for j in path.size():
			var next: Vector3 = path[mini(j + 1, path.size() - 1)]
			var ahead: Vector3 = (next - path[maxi(j - 1, 0)]).normalized()
			var x := ahead.cross(Vector3.BACK)
			if x.length() < NEARLY_ALONG:
				x = ahead.cross(Vector3.RIGHT)
			x = x.normalized() * (-1.0 if j > 0 and x.dot(side) < 0.0 else 1.0)
			side = x
			var y := ahead.cross(x).normalized()
			for i in around:
				var a := TAU * i / around
				at(path[j] + (x * cos(a) + y * sin(a) * squash) * radii[j])
		for j in path.size() - 1:
			var centre: Vector3 = (path[j] + path[j + 1]) * 0.5
			for i in around:
				var a := base + j * around + i
				var b := base + j * around + (i + 1) % around
				var mid := (points[a] + points[b] + points[a + around] + points[b + around]) * 0.25
				quad(a, b, b + around, a + around, mid - centre)
		_cap(base, around, path[0], path[0] - path[1])
		_cap(base + (path.size() - 1) * around, around, path[-1], path[-1] - path[-2])

	func _cap(base: int, around: int, centre: Vector3, out: Vector3) -> void:
		var top := at(centre, out.normalized())
		for i in around:
			tri(base + i, base + (i + 1) % around, top, out)

	# A tube of one radius all along its path.
	func pipe(path: Array, radius: float, around := 8, squash := 1.0) -> void:
		var radii := []
		radii.resize(path.size())
		radii.fill(radius)
		tube(path, radii, around, squash)

	# Turned round the upright: profile [[radius, height] ...], its front on the profile's right
	# as it is walked with the axis on the left.
	func lathe(profile: Array, around: int) -> void:
		var base := points.size()
		for step: Array in profile:
			for i in around:
				var a := TAU * i / around
				at(Vector3(step[0] * sin(a), step[1], step[0] * cos(a)))
		for j in profile.size() - 1:
			var out: float = profile[j + 1][1] - profile[j][1]
			var up: float = profile[j][0] - profile[j + 1][0]
			for i in around:
				var a := TAU * (i + 0.5) / around
				var b := base + j * around + i
				var c := base + j * around + (i + 1) % around
				var facing := Vector3(sin(a), 0.0, cos(a)) * out + Vector3.UP * up
				quad(b, c, c + around, b + around, facing)


var _skin: TriangleMesh
var _width := 0.0
var _parts := []


func _init() -> void:
	var ball: Mesh = load(BALL)
	_skin = ball.generate_triangle_mesh()
	_width = ball.get_aabb().size.x


func bake(pack: String, items: Array) -> bool:
	var folder := CONTENT % pack
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	var paint := _saved_paint(folder + PAINT)
	if paint == null:
		return false
	for item: String in items:
		if not has_method("_" + item):
			push_error("No model for " + item)
			return false
		_parts.clear()
		call("_" + item)
		if _parts.is_empty() or not _save(item, folder, paint):
			push_error("Could not bake " + item)
			return false
		print("baked ", folder, item)
	return true


# Every baked piece is plain colour, carried on its vertices.
func _saved_paint(path: String) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	if ResourceSaver.save(paint, path) != OK:
		return null
	paint.take_over_path(path)
	return paint


# Pieces that share an ink width become one mesh; the width is written on its node.
func _save(item: String, folder: String, paint: Material) -> bool:
	var root := Node3D.new()
	root.name = item.to_pascal_case()
	var parts := _node_names(item)
	for ink: float in parts:
		var mesh := _mesh(ink, paint)
		if mesh == null:
			continue
		var part: String = parts[ink]
		var suffix := "" if part.to_snake_case() == item else "_" + part.to_snake_case()
		var path := "%s%s%s.res" % [folder, item, suffix]
		if ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS) != OK:
			root.free()
			return false
		mesh.take_over_path(path)
		_add_mesh(root, part, mesh, ink)
	var scene := PackedScene.new()
	var ok := scene.pack(root) == OK
	root.free()
	return ok and ResourceSaver.save(scene, "%s%s.tscn" % [folder, item]) == OK


func _node_names(_item: String) -> Dictionary:
	return NODE_NAMES


func _add_mesh(root: Node3D, part: String, mesh: Mesh, ink: float) -> void:
	var node := MeshInstance3D.new()
	node.name = part
	node.mesh = mesh
	if ink == BARE:
		node.set_meta(NO_OUTLINE, true)
	else:
		node.set_meta(OUTLINE_WIDTH, ink)
	root.add_child(node)
	node.owner = root


# A see-through piece has its own material, no ink and no shadow.
func _make_see_through(piece: MeshInstance3D, unshaded: bool, two_sided: bool) -> void:
	var glass: StandardMaterial3D = piece.mesh.surface_get_material(0).duplicate()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glass.render_priority = 1
	if two_sided:
		glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	piece.material_override = glass
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.set_meta(NO_OUTLINE, true)


func _mesh(ink: float, paint: Material) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for part: Array in _parts:
		if part[3] == ink:
			_add_part(surface, part, count)
			count += part[0].points.size()
	if count == 0:
		return null
	surface.set_material(paint)
	return surface.commit()


# Normals are the mean of a vertex's triangles, unless the piece gave its own (a box's faces).
func _add_part(surface: SurfaceTool, part: Array, base: int) -> void:
	var solid: Solid = part[0]
	var placed: Transform3D = part[1]
	var normal_basis := placed.basis.inverse().transposed()
	var smooth := PackedVector3Array()
	smooth.resize(solid.points.size())
	for t in range(0, solid.indices.size(), 3):
		var a := solid.points[solid.indices[t]]
		var b := solid.points[solid.indices[t + 1]]
		var facing := (solid.points[solid.indices[t + 2]] - a).cross(b - a)
		for k in 3:
			smooth[solid.indices[t + k]] += facing
	for i in solid.points.size():
		var normal := solid.normals[i] if solid.given.has(i) else smooth[i].normalized()
		surface.set_normal((normal_basis * normal).normalized())
		surface.set_color(part[2])
		surface.add_vertex(placed * solid.points[i])
	for index in solid.indices:
		surface.add_index(base + index)


func _solid(colour: String, placed := Transform3D.IDENTITY, ink := INK) -> Solid:
	var solid := Solid.new()
	_parts.append([solid, placed, Color(colour), ink])
	return solid


# A piece built where it lies, in the ball's own frame; it has no ink unless told.
func _skin_solid(colour: String, ink := BARE) -> Solid:
	return _solid(colour, Transform3D.IDENTITY, ink)


# How far the ball's skin is from its middle along a direction.
func _skin_r(along: Vector3) -> float:
	var hit := _skin.intersect_ray(along.normalized() * FAR, -along.normalized())
	return (hit["position"] as Vector3).length() if not hit.is_empty() else _width * 0.5


# How far out the skin is at height y in the level direction.
func _skin_at(y: float, level: Vector3) -> float:
	var out := sqrt(maxf(pow(_width * 0.5, 2.0) - y * y, 0.04))
	for i in 5:
		var r := _skin_r(Vector3(level.x * out, y, level.z * out))
		out = sqrt(maxf(r * r - y * y, 0.01))
	return out


# How high the skin stands over a ring of that radius about the upright, at its lowest.
func _skin_top(ring: float) -> float:
	var low := INF
	for a in TOP_PROBES:
		var turn := TAU * a / TOP_PROBES
		low = minf(low, _skin_over(ring, Vector3(cos(turn), 0.0, sin(turn))))
	return low


# How high the skin stands where it is `ring` out from the upright in a level direction.
func _skin_over(ring: float, level: Vector3) -> float:
	var elevation := PI * 0.5
	while elevation > 0.0:
		var out := Vector3(level.x * cos(elevation), sin(elevation), level.z * cos(elevation))
		var r := _skin_r(out)
		if r * cos(elevation) >= ring:
			return r * sin(elevation)
		elevation -= TOP_STEP
	return 0.0


# Where a hat made standing on the origin goes: on the skin under its rim, sunk a little, tipped.
func _on_top(rim: float, sink := 0.1, tilt := 0.1, back := 0.06, roll := 0.0) -> Transform3D:
	var turn := Basis(Vector3.RIGHT, tilt) * Basis(Vector3.BACK, roll)
	return Transform3D(turn, Vector3(0.0, _skin_top(rim) - sink, back))


# The level direction at an angle round the upright: 0 the front, PI/2 the ball's own right.
func _level(angle: float) -> Vector3:
	return Vector3(sin(angle), 0.0, -cos(angle))


# A point `grow` outside the skin at height y, round at an angle.
func _at(y: float, angle: float, grow := 0.0) -> Vector3:
	return _level(angle) * (_skin_at(y, _level(angle)) + grow) + Vector3(0.0, y, 0.0)


# A point `grow` outside the skin along a direction.
func _on(along: Vector3, grow := 0.0) -> Vector3:
	return along.normalized() * (_skin_r(along) + grow)


# A turn whose own y is along `y` and whose z is as near `toward` as that leaves.
func _frame(y: Vector3, toward: Vector3) -> Basis:
	var up := y.normalized()
	var z := (toward - up * toward.dot(up)).normalized()
	return Basis(up.cross(z), up, z)


# The frame of what is fixed to a hat and faces out: at an angle round it, radius out, height up.
func _facing_out(hat: Transform3D, radius: float, height: float, angle: float) -> Transform3D:
	var centre := _level(angle) * radius + Vector3.UP * height
	return hat * Transform3D(Basis(Vector3.UP, -angle), centre)


# Where one of the ball's eyes is, a little before it: the frame's y looks out.
func _eye(side: float) -> Transform3D:
	var along := Vector3(0.98 * side, EYE_HEIGHT, -1.84).normalized()
	return Transform3D(_frame(along, Vector3.UP), _on(along, 0.24))


# Cuts the shell along noise contours into a solid for each colour; normal gives a point's own.
func _camouflage(
	shell: Solid, normal: Callable, pattern: Array, placed := Transform3D.IDENTITY
) -> void:
	var fabric := []
	var marks := []
	var noise := FastNoiseLite.new()
	noise.frequency = 0.8
	noise.fractal_octaves = 2
	for colour: String in pattern:
		fabric.append([_solid(colour, placed), {}])
	for point in shell.points:
		marks.append([point, _patch_fields(noise, point, pattern == DESERT)])
	for i in range(0, shell.indices.size(), 3):
		var face := []
		for j in 3:
			face.append(marks[shell.indices[i + j]])
		for layer in range(fabric.size() - 1, 0, -1):
			var cut := _split_patch(face, layer - 1)
			_print_patch(cut[1], fabric[layer], normal)
			face = cut[0]
		_print_patch(face, fabric[0], normal)


func _patch_fields(noise: FastNoiseLite, point: Vector3, desert: bool) -> Vector3:
	var along := point * Vector3(0.88, 1.69, 0.91)
	var blotch := noise.get_noise_3dv(along)
	var ripple := noise.get_noise_3dv(along * Vector3(0.88, 1.24, 1.0) + Vector3.LEFT * 4.0)
	if desert:
		return Vector3(blotch - 0.048, ripple - 0.358, 0.0)
	var stripe := noise.get_noise_3dv(along * Vector3(0.82, 1.62, 0.81) + Vector3.UP * 5.0)
	return Vector3(blotch - 0.048, ripple - 0.145, stripe - 0.312)


func _split_patch(face: Array, layer: int) -> Array:
	var patches := [[], []]
	for i in face.size():
		var a: Array = face[i - 1]
		var b: Array = face[i]
		var left: float = a[1][layer]
		var right: float = b[1][layer]
		if (left > 0.0) != (right > 0.0):
			var t := left / (left - right)
			var edge := [a[0].lerp(b[0], t), a[1].lerp(b[1], t)]
			patches[0].append(edge)
			patches[1].append(edge)
		patches[int(right > 0.0)].append(b)
	return patches


func _print_patch(face: Array, layer: Array, normal: Callable) -> void:
	if face.size() < 3:
		return
	var cloth: Solid = layer[0]
	var saved: Dictionary = layer[1]
	var indices := []
	for corner: Array in face:
		var point: Vector3 = corner[0]
		if not saved.has(point):
			saved[point] = cloth.at(point, normal.call(point))
		indices.append(saved[point])
	for i in range(2, indices.size()):
		cloth.tri(indices[0], indices[i - 1], indices[i], Vector3.ZERO)
