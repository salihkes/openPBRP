# Measures how much ground a placed scene covers, for the pad flattened under it.
extends RefCounted

const Foundation := preload("res://src/planet/foundation.gd")
const PAD_MARGIN := 5.0
const PAD_LIMITS := Vector2(3.0, 300.0)


# The pad radius a scene needs: half its widest side plus a margin, or 0 if it has no mesh.
static func pad_radius(scene: Node3D) -> float:
	var scaled := Transform3D(Basis.from_scale(scene.basis.get_scale()), Vector3.ZERO)
	var box := _bounds(scene, scaled)
	if box.size == Vector3.ZERO:
		return 0.0
	return clampf(maxf(box.size.x, box.size.z) * 0.5 + PAD_MARGIN, PAD_LIMITS.x, PAD_LIMITS.y)


# The box round a scene's own meshes, leaving out the foundations generated under them.
static func _bounds(node: Node, xf: Transform3D) -> AABB:
	var box := AABB()
	if node.name == Foundation.NODE_NAME:
		return box
	if node is MeshInstance3D and node.mesh != null:
		box = xf * node.mesh.get_aabb()
	for child in node.get_children():
		var inner := _bounds(child, xf * child.transform if child is Node3D else xf)
		if inner.size != Vector3.ZERO:
			box = inner if box.size == Vector3.ZERO else box.merge(inner)
	return box
