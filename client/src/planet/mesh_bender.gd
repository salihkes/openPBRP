# Bends one flat-authored scene round the planet: x and z become arcs on the ground, y stays height.
extends RefCounted

const Budget := preload("res://src/core/frame_budget.gd")
const Maths := preload("res://src/planet/bend_maths.gd")
const BentSurface := preload("res://src/planet/bent_surface.gd")
const ShapeTriangles := preload("res://src/planet/shape_triangles.gd")
const DEFAULT_MAX_EDGE := 6.0
# A rigid shape is moved whole while the ground sags less than this under it, else rebuilt.
const SAG_TOLERANCE := 0.01
const WORLD_LAYER := 1
const COLLISION_NONE := "none"
const COLLISION_TRIMESH := "trimesh"
const COLLISION_CONVEX := "convex"
const BODY_NAME := "BentCollision"
const SHAPE_CORNERS := 4096 * 3

# Node -> what it held before: a mesh, a multimesh, a shape, or a transform.
var record := {}
var report := PackedStringArray()
var vertex_count := 0

var _radius: float
var _max_edge: float
var _collision: String
var _is_reseating: bool
var _tasks: Array[Callable] = []
var _surface: BentSurface
var _after_surface: Callable


# local_radius: the ground's radius in the scene's own units; 0 only makes the scene solid.
# settings: max_edge (0 = no bisecting), collision (COLLISION_*), reseat (never while editing).
func _init(root: Node3D, local_radius: float, settings: Dictionary) -> void:
	_radius = local_radius
	_max_edge = settings.get("max_edge", DEFAULT_MAX_EDGE)
	_is_reseating = settings.get("reseat", false)
	_collision = settings.get("collision", COLLISION_NONE)
	if has_collision(root):
		_collision = COLLISION_NONE
	_collect(root, Transform3D.IDENTITY, true)


# Works while this frame's allowance lasts; true once the whole scene is bent.
func step() -> bool:
	while Budget.remains() and not is_done():
		_advance()
	return is_done()


func run() -> void:
	while not is_done():
		_advance()


func is_done() -> bool:
	return _surface == null and _tasks.is_empty()


func _advance() -> void:
	if _surface == null:
		_tasks.pop_front().call()
	elif _surface.advance():
		var finished := _surface
		_surface = null
		vertex_count += finished.vertex_count()
		_after_surface.call(finished)


func _collect(node: Node, xf: Transform3D, is_root: bool) -> void:
	if node is MeshInstance3D and node.mesh != null:
		_tasks.append(_start_mesh.bind(node, xf, 0, ArrayMesh.new()))
	elif node is MultiMeshInstance3D and node.multimesh != null and _moves_rigid_things():
		_tasks.append(_bend_multimesh.bind(node, xf))
	elif node is CollisionShape3D and node.shape != null and _moves_rigid_things():
		_tasks.append(_start_shape.bind(node, xf))
	elif node is Node3D and not is_root and not _is_container(node):
		if _moves_rigid_things():
			_tasks.append(_reseat.bind(node, xf))
		return
	for child in node.get_children():
		_collect(child, xf * child.transform if child is Node3D else xf, false)


func _moves_rigid_things() -> bool:
	return _is_reseating and _radius > 0.0


func _is_container(node: Node) -> bool:
	return node.get_class() == "Node3D" or node is CollisionObject3D \
		or node is MeshInstance3D or node is CollisionShape3D


# Bends one surface after another; when none is left the bent mesh takes the flat one's place.
func _start_mesh(node: MeshInstance3D, xf: Transform3D, index: int, bent: ArrayMesh) -> void:
	var flat: Mesh = node.mesh
	if index == flat.get_surface_count():
		_finish_mesh(node, bent)
		return
	var primitive := Mesh.PRIMITIVE_TRIANGLES
	if flat is ArrayMesh:
		primitive = flat.surface_get_primitive_type(index)
	var is_solid := _collision == COLLISION_TRIMESH and primitive == Mesh.PRIMITIVE_TRIANGLES
	var arrays := flat.surface_get_arrays(index)
	_surface = BentSurface.new(arrays, primitive, xf, _radius, _max_edge, is_solid)
	_after_surface = func(done: BentSurface) -> void:
		_tasks.push_front(_start_mesh.bind(node, xf, index + 1, bent))
		if _radius > 0.0:
			bent.add_surface_from_arrays(primitive, done.arrays())
			var material := flat.surface_get_material(index)
			bent.surface_set_material(bent.get_surface_count() - 1, material)
		if is_solid:
			_queue_shapes(node, done.faces())


