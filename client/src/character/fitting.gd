# Fits a worn item, modelled on the plain ball, onto a body of another shape.
extends RefCounted

const Catalog := preload("res://src/character/catalog.gd")
const Shapes := preload("res://src/character/shapes.gd")
const InkOutline := preload("res://src/character/ink_outline.gd")
const Budget := preload("res://src/core/frame_budget.gd")
const SEAT := "seat"
const ON_EYES := "eyes"
const RIDES_TOP := "top"
const RIDES_FACE := "face"
const RIDES_NOTHING := ""
const FAR := 10.0
const TINY := 0.00001
const STEP := 0.002
const LEAST_LEAN := 0.2
const CONTACT := 0.3
const SAMPLES := 240
const REGULAR := 0.01
const POLAR_STEPS := 18
const NUDGES := [Vector3.ZERO, Vector3(0.0003, 0.0002, -0.0001), Vector3(-0.0002, 0.0003, 0.0002)]
const SCALES := Vector2(0.3, 3.0)
const TOP_LEAN := 0.7
const RIM_DEPTH := 0.045
const TEMPLE_START := 0.8
const TEMPLE_END := 0.99
const CHECK_EVERY := 48
const TANGENT_SIZE := 4
const KEPT_FORMAT := (
	(1 << Mesh.ARRAY_COMPRESS_FLAGS_BASE) - 1 & ~((1 << Mesh.ARRAY_FORMAT_CUSTOM_BASE) - 1)
)

static var _fits := {}
static var _fitting := {}
static var _cages := {}


# How an item sits on a shape, worked out once and shared: {transform (of the whole item),
# meshes (reshaped copies, by original), top (above the body's middle), rides (what it follows)}.
static func result(
	id: String, item: Node3D, ball: Mesh, shape_id: String, shape: Dictionary
) -> Dictionary:
	var key := "%s %s" % [id, shape_id]
	var pieces := _pieces(item)
	while _fitting.has(key):
		await Engine.get_main_loop().process_frame
	if not _fits.has(key):
		_fitting[key] = true
		_fits[key] = await _fit(Catalog.item(id), pieces, cage(ball, shape_id, shape))
		_fitting.erase(key)
	return _fits[key]


# Puts a fitted result onto one wearer's copy of the item.
static func dress(item: Node3D, fit: Dictionary) -> void:
	item.transform = fit["transform"]
	for node: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		if fit["meshes"].has(node.mesh):
			node.mesh = fit["meshes"][node.mesh]


# The shift that lifts a pin by `lift`: out from the ball's middle through the pin's first mesh.
static func pin_offset(item: Node3D, ball: Mesh, lift: float) -> Vector3:
	if lift <= 0.0:
		return Vector3.ZERO
	var pieces := _pieces(item)
	if pieces.is_empty():
		return Vector3.ZERO
	var bounds: AABB = pieces[0][1] * pieces[0][0].get_aabb()
	return ball.get_aabb().get_center().direction_to(bounds.get_center()) * lift


# What an item is fitted against: the ball's own skin and the measures of the shape worn.
static func cage(ball: Mesh, shape_id: String, shape: Dictionary) -> Dictionary:
	if not _cages.has(shape_id):
		var bounds := ball.get_aabb()
		_cages[shape_id] = {
			"skin": ball.generate_triangle_mesh(),
			"round": shape.get("kind") == Shapes.KIND_ROUND,
			"measures": Shapes.measure(Shapes.solid_spec(shape, bounds), bounds),
		}
	return _cages[shape_id]


# Where a point near the ball goes on the shape: moved as the skin under it moves, keeping
# its own offset from that skin. "Under" is toward the middle of the body.
static func carried(point: Vector3, against: Dictionary) -> Vector3:
	return _carry(point, against, false)[0]


# Where a point before the face goes: it follows the eyes, keeping its distance from the skin.
static func carried_by_eyes(point: Vector3, against: Dictionary) -> Vector3:
	var centre: Vector3 = against["measures"]["center"]
	var side := signf(point.z - centre.z)
	var from := Vector3(point.x, point.y, centre.z + side * FAR)
	var hit: Dictionary = against["skin"].intersect_ray(from, Vector3(0.0, 0.0, -side))
	var skin := 0.0 if hit.is_empty() else absf(hit["position"].z - centre.z)
	var proud := absf(point.z - centre.z) - skin
	return Shapes.on_face(point, against["measures"], proud)


