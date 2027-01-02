# Draws an ink line round worn items by wrapping each piece in a slightly larger dark hull.
extends RefCounted

const Budget := preload("res://src/core/frame_budget.gd")
const WebSurface := preload("res://src/sky/web_surface.gd")
const INK := Color(0.0026, 0.0026, 0.0026)
const SKIP_META := "no_outline"
const WIDTH_META := "outline_width"
const HULL_NAME := "InkOutline"
const CHECK_EVERY := 512
const WELD := Vector3(0.0001, 0.0001, 0.0001)
const THINNEST := 0.001
const BOX_SHARE := 0.15
const SMALL_PART := 0.1

static var _hulls := {}
static var _ink: StandardMaterial3D
static var _busy := false


# Outlines every mesh under item with a line width units thick, measured in item's own space,
# unless the mesh's node says its own width. The hulls are worked out a little each frame.
static func apply(item: Node3D, width: float) -> void:
	for node: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null or node.get_meta(SKIP_META, false):
			continue
		_outline(weakref(node), transform_within(node, item), node.get_meta(WIDTH_META, width))


# The flat black every ink line is drawn in.
static func material() -> Material:
	if _ink == null:
		_ink = StandardMaterial3D.new()
		_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ink.albedo_color = INK
	return WebSurface.of(_ink)


# Where a node stands inside root, through every node between them.
static func transform_within(node: Node3D, root: Node3D) -> Transform3D:
	var within := Transform3D.IDENTITY
	var at: Node = node
	while at != root and at is Node3D:
		within = (at as Node3D).transform * within
		at = at.get_parent()
	return within


static func _outline(node: WeakRef, within: Transform3D, width: float) -> void:
	var mesh: Mesh = (node.get_ref() as MeshInstance3D).mesh
	var key := "%d %s %s" % [mesh.get_instance_id(), within, width]
	if not _hulls.has(key):
		var faces := within * mesh.get_faces()
		while _busy:
			await Engine.get_main_loop().process_frame
		if not _hulls.has(key):
			_busy = true
			_hulls[key] = await _hull(faces, width)
			_busy = false
	var target: MeshInstance3D = node.get_ref()
	if target != null and _hulls[key] != null and not target.has_node(HULL_NAME):
		_attach(target, _hulls[key], within)


static func _attach(node: MeshInstance3D, hull: Mesh, within: Transform3D) -> void:
	var shell := MeshInstance3D.new()
	shell.name = HULL_NAME
	shell.mesh = hull
	shell.transform = within.affine_inverse()
	shell.material_override = material()
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.visibility_range_end = node.visibility_range_end
	shell.set_meta(SKIP_META, true)
	node.add_child(shell)


# Each separate piece gets its own hull, no thicker than the piece can carry, so a fine
# chain sharing a mesh with a hat is not drowned in ink.
static func _hull(faces: PackedVector3Array, width: float) -> ArrayMesh:
	if faces.is_empty():
		return null
	var parts := await _pieces(faces)
	var largest := 0.0
	for part: Dictionary in parts:
		await _measure(part, faces, width)
		largest = maxf(largest, part["volume"])
	var shell := PackedVector3Array()
	for part: Dictionary in parts:
		var piece := _mesh_of(part["points"]).create_outline(_margin(part, largest))
		if piece != null:
			shell.append_array(piece.get_faces())
		await Budget.rest_if_spent()
	return _mesh_of(shell) if not shell.is_empty() else null


# Groups triangles (by the index of their first corner) into pieces joined by shared corners.
static func _pieces(faces: PackedVector3Array) -> Array:
	var ids := await _welded(faces)
	var parents := PackedInt32Array(range(ids.size()))
	for face in range(0, faces.size(), 3):
		var root := _root(parents, ids[face])
		parents[_root(parents, ids[face + 1])] = root
		parents[_root(parents, ids[face + 2])] = root
		if face % CHECK_EVERY == 0:
			await Budget.rest_if_spent()
	var grouped := {}
	for face in range(0, faces.size(), 3):
		var root := _root(parents, ids[face])
		if not grouped.has(root):
			grouped[root] = {"faces": []}
		grouped[root]["faces"].append(face)
		if face % CHECK_EVERY == 0:
			await Budget.rest_if_spent()
	return grouped.values()


static func _welded(faces: PackedVector3Array) -> PackedInt32Array:
	var seen := {}
	var ids := PackedInt32Array()
	ids.resize(faces.size())
	for i in faces.size():
		var at := faces[i].snapped(WELD)
		if not seen.has(at):
			seen[at] = seen.size()
		ids[i] = seen[at]
		if i % CHECK_EVERY == 0:
			await Budget.rest_if_spent()
	return ids


static func _root(parents: PackedInt32Array, index: int) -> int:
	while parents[index] != index:
		index = parents[index]
	return index


static func _measure(part: Dictionary, faces: PackedVector3Array, width: float) -> void:
	var points := PackedVector3Array()
	var bounds := AABB(faces[part["faces"][0]], Vector3.ZERO)
	var volume := 0.0
	var area := 0.0
	for face: int in part["faces"]:
		var corners := faces.slice(face, face + 3)
		volume += corners[0].dot(corners[1].cross(corners[2])) / 6.0
		area += (corners[1] - corners[0]).cross(corners[2] - corners[0]).length() * 0.5
		points.append_array(corners)
		bounds = bounds.expand(corners[0]).expand(corners[1]).expand(corners[2])
		if face % CHECK_EVERY == 0:
			await Budget.rest_if_spent()
	var thinnest := minf(bounds.size.x, minf(bounds.size.y, bounds.size.z))
	part["points"] = points
	part["volume"] = absf(volume)
	part["area"] = area
	part["margin"] = minf(width, maxf(THINNEST, thinnest * BOX_SHARE))


# A long chain's box can be as wide as the hat it hangs from; volume over area tells it is thin.
static func _margin(part: Dictionary, largest: float) -> float:
	var margin: float = part["margin"]
	if part["volume"] >= largest * SMALL_PART or part["area"] <= 0.0:
		return margin
	return minf(margin, maxf(THINNEST, part["volume"] / part["area"] * 0.5))


static func _mesh_of(points: PackedVector3Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