func _finish_mesh(node: MeshInstance3D, bent: ArrayMesh) -> void:
	if _radius > 0.0:
		record[node] = node.mesh
		node.mesh = bent
	if _collision == COLLISION_CONVEX:
		var hull := CollisionShape3D.new()
		hull.shape = node.mesh.create_convex_shape()
		_body(node).add_child(hull)


# Collision is built from the bent triangles themselves, a few thousand per shape and per task.
func _queue_shapes(node: MeshInstance3D, faces: PackedVector3Array) -> void:
	var body := _body(node)
	for first in range((faces.size() - 1) / SHAPE_CORNERS * SHAPE_CORNERS, -1, -SHAPE_CORNERS):
		_tasks.push_front(_add_shape.bind(body, faces.slice(first, first + SHAPE_CORNERS)))


func _add_shape(body: StaticBody3D, faces: PackedVector3Array) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = ConcavePolygonShape3D.new()
	shape.shape.set_faces(faces)
	body.add_child(shape)


func _body(node: MeshInstance3D) -> StaticBody3D:
	var body := node.get_node_or_null(BODY_NAME) as StaticBody3D
	if body == null:
		body = StaticBody3D.new()
		body.name = BODY_NAME
		body.collision_layer = WORLD_LAYER
		body.collision_mask = 0
		node.add_child(body)
	return body


func _bend_multimesh(node: MultiMeshInstance3D, xf: Transform3D) -> void:
	var bent: MultiMesh = node.multimesh.duplicate()
	for i in bent.instance_count:
		var seated := Maths.bend_transform(xf * bent.get_instance_transform(i), _radius)
		bent.set_instance_transform(i, xf.affine_inverse() * seated)
	record[node] = node.multimesh
	node.multimesh = bent


func _reseat(node: Node3D, xf: Transform3D) -> void:
	var parent := xf * node.transform.affine_inverse()
	record[node] = node.transform
	node.transform = parent.affine_inverse() * Maths.bend_transform(xf, _radius)


func _start_shape(node: CollisionShape3D, xf: Transform3D) -> void:
	var shape := node.shape
	if shape is ConvexPolygonShape3D:
		_bend_hull(node, xf)
		return
	var arrays := ShapeTriangles.of(shape)
	if arrays.is_empty():
		report.append("%s: %s cannot be bent, left as authored" % [node.name, shape.get_class()])
		return
	var sag := ShapeTriangles.sag(arrays, xf, _radius)
	if not shape is ConcavePolygonShape3D and sag <= SAG_TOLERANCE:
		_reseat(node, xf)
		return
	if not shape is ConcavePolygonShape3D:
		report.append("%s: %s rebuilt as a bent trimesh" % [node.name, shape.get_class()])
	_surface = BentSurface.new(arrays, Mesh.PRIMITIVE_TRIANGLES, xf, _radius, _max_edge, true)
	_after_surface = func(done: BentSurface) -> void:
		var bent := ConcavePolygonShape3D.new()
		bent.set_faces(done.faces())
		record[node] = shape
		node.shape = bent


func _bend_hull(node: CollisionShape3D, xf: Transform3D) -> void:
	var points: PackedVector3Array = xf * node.shape.points
	for i in points.size():
		points[i] = Maths.bend_point(points[i], _radius)
	var bent := ConvexPolygonShape3D.new()
	bent.points = xf.affine_inverse() * points
	record[node] = node.shape
	node.shape = bent


# Puts back every mesh and transform a job replaced.
static func unbend(record: Dictionary) -> void:
	for node: Node in record:
		if not is_instance_valid(node):
			continue
		if node is MeshInstance3D:
			node.mesh = record[node]
		elif node is MultiMeshInstance3D:
			node.multimesh = record[node]
		elif record[node] is Transform3D:
			node.transform = record[node]
		elif node is CollisionShape3D:
			node.shape = record[node]


static func has_collision(node: Node) -> bool:
	if node is CollisionShape3D or node is CollisionPolygon3D:
		return true
	return node.get_children().any(has_collision)