# The turn, even scaling and shift that best carry the points onto their targets, each
# counted by its weight.
static func similarity(
	from: PackedVector3Array, to: PackedVector3Array, weights: PackedFloat32Array
) -> Transform3D:
	var total := 0.0
	var from_mean := Vector3.ZERO
	var to_mean := Vector3.ZERO
	for i in from.size():
		total += weights[i]
		from_mean += from[i] * weights[i]
		to_mean += to[i] * weights[i]
	if total < TINY:
		return Transform3D.IDENTITY
	from_mean /= total
	to_mean /= total
	var spread := 0.0
	var link := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for i in from.size():
		var a := (to[i] - to_mean) * weights[i]
		var b := from[i] - from_mean
		spread += weights[i] * b.length_squared()
		link = Basis(link.x + a * b.x, link.y + a * b.y, link.z + a * b.z)
	return _similar(link, spread, from_mean, to_mean)


static func _similar(
	link: Basis, spread: float, from_mean: Vector3, to_mean: Vector3
) -> Transform3D:
	if spread < TINY:
		return Transform3D(Basis.IDENTITY, to_mean - from_mean)
	var turn := _nearest_turn(link, spread)
	var grown := (turn.x.dot(link.x) + turn.y.dot(link.y) + turn.z.dot(link.z)) / spread
	var scaled := turn * clampf(grown, SCALES.x, SCALES.y)
	return Transform3D(scaled, to_mean - scaled * from_mean)


# The rotation nearest a matrix. A little of "no turn at all" is mixed in first, so flat or
# tiny sets of points, which leave part of the turn open, do not spin the item.
static func _nearest_turn(link: Basis, spread: float) -> Basis:
	var near := Basis(
		link.x + Vector3.RIGHT * spread * REGULAR,
		link.y + Vector3.UP * spread * REGULAR,
		link.z + Vector3.BACK * spread * REGULAR
	)
	if near.determinant() <= TINY * spread * spread * spread:
		return Basis.IDENTITY
	near = near * (1.0 / maxf(near.x.length(), maxf(near.y.length(), near.z.length())))
	for i in POLAR_STEPS:
		var back := near.inverse().transposed()
		near = Basis((near.x + back.x) * 0.5, (near.y + back.y) * 0.5, (near.z + back.z) * 0.5)
	return near.orthonormalized()


# Every mesh of an item with its transform in the item and its node name.
static func _pieces(item: Node3D) -> Array:
	var pieces := []
	for node: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		if node.mesh != null and node.name != InkOutline.HULL_NAME:
			pieces.append([node.mesh, InkOutline.transform_within(node, item), node.name])
	return pieces


static func _fit(entry: Dictionary, pieces: Array, against: Dictionary) -> Dictionary:
	var on_eyes: bool = entry.get("on") == ON_EYES
	var points := _samples(pieces)
	var fit := {"transform": Transform3D.IDENTITY, "meshes": {}, "top": 0.0, "rides": RIDES_NOTHING}
	var seated: bool = entry.get("fit") == SEAT
	var contact := _brim(entry, pieces, points) if seated else points
	fit["rides"] = RIDES_FACE if on_eyes else _top_ride(contact, against)
	if seated and not against["round"]:
		fit["transform"] = _seated(contact, on_eyes, against)
		if fit["rides"] == RIDES_TOP:
			fit["transform"] = _rest_on_top(fit["transform"], contact, against["measures"])
	elif not against["round"]:
		for piece: Array in pieces:
			fit["meshes"][piece[0]] = await _wrapped(piece[0], piece[1], on_eyes, against)
		points = _samples(pieces.map(func(piece): return [fit["meshes"][piece[0]], piece[1]]))
	var middle: float = against["measures"]["center"].y
	for point in points:
		fit["top"] = maxf(fit["top"], (fit["transform"] * point).y - middle)
	return fit


# A hat with dangling ornaments can name the mesh that rests on the head.
static func _brim(
	entry: Dictionary, pieces: Array, points: PackedVector3Array
) -> PackedVector3Array:
	if not entry.has("brim"):
		return points
	for piece: Array in pieces:
		if piece[2] == entry["brim"]:
			return _samples([piece])
	return points


