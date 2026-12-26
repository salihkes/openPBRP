# The lights of parts: only the few nearest the viewer shine, fewer on lower quality.
extends Node3D

const Store := preload("res://plugins/build/store.gd")
const Parts := preload("res://plugins/build/parts.gd")
const LIT_BY_QUALITY := [2, 4, 8]
const CHOOSE_EVERY := 0.4
const FARTHEST := 160.0
const ENERGY := 1.2
const WIDEST_SPOT := 89.0

var _store: Store
var _lit := {}
var _shining := {}
var _spare := {Parts.SPOT: [], Parts.POINT: []}
var _since_choice := CHOOSE_EVERY


func setup(store: Store) -> void:
	_store = store
	store.changed.connect(_note)
	store.reset.connect(_note_all)
	_note_all()


# How many lights may shine at once on this device.
static func most() -> int:
	return LIT_BY_QUALITY[clampi(Settings.value("quality"), 0, LIT_BY_QUALITY.size() - 1)]


func shining() -> int:
	return _shining.size()


func _process(delta: float) -> void:
	_since_choice += delta
	if _since_choice >= CHOOSE_EVERY:
		_since_choice = 0.0
		_choose()
	for id: int in _shining:
		_aim(_shining[id], _store.part(id))


func _note(id: int) -> void:
	var part := _store.part(id)
	if part.is_empty() or part["light"]["kind"] == Parts.UNLIT:
		_lit.erase(id)
		_put_out(id)
	else:
		_lit[id] = true
		_since_choice = CHOOSE_EVERY


func _note_all() -> void:
	for id: int in _shining.keys():
		_put_out(id)
	_lit.clear()
	for id: int in _store.ids():
		_note(id)


# Lights the nearest lamps and puts out the rest.
func _choose() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var near := _lit.keys().filter(
		func(id): return eye.distance_to(_store.part(id)["at"]) < FARTHEST
	)
	near.sort_custom(func(a, b): return _nearer(eye, a, b))
	var chosen := near.slice(0, most())
	for id: int in _shining.keys():
		if not id in chosen or _shining[id].get_meta("kind") != _store.part(id)["light"]["kind"]:
			_put_out(id)
	for id: int in chosen:
		if not _shining.has(id):
			_shining[id] = _take(_store.part(id)["light"]["kind"])


func _nearer(eye: Vector3, a: int, b: int) -> bool:
	return eye.distance_squared_to(_store.part(a)["at"]) \
			< eye.distance_squared_to(_store.part(b)["at"])


func _take(kind: String) -> Light3D:
	if not _spare[kind].is_empty():
		var kept: Light3D = _spare[kind].pop_back()
		kept.show()
		return kept
	var light: Light3D = SpotLight3D.new() if kind == Parts.SPOT else OmniLight3D.new()
	light.set_meta("kind", kind)
	light.shadow_enabled = false
	add_child(light)
	return light


func _put_out(id: int) -> void:
	if not _shining.has(id):
		return
	var light: Light3D = _shining[id]
	light.hide()
	_spare[light.get_meta("kind")].append(light)
	_shining.erase(id)


# A spotlight shines out of the middle of its face; a point light sits at the part's centre.
func _aim(light: Light3D, part: Dictionary) -> void:
	if part.is_empty():
		return
	var lamp: Dictionary = part["light"]
	var own := Basis(part["turn"])
	var out: Vector3 = Parts.FACE_NORMALS[lamp["face"]]
	light.light_color = lamp["color"]
	light.light_energy = lamp["brightness"] * ENERGY
	if light is SpotLight3D:
		var across: Vector3 = Vector3.UP if absf(out.y) < 0.5 else Vector3.BACK
		var facing := own * Basis.looking_at(out, across)
		light.global_transform = Transform3D(facing, part["at"] + own * (out * part["size"] * 0.5))
		light.spot_range = lamp["range"]
		light.spot_angle = minf(lamp["angle"] * 0.5, WIDEST_SPOT)
	else:
		light.global_position = part["at"]
		light.omni_range = lamp["range"]
