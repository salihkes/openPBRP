# Seats the scenes placed under it on the planet's ground and bends the curved ones around it.
@tool
extends Node3D

# Emitted each time every placed scene is bent and solid again.
signal settled

const Frame := preload("res://src/planet/surface_frame.gd")
const Bender := preload("res://src/planet/mesh_bender.gd")
const Pads := preload("res://src/planet/pads.gd")
const Foundation := preload("res://src/planet/foundation.gd")
const Footprint := preload("res://src/planet/footprint.gd")
const Budget := preload("res://src/core/frame_budget.gd")
const WebSurface := preload("res://src/sky/web_surface.gd")
const META_CURVE := &"curve"
const META_PAD := &"pad"
const META_PAD_FALLOFF := &"pad_falloff"
const META_COLLISION := &"collision"
const META_AFFECT_WATER := &"affect_water"
const META_FOUNDATION := &"foundation"
const FALLOFF_SHARE := 0.8
const QUIET_SECONDS := 0.3
# A scene is bent again once the radius it stands at has changed by this share.
const REBEND_SHARE := 0.001

# Whether a placed scene without "curve" metadata is bent.
@export var curve_by_default := false
# Edges longer than this many metres are halved before bending, so long walls curve smoothly.
@export var max_edge := Bender.DEFAULT_MAX_EDGE
# In the editor: snap moved scenes onto the ground and stand them upright.
@export var seat_while_editing := true

# In the editor: show curved scenes bent. Saves are flat either way.
var preview_curvature := true
# True in the editor; a test sets it before the node enters the tree to edit as the editor does.
var is_editing := Engine.is_editor_hint()

var _placed := {}
var _queue: Array[Placed] = []
var _pads_due := -1.0
var _was_settled := true
var _is_saving := false


class Placed:
	var node: Node3D
	var seen: Transform3D
	var job: Bender
	var record := {}
	var bent_radius := 0.0
	var pad := {}
	var footprint := -1.0
	var has_foundations := false


func _ready() -> void:
	child_exiting_tree.connect(_forget)
	if is_editing:
		return
	child_entered_tree.connect(_adopt_later)
	for child in get_children():
		_adopt_later(child)


func _process(delta: float) -> void:
	var planet := _planet()
	if planet == null:
		return
	if is_editing:
		_watch_children(planet)
	_refresh_pads(delta, planet)
	_work(planet)
	var is_now_settled := is_settled()
	if is_now_settled and not _was_settled:
		settled.emit()
	_was_settled = is_now_settled


func _notification(what: int) -> void:
	if what == NOTIFICATION_EDITOR_PRE_SAVE and not _is_saving:
		_is_saving = true
		_swap_all()
	elif what == NOTIFICATION_EDITOR_POST_SAVE and _is_saving:
		_is_saving = false
		_swap_all()


# True when nothing is left to bend or make solid.
func is_settled() -> bool:
	return _queue.is_empty()


# Snaps a scene onto the ground under it, upright, keeping its heading and scale.
func seat(child: Node3D) -> void:
	var planet := _planet()
	if planet == null or child.position.is_zero_approx():
		return
	var direction := child.position.normalized()
	planet.load_detail_at(direction)
	var upright := Frame.upright(direction, child.basis.orthonormalized())
	child.transform = Transform3D(
		upright * Basis.from_scale(child.basis.get_scale()),
		direction * planet.base_surface_radius(direction)
	)


# Every pad the placed scenes ask for, as the planet wants them.
func pads() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for placed: Placed in _placed.values():
		if not placed.pad.is_empty():
			out.append(placed.pad)
	return out


# The pad radius used for a scene: its "pad" metadata, otherwise measured from its footprint.
func pad_radius(child: Node3D) -> float:
	if child.has_meta(META_PAD):
		return float(child.get_meta(META_PAD))
	var placed := _entry(child)
	if placed.footprint < 0.0:
		placed.footprint = Footprint.pad_radius(child)
	return placed.footprint


func is_curved(child: Node) -> bool:
	return bool(child.get_meta(META_CURVE, curve_by_default))


# Reads a placed scene's transform and settings again, after either changed while the game runs.
func refresh(child: Node3D) -> void:
	var planet := _planet()
	if planet != null and child.get_parent() == self:
		_watch(_entry(child), planet)


func _planet() -> Node3D:
	var parent := get_parent() as Node3D
	return parent if parent != null and parent.has_method("set_pads") else null


# Scenes added while the game runs are taken up once the whole tree has settled.
func _adopt_later(child: Node) -> void:
	if child is Node3D:
		_adopt.call_deferred(child)


func _adopt(child: Node3D) -> void:
	if is_instance_valid(child):
		WebSurface.dress(child)
		refresh(child)


func _watch_children(planet: Node3D) -> void:
	for child in get_children():
		if child is Node3D:
			_watch(_entry(child), planet)


func _entry(child: Node3D) -> Placed:
	var placed: Placed = _placed.get(child)
	if placed == null:
		placed = Placed.new()
		placed.node = child
		placed.seen = Transform3D(Basis.IDENTITY, Vector3.INF)
		_placed[child] = placed
		_queue.append(placed)
	return placed


func _forget(child: Node) -> void:
	var placed: Placed = _placed.get(child)
	if placed == null:
		return
	_placed.erase(child)
	_queue.erase(placed)
	_pads_due = 0.0


