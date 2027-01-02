# Finds the lamps that cast shadows: the web adds each to its frame as it adds the sun.
extends RefCounted

# As many as web_frame.gd's row has places for.
const SLOTS := 8
const LOOK_EVERY_MSEC := 1000

# Every lamp seen in the tree, by instance id, and those of them that cast shadows.
static var _lamps := {}
static var _casting: Array[WeakRef] = []
static var _looked_at := -LOOK_EVERY_MSEC
static var _is_watching := false


# From now on every lamp that enters the tree is known.
static func watch(tree: SceneTree) -> void:
	if _is_watching:
		return
	_is_watching = true
	tree.node_added.connect(_note)
	for light: Node in tree.root.find_children("*", "Light3D", true, false):
		_note(light)


# Where in the scene the shadow-casting lamps nearest an eye are, SLOTS at most.
static func casting(eye: Vector3) -> Array[Vector3]:
	if Time.get_ticks_msec() - _looked_at >= LOOK_EVERY_MSEC:
		_look()
	var places: Array[Vector3] = []
	for entry in _casting:
		var lamp := entry.get_ref() as Light3D
		if lamp != null and lamp.is_inside_tree() and lamp.is_visible_in_tree():
			places.append(lamp.global_position)
	if places.size() > SLOTS:
		places.sort_custom(func(a: Vector3, b: Vector3) -> bool:
			return eye.distance_squared_to(a) < eye.distance_squared_to(b))
		places.resize(SLOTS)
	return places


static func _note(node: Node) -> void:
	if node is OmniLight3D or node is SpotLight3D:
		_lamps[node.get_instance_id()] = weakref(node)


# A lamp may be given or lose its shadow at any time, so they are all looked at now and then.
static func _look() -> void:
	_looked_at = Time.get_ticks_msec()
	_casting.clear()
	for id: int in _lamps.keys():
		var lamp := (_lamps[id] as WeakRef).get_ref() as Light3D
		if lamp == null:
			_lamps.erase(id)
		elif lamp.shadow_enabled:
			_casting.append(_lamps[id])
