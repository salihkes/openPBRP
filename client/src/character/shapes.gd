# Reshapes the ball's meshes into the catalog's other bodies, keeping flag and eyes undistorted.
extends RefCounted

const KIND_ROUND := "round"
const KIND_TRIANGLE := "triangle"
const KIND_HYPERCUBE := "hypercube"
const ROLE_BODY := 0
const ROLE_EYES := 1
const DEFAULT_POWER := 6.0
const FLAT_POWER := 48.0
const EYE_LIFT := 0.06
const STEP := 0.002
const TINY := 0.00001

static var _made := {}
static var _panels := {}


static func body(source: Mesh, id: String, spec: Dictionary) -> Mesh:
	if spec.get("kind") in [KIND_ROUND, KIND_HYPERCUBE]:
		return source
	return _cached(source, source.get_aabb(), id, spec, ROLE_BODY)


# bounds is the ball's own box, so the eyes land on the reshaped body's front.
static func eyes(source: Mesh, bounds: AABB, id: String, spec: Dictionary) -> Mesh:
	if spec.get("kind") == KIND_ROUND:
		return source
	return _cached(source, bounds, id, solid_spec(spec, bounds), ROLE_EYES)


# Where the flag's two panels lie in the ball's texture: {split, panels: [{min, max, direction}]}.
static func panels(source: Mesh) -> Dictionary:
	var key := source.get_instance_id()
	if not _panels.has(key):
		var arrays := source.surface_get_arrays(0)
		var split := _widest_gap(arrays[Mesh.ARRAY_TEX_UV])
		_panels[key] = {"split": split, "panels": _measure_panels(arrays, split)}
	return _panels[key]


# Maps a point of the reshaped body (each axis -1 to 1) onto the panel its old UV lay in.
static func panel_uv(point: Vector3, old_uv: Vector2, layout: Dictionary) -> Vector2:
	var panel: Dictionary = layout["panels"][1 if old_uv.x > layout["split"] else 0]
	var flat := Vector2(point.x, point.y).clamp(-Vector2.ONE, Vector2.ONE)
	var along: Vector2 = (flat * panel["direction"] + Vector2.ONE) * 0.5
	return panel["min"] + (panel["max"] - panel["min"]) * along


# The solid a shape's eyes and clothes sit on: itself, or for a hypercube its outer cube at rest.
static func solid_spec(spec: Dictionary, bounds: AABB) -> Dictionary:
	if spec.get("kind") != KIND_HYPERCUBE:
		return spec
	var flat := spec.duplicate()
	var half := bounds.size * 0.5
	flat["size"] = [2.0 / half.x, 2.0 / half.y, 2.0 / half.z]
	flat["power"] = FLAT_POWER
	return flat


static func _cached(source: Mesh, bounds: AABB, id: String, spec: Dictionary, role: int) -> Mesh:
	var key := "%d %s %d" % [source.get_instance_id(), id, role]
	if not _made.has(key):
		_made[key] = _reshaped(source, measure(spec, bounds), role)
	return _made[key]


# The measures of a shape built round the ball's box, as the mapping functions below take them.
static func measure(spec: Dictionary, bounds: AABB) -> Dictionary:
	var size: Array = spec["size"]
	var half := bounds.size * 0.5
	return {
		"center": bounds.get_center(),
		"half": half,
		"dimensions": half * Vector3(size[0], size[1], size[2]),
		"power": float(spec.get("power", DEFAULT_POWER)),
		"triangle": spec.get("kind") == KIND_TRIANGLE,
		"eye_scale": float(spec.get("eye_scale", 1.0)),
		"eye_offset": float(spec.get("eye_offset_y", 0.0)),
	}


static func _reshaped(source: Mesh, measures: Dictionary, role: int) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var layout := panels(source) if role == ROLE_BODY else {}
	for i in vertices.size():
		var moved := _warp(vertices[i], measures, role)
		normals[i] = _warped_normal(vertices[i], moved, normals[i], measures, role)
		if role == ROLE_BODY:
			uvs[i] = panel_uv((moved - measures["center"]) / measures["dimensions"], uvs[i], layout)
		vertices[i] = moved
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _warp(point: Vector3, measures: Dictionary, role: int) -> Vector3:
	return on_face(point, measures, EYE_LIFT) if role == ROLE_EYES else on_body(point, measures)


