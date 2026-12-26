# Draws every part, batched by shape and finish, and gives the solid ones something to stand on.
extends Node3D

const Store := preload("res://plugins/build/store.gd")
const Solids := preload("res://plugins/build/solids.gd")
const Parts := preload("res://plugins/build/parts.gd")
const Finishes := preload("res://plugins/build/finishes.gd")
const Budget := preload("res://src/core/frame_budget.gd")
const WORLD_LAYER := 1
const FIRST_ROOM := 16
const ROUND_SLACK := 0.0001

var _store: Store
var _batches := {}
var _drawn := {}
var _bodies := {}
var _colliders := {}
var _stale := {}


func setup(store: Store) -> void:
	_store = store
	store.changed.connect(_mark)
	store.reset.connect(_mark_all)
	_mark_all()


func _exit_tree() -> void:
	for id: int in _bodies.keys():
		_drop_body(id)


# Parts still waiting to be drawn as the store now has them.
func pending() -> int:
	return _stale.size()


func _process(_delta: float) -> void:
	if _stale.is_empty():
		return
	for id: int in _stale.keys():
		_stale.erase(id)
		_refresh(id)
		if not Budget.remains():
			break


func _mark(id: int) -> void:
	_stale[id] = true


func _mark_all() -> void:
	for id: int in _drawn:
		_stale[id] = true
	for id: int in _store.ids():
		_stale[id] = true


func _refresh(id: int) -> void:
	var part := _store.part(id)
	var key: String = Finishes.key(part) + "|" + part["shape"] if not part.is_empty() else ""
	var drawn: String = _drawn.get(id, "")
	if drawn != key:
		if drawn != "":
			_take_out(_batches[drawn], id)
		if key != "":
			_put_in(_batch(key, part), id)
		_drawn[id] = key
	if key == "":
		_drawn.erase(id)
		_drop_body(id)
		return
	_place(_batches[key], id, part)
	_collide(id, part)


func _batch(key: String, part: Dictionary) -> Dictionary:
	if _batches.has(key):
		return _batches[key]
	var drawer := MultiMeshInstance3D.new()
	drawer.multimesh = MultiMesh.new()
	drawer.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	drawer.multimesh.use_colors = true
	drawer.multimesh.mesh = Solids.mesh(part["shape"])
	drawer.material_override = Finishes.material(Finishes.key(part))
	drawer.custom_aabb = Solids.EVERYWHERE
	add_child(drawer)
	_batches[key] = {"drawer": drawer, "ids": [], "slots": {}, "room": 0}
	return _batches[key]


func _put_in(batch: Dictionary, id: int) -> void:
	batch["slots"][id] = batch["ids"].size()
	batch["ids"].append(id)
	if batch["ids"].size() > batch["room"]:
		_grow(batch)
	batch["drawer"].multimesh.visible_instance_count = batch["ids"].size()


# Making room clears a batch, so every part already in it is written again.
func _grow(batch: Dictionary) -> void:
	batch["room"] = maxi(FIRST_ROOM, batch["room"] * 2)
	batch["drawer"].multimesh.instance_count = batch["room"]
	for other: int in batch["ids"]:
		var part := _store.part(other)
		if not part.is_empty():
			_place(batch, other, part)


# The last part of the batch takes the freed slot.
func _take_out(batch: Dictionary, id: int) -> void:
	var slot: int = batch["slots"][id]
	var last: int = batch["ids"].pop_back()
	batch["slots"].erase(id)
	if last != id:
		batch["ids"][slot] = last
		batch["slots"][last] = slot
		var drawer: MultiMesh = batch["drawer"].multimesh
		var end: int = batch["ids"].size()
		drawer.set_instance_transform(slot, drawer.get_instance_transform(end))
		drawer.set_instance_color(slot, drawer.get_instance_color(end))
	batch["drawer"].multimesh.visible_instance_count = batch["ids"].size()


func _place(batch: Dictionary, id: int, part: Dictionary) -> void:
	var drawer: MultiMesh = batch["drawer"].multimesh
	var slot: int = batch["slots"][id]
	var tint: Color = part["color"]
	tint.a = 1.0 - part["transparency"]
	drawer.set_instance_transform(slot, Parts.boxed(part))
	drawer.set_instance_color(slot, tint)


# Solid parts get a still body on the world layer; the walker and the camera find it by ray.
func _collide(id: int, part: Dictionary) -> void:
	if not part["collide"]:
		_drop_body(id)
		return
	var key := "%s|%s" % [part["shape"], part["size"]]
	if not _bodies.has(id):
		_bodies[id] = {"rid": _new_body(), "collider": ""}
	var body: Dictionary = _bodies[id]
	if body["collider"] != key:
		_release_collider(body["collider"])
		PhysicsServer3D.body_clear_shapes(body["rid"])
		PhysicsServer3D.body_add_shape(body["rid"], _collider(key, part).get_rid())
		body["collider"] = key
	var placed := Transform3D(Basis(part["turn"]), part["at"])
	PhysicsServer3D.body_set_state(body["rid"], PhysicsServer3D.BODY_STATE_TRANSFORM, placed)


func _new_body() -> RID:
	var rid := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(rid, WORLD_LAYER)
	PhysicsServer3D.body_set_collision_mask(rid, 0)
	PhysicsServer3D.body_attach_object_instance_id(rid, get_instance_id())
	PhysicsServer3D.body_set_space(rid, get_world_3d().space)
	return rid


func _drop_body(id: int) -> void:
	if not _bodies.has(id):
		return
	_release_collider(_bodies[id]["collider"])
	PhysicsServer3D.free_rid(_bodies[id]["rid"])
	_bodies.erase(id)


# Parts of the same shape and size share one collider.
func _collider(key: String, part: Dictionary) -> Shape3D:
	if _colliders.has(key):
		_colliders[key]["uses"] += 1
		return _colliders[key]["shape"]
	_colliders[key] = {"shape": _make_collider(part["shape"], part["size"]), "uses": 1}
	return _colliders[key]["shape"]


func _release_collider(key: String) -> void:
	if not _colliders.has(key):
		return
	_colliders[key]["uses"] -= 1
	if _colliders[key]["uses"] <= 0:
		_colliders.erase(key)


static func _make_collider(shape: String, size: Vector3) -> Shape3D:
	if shape == "block":
		var box := BoxShape3D.new()
		box.size = size
		return box
	var is_round := absf(size.x - size.y) < ROUND_SLACK and absf(size.y - size.z) < ROUND_SLACK
	if shape == "sphere" and is_round:
		var ball := SphereShape3D.new()
		ball.radius = size.x * 0.5
		return ball
	var hull := ConvexPolygonShape3D.new()
	hull.points = Solids.hull(shape, size)
	return hull