# A round brim can straddle the ridge of a triangle or cut into the flat top of a box.
static func _rest_on_top(
	seat: Transform3D, points: PackedVector3Array, measures: Dictionary
) -> Transform3D:
	var size: Vector3 = measures["dimensions"]
	var centre: Vector3 = measures["center"]
	var top := Shapes.on_body(centre + Vector3.UP, measures).y - centre.y
	var low := INF
	for point in points:
		var p := seat * point - centre
		if absf(p.z) > size.z or absf(p.x) > size.x:
			continue
		low = minf(low, p.y)
	seat.origin.y += maxf(0.0, top - RIM_DEPTH - low)
	return seat


# Some of an item's points, in the body's own space.
static func _samples(pieces: Array) -> PackedVector3Array:
	var all := PackedVector3Array()
	for piece: Array in pieces:
		all.append_array(piece[1] * (piece[0] as Mesh).get_faces())
	var points := PackedVector3Array()
	for i in range(0, all.size(), maxi(1, ceili(float(all.size()) / SAMPLES))):
		points.append(all[i])
	return points


# A rigid item follows the skin under the part of it that touches the body.
static func _seated(points: PackedVector3Array, on_eyes: bool, against: Dictionary) -> Transform3D:
	var targets := PackedVector3Array()
	var weights := PackedFloat32Array()
	for point in points:
		targets.append(carried_by_eyes(point, against) if on_eyes else carried(point, against))
		weights.append(_touch(point, on_eyes, against))
	return similarity(points, targets, weights)


# How much a point counts as touching: all near the skin, less the further off it stands.
# Before the eyes, only what faces forward counts.
static func _touch(point: Vector3, on_eyes: bool, against: Dictionary) -> float:
	var out: Vector3 = point - against["measures"]["center"]
	var proud := maxf(out.length() - _skin_hit(out.normalized(), against)["far"], 0.0)
	var near := 1.0 / (1.0 + pow(proud / CONTACT, 2.0))
	return near * pow(maxf(-out.normalized().z, 0.0), 2.0) if on_eyes else near


# An item standing on the top of the body rides whatever the top does.
static func _top_ride(points: PackedVector3Array, against: Dictionary) -> String:
	var toward := Vector3.ZERO
	for point in points:
		var out: Vector3 = point - against["measures"]["center"]
		toward += out.normalized() * _touch(point, false, against)
	return RIDES_TOP if toward.normalized().y > TOP_LEAN else RIDES_NOTHING


# The ball's skin along a direction from its middle: {position, normal, far}. A ray aimed
# exactly at a seam can slip through it, so it is tried again a hair to one side.
static func _skin_hit(along: Vector3, against: Dictionary) -> Dictionary:
	var centre: Vector3 = against["measures"]["center"]
	for nudge: Vector3 in NUDGES:
		var aim := (along + nudge).normalized()
		var hit: Dictionary = against["skin"].intersect_ray(centre + aim * FAR, -aim)
		if not hit.is_empty() and (hit["position"] - centre).dot(along) > 0.0:
			hit["far"] = (hit["position"] as Vector3).distance_to(centre)
			hit["position"] = centre + along * hit["far"]
			return hit
	var far: float = against["measures"]["half"].x
	return {"position": centre + along * far, "normal": along, "far": far}


# [where the point goes, how space is stretched there (for normals and tangents)].
static func _carry(point: Vector3, against: Dictionary, on_eyes: bool) -> Array:
	if on_eyes:
		return _carry_by_eyes(point, against)
	var out: Vector3 = point - against["measures"]["center"]
	if out.length() < TINY:
		return [point, Basis.IDENTITY]
	var skin := _skin_hit(out.normalized(), against)
	var onto := Shapes.on_body(point, against["measures"])
	return [point + onto - skin["position"], _stretch(point, onto, skin, against)]