# Where the shape's skin lies in the direction of a point, seen from the middle.
static func on_body(point: Vector3, measures: Dictionary) -> Vector3:
	var q: Vector3 = (point - measures["center"]) / measures["half"]
	if q.length() < TINY:
		return point
	var gauge := maxf(_gauge(q, measures), TINY)
	return measures["center"] + q / gauge * measures["dimensions"]


# Where a point of the face goes: scaled and shifted with the eyes, `lift` proud of the new front.
static func on_face(point: Vector3, measures: Dictionary, lift: float) -> Vector3:
	var center: Vector3 = measures["center"]
	var dimensions: Vector3 = measures["dimensions"]
	var power: float = measures["power"]
	var x: float = (point.x - center.x) * measures["eye_scale"]
	var y: float = (point.y - center.y) * measures["eye_scale"] + measures["eye_offset"]
	var flat := Vector2(x / dimensions.x, y / dimensions.y)
	var gauge := pow(absf(flat.x), power) + pow(absf(flat.y), power)
	if measures["triangle"]:
		gauge = _triangle_gauge(flat.x, flat.y, power)
	var front := dimensions.z * pow(maxf(0.0, 1.0 - gauge), 1.0 / power)
	return center + Vector3(x, y, signf(point.z - center.z) * (front + lift))


static func _gauge(q: Vector3, measures: Dictionary) -> float:
	var power: float = measures["power"]
	var across := pow(absf(q.x), power) + pow(absf(q.y), power)
	if measures["triangle"]:
		across = _triangle_gauge(q.x, q.y, power)
	return pow(across + pow(absf(q.z), power), 1.0 / power)


static func _triangle_gauge(x: float, y: float, power: float) -> float:
	return (
		pow(maxf(0.0, -y), power)
		+ pow(maxf(0.0, 2.0 * x + y), power)
		+ pow(maxf(0.0, -2.0 * x + y), power)
	)


# Normals follow the surface through the reshaping (the cofactor of its local stretch).
static func _warped_normal(
	point: Vector3, moved: Vector3, normal: Vector3, measures: Dictionary, role: int
) -> Vector3:
	var dx := (_warp(point + Vector3(STEP, 0, 0), measures, role) - moved) / STEP
	var dy := (_warp(point + Vector3(0, STEP, 0), measures, role) - moved) / STEP
	var dz := (_warp(point + Vector3(0, 0, STEP), measures, role) - moved) / STEP
	var turned := Basis(dy.cross(dz), dz.cross(dx), dx.cross(dy)) * normal
	return turned.normalized() if turned.length_squared() > TINY * TINY else normal


# The two panels are separated by the widest gap between the texture's U values.
static func _widest_gap(uvs: PackedVector2Array) -> float:
	var us := []
	for uv in uvs:
		us.append(uv.x)
	us.sort()
	var split := 0.5
	var widest := 0.0
	for i in range(1, us.size()):
		if us[i] - us[i - 1] > widest:
			widest = us[i] - us[i - 1]
			split = (us[i] + us[i - 1]) * 0.5
	return split


static func _measure_panels(arrays: Array, split: float) -> Array:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var found := []
	for side in 2:
		found.append({"min": Vector2(INF, INF), "max": -Vector2(INF, INF), "direction": Vector2()})
	for uv in uvs:
		var panel: Dictionary = found[1 if uv.x > split else 0]
		panel["min"] = uv.min(panel["min"])
		panel["max"] = uv.max(panel["max"])
	for i in vertices.size():
		var panel: Dictionary = found[1 if uvs[i].x > split else 0]
		var middle: Vector2 = (panel["min"] + panel["max"]) * 0.5
		panel["direction"] += Vector2(vertices[i].x, vertices[i].y) * (uvs[i] - middle)
	for panel: Dictionary in found:
		panel["direction"] = (panel["direction"] as Vector2).sign()
	return found