# Notices a scene that moved or changed its settings, and queues what that calls for.
func _watch(placed: Placed, planet: Node3D) -> void:
	var child := placed.node
	if child.transform != placed.seen:
		if is_editing and seat_while_editing:
			seat(child)
		placed.seen = child.transform
		placed.footprint = -1.0
		placed.has_foundations = false
	var pad := _pad_of(child, planet)
	if pad != placed.pad:
		placed.pad = pad
		_pads_due = QUIET_SECONDS if is_editing else 0.0
	var wanted := _wanted_radius(child)
	if absf(wanted - placed.bent_radius) > REBEND_SHARE * maxf(wanted, placed.bent_radius):
		_flatten(placed)
		placed.bent_radius = wanted
		if not _queue.has(placed):
			_queue.append(placed)


# The radius a scene's meshes should be bent for, in its own units; 0 means flat.
func _wanted_radius(child: Node3D) -> float:
	var is_shown := preview_curvature or not is_editing
	var size := child.basis.get_scale().x
	if not is_shown or not is_curved(child) or size <= 0.0:
		return 0.0
	return child.position.length() / size


func _pad_of(child: Node3D, planet: Node3D) -> Dictionary:
	var half := pad_radius(child)
	if half <= 0.0 or child.position.is_zero_approx():
		return {}
	return Pads.make(
		child.position.normalized(),
		child.position.length() - planet.radius,
		half,
		float(child.get_meta(META_PAD_FALLOFF, half * FALLOFF_SHARE)),
		not is_curved(child),
		bool(child.get_meta(META_AFFECT_WATER, false))
	)


func _refresh_pads(delta: float, planet: Node3D) -> void:
	if _pads_due < 0.0:
		return
	_pads_due -= delta
	if _pads_due > 0.0:
		return
	_pads_due = -1.0
	planet.set_pads(pads())
	for placed: Placed in _placed.values():
		placed.has_foundations = false


# Bends, makes solid and underpins queued scenes while this frame's allowance lasts.
func _work(planet: Node3D) -> void:
	while not _queue.is_empty() and Budget.remains():
		if _queue[0].job == null:
			_bring_nearest_forward(planet.viewer())
		var placed := _queue[0]
		if placed.job == null:
			placed.job = Bender.new(placed.node, placed.bent_radius, _bend_settings(placed.node))
		if not placed.job.step():
			return
		_keep_result(placed)
		_queue.pop_front()
	if _pads_due >= 0.0 or not planet.are_pads_written():
		return
	for placed: Placed in _placed.values():
		if not placed.has_foundations and not _queue.has(placed):
			_underpin(placed, planet)


# Scenes near the viewer are bent first.
func _bring_nearest_forward(viewer: Vector3) -> void:
	var nearest := 0
	var least := INF
	for i in _queue.size():
		var distance := _queue[i].node.position.distance_squared_to(viewer)
		if distance < least:
			least = distance
			nearest = i
	_queue.push_front(_queue.pop_at(nearest))


func _bend_settings(child: Node3D) -> Dictionary:
	return {
		"max_edge": max_edge,
		"reseat": not is_editing,
		"collision": _collision_mode(child),
	}


func _collision_mode(child: Node3D) -> String:
	if is_editing:
		return Bender.COLLISION_NONE
	var wanted: Variant = child.get_meta(META_COLLISION, true)
	if wanted is String:
		return wanted
	return Bender.COLLISION_TRIMESH if wanted else Bender.COLLISION_NONE


func _keep_result(placed: Placed) -> void:
	placed.record = placed.job.record
	for line in placed.job.report:
		push_warning("%s: %s" % [placed.node.name, line])
	placed.job = null


# The scene's own mesh instances, without the foundations generated under them.
func _mesh_instances(node: Node) -> Array:
	var found := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		found.append(node)
	return found.filter(func(instance: Node) -> bool: return instance.name != Foundation.NODE_NAME)


# Puts a scene's flat meshes back and drops what was generated for the bent ones.
func _flatten(placed: Placed) -> void:
	if placed.job != null:
		placed.record = placed.job.record
		placed.job = null
	Bender.unbend(placed.record)
	placed.record = {}
	_drop_generated(placed.node)


func _drop_generated(node: Node) -> void:
	for child in node.get_children():
		if child.name == Bender.BODY_NAME or child.name == Foundation.NODE_NAME:
			node.remove_child(child)
			child.queue_free()
		else:
			_drop_generated(child)


func _underpin(placed: Placed, planet: Node3D) -> void:
	var child := placed.node
	if child.position.is_zero_approx():
		return
	if is_editing:
		planet.load_detail_at(child.position.normalized())
	if not planet.has_detail_at(child.position.normalized()):
		return
	placed.has_foundations = true
	for instance: MeshInstance3D in _mesh_instances(child):
		var old := instance.get_node_or_null(Foundation.NODE_NAME)
		if old != null:
			instance.remove_child(old)
			old.queue_free()
		if instance.mesh != null and _is_platform(instance, placed):
			Foundation.build(instance, planet)


# A platform is a mesh authored as a plane, or one marked with "foundation" metadata.
func _is_platform(instance: MeshInstance3D, placed: Placed) -> bool:
	var authored: Mesh = placed.record.get(instance, instance.mesh)
	return bool(instance.get_meta(META_FOUNDATION, authored is PlaneMesh))


# Trades every shown mesh with the one remembered for it: bent for flat, then flat for bent.
func _swap_all() -> void:
	for placed: Placed in _placed.values():
		_swap(placed.job.record if placed.job != null else placed.record)


func _swap(record: Dictionary) -> void:
	for node: MeshInstance3D in record:
		if is_instance_valid(node):
			var shown := node.mesh
			node.mesh = record[node]
			record[node] = shown