# How space stretches where a point is carried: the shape's skin moving, less the ball's own.
static func _stretch(
	point: Vector3, onto: Vector3, skin: Dictionary, against: Dictionary
) -> Basis:
	var measures: Dictionary = against["measures"]
	var out: Vector3 = point - measures["center"]
	var along := out.normalized()
	var facing: Vector3 = skin["normal"]
	var lean := maxf(facing.dot(along), LEAST_LEAN)
	var reach: float = skin["far"] / out.length()
	var stretch := Basis.IDENTITY
	for axis in 3:
		var unit := Vector3.ZERO
		unit[axis] = 1.0
		var shape_moves := (Shapes.on_body(point + unit * STEP, measures) - onto) / STEP
		var skin_moves := (unit - along * (facing[axis] / lean)) * reach
		stretch[axis] = unit + shape_moves - skin_moves
	return stretch


# Glasses and straps leave the face at the temples and wrap around the sides and back.
static func _eyewear(point: Vector3, against: Dictionary) -> Vector3:
	var measures: Dictionary = against["measures"]
	var centre: Vector3 = measures["center"]
	var offset := point - centre
	var lateral := absf(Vector2(offset.x, offset.z).normalized().x)
	var blend := smoothstep(TEMPLE_START, TEMPLE_END, lateral)
	if offset.z < 0.0 and blend <= 0.0:
		return carried_by_eyes(point, against)
	var lifted: Vector3 = point - _skin_hit(offset.normalized(), against)["position"]
	var side := Shapes.on_body(point, measures)
	if offset.z >= 0.0 or blend >= 1.0:
		return side + lifted
	var face := Shapes.on_face(point, measures, 0.0)
	var front := carried_by_eyes(point, against) - face
	# Interpolate on the surface so the band stays outside even at a sharp corner.
	var local: Vector3 = (face.lerp(side, blend) - centre) / measures["dimensions"]
	return Shapes.on_body(centre + local * measures["half"], measures) + front.lerp(lifted, blend)


static func _carry_by_eyes(point: Vector3, against: Dictionary) -> Array:
	var moved := _eyewear(point, against)
	var stretch := Basis.IDENTITY
	for axis in 3:
		var unit := Vector3.ZERO
		unit[axis] = 1.0
		stretch[axis] = (_eyewear(point + unit * STEP, against) - moved) / STEP
	return [moved, stretch]


# A copy of a mesh with every vertex carried onto the shape; within is where the mesh stands
# inside its item. Materials and every other vertex attribute are kept.
static func _wrapped(
	mesh: Mesh, within: Transform3D, on_eyes: bool, against: Dictionary
) -> ArrayMesh:
	var fitted := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		await _wrap_arrays(arrays, within, on_eyes, against)
		var format := 0
		if mesh is ArrayMesh:
			format = (mesh as ArrayMesh).surface_get_format(surface) & KEPT_FORMAT
		fitted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
		fitted.surface_set_material(surface, mesh.surface_get_material(surface))
	return fitted


static func _wrap_arrays(
	arrays: Array, within: Transform3D, on_eyes: bool, against: Dictionary
) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
	var tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
	var back := within.affine_inverse()
	var normal_in := within.basis.inverse().transposed()
	for i in points.size():
		var carry := _carry(within * points[i], against, on_eyes)
		var stretch: Basis = carry[1]
		points[i] = back * carry[0]
		if normals != null:
			normals[i] = _turned_normal(normal_in * normals[i], stretch, within.basis)
		if tangents != null:
			var carried_along := stretch * (within.basis * _tangent(tangents, i))
			var along := (back.basis * carried_along).normalized()
			tangents[i * TANGENT_SIZE] = along.x
			tangents[i * TANGENT_SIZE + 1] = along.y
			tangents[i * TANGENT_SIZE + 2] = along.z
		if i % CHECK_EVERY == 0:
			await Budget.rest_if_spent()
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents


static func _tangent(tangents: PackedFloat32Array, i: int) -> Vector3:
	var at := i * TANGENT_SIZE
	return Vector3(tangents[at], tangents[at + 1], tangents[at + 2])


# Normals follow the surface through the stretch (its cofactor), then return to the mesh's space.
static func _turned_normal(normal: Vector3, stretch: Basis, within: Basis) -> Vector3:
	var cofactor := Basis(
		stretch.y.cross(stretch.z), stretch.z.cross(stretch.x), stretch.x.cross(stretch.y)
	)
	var turned := within.transposed() * (cofactor * normal)
	return turned.normalized() if turned.length_squared() > TINY * TINY else normal
