# Everyone else in the world: their countryballs, moved, dressed and given speech as reported.
extends Node3D

signal player_clicked(id: int)

const Countryball := preload("res://src/character/countryball.gd")
const MoveBuffer := preload("res://src/character/move_buffer.gd")
const Ground := preload("res://src/character/ground.gd")
const SurfaceFrame := preload("res://src/planet/surface_frame.gd")
const Services := preload("res://src/core/services.gd")
const PlanetSpace := preload("res://src/core/planet_space.gd")
const ANIMATE_RANGE := 60.0
const SHOWN_RANGE := 300.0
const FAR_EVERY := 4
const MOST_SHOWN := 256
const ROW_LENGTH := 6
const MOUSE := -1
const CLICK_SLOP := 10.0
const CLICK_MSEC := 400
const PICK_RADIUS := 0.6
const PICK_REACH := 120.0
const SIGHT_STEPS := 8
const NOBODY := 0
const MISSED := -1.0
const SHORTEST_STEP := 0.0001

var _planet: Node3D
var _ground: RefCounted
var _others := {}
var _presses := {}
var _clock := 0.0
# The players something else shows: id -> true, or the node that stands where they are once
# whoever shows them has named it. None of them has a ball here.
var _shown_elsewhere := {}


# The balls stand in the planet's own metres, so this node keeps itself where the planet is.
func setup(planet: Node3D) -> void:
	_planet = planet
	_ground = Ground.new(planet)
	PlanetSpace.keep(self, planet)
	var game := Services.game()
	game.entered.connect(func(_welcome): _show_everyone())
	game.ended.connect(func(_reason): _clear())
	game.player_joined.connect(_add)
	game.player_left.connect(_forget)
	game.players_moved.connect(_on_moved)
	game.look_changed.connect(_on_look)
	game.chat_received.connect(_on_chat)
	_show_everyone()


# The node that stands where a player is, or null: their ball, or what show_elsewhere() named.
func node_for(id: int) -> Node3D:
	if _others.has(id):
		return _others[id]["ball"]
	var stands: Variant = _shown_elsewhere.get(id)
	if is_instance_valid(stands) and stands is Node3D and stands.is_visible_in_tree():
		return stands
	return null


# How far from the view a player is shown, in the planet's metres: the one place that says so.
# It is the viewer's own choice (players_limited, players_distance), the same for every player seen.
func shown_range() -> float:
	var settings := Services.settings() if is_inside_tree() else null
	if settings == null:
		return SHOWN_RANGE
	if settings.value("players_limited") == false:
		return INF
	var chosen: Variant = settings.value("players_distance")
	return float(chosen) if chosen is float or chosen is int else SHOWN_RANGE


# Whether a player standing at this point of the planet's own metres is shown from where the
# view is now. Whoever shows a player in this node's place shows them exactly then.
func is_shown_at(place: Vector3) -> bool:
	return place.distance_to(_eye()) < shown_range()


# Where the view is from, in the planet's own metres.
func _eye() -> Vector3:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	return to_local(camera.global_position) if camera != null else Vector3.ZERO


# Leaves a player to something else that shows them: they have no ball here until told otherwise.
func show_elsewhere(id: int, elsewhere: bool) -> void:
	if elsewhere == _shown_elsewhere.has(id):
		return
	if elsewhere:
		_shown_elsewhere[id] = true
		_remove(id)
	else:
		_shown_elsewhere.erase(id)
		_add(Services.game().players.get(id))


# Whoever shows a player elsewhere says which node stands where they are, once it does; null
# when none does any more.
func stand_elsewhere(id: int, stands: Node3D) -> void:
	if _shown_elsewhere.has(id):
		_shown_elsewhere[id] = stands if stands != null else true


# The id of the player a ray of the scene meets first within reach, in metres, or NOBODY (0).
func pick(origin: Vector3, direction: Vector3, reach := PICK_REACH) -> int:
	origin = to_local(origin)
	direction = PlanetSpace.direction(self, direction)
	var found := NOBODY
	var nearest := reach
	for id: int in _others:
		var along := _ray_meets(_others[id]["ball"], origin, direction)
		if along >= 0.0 and along < nearest:
			nearest = along
			found = id
	if found == NOBODY:
		return NOBODY
	var target := origin + direction * nearest
	var clear: float = _ground.clear_distance(origin, target, SIGHT_STEPS, 0.0)
	return found if clear >= nearest - PICK_RADIUS else NOBODY


func _process(delta: float) -> void:
	_clock += delta
	PlanetSpace.keep(self, _planet)
	var eye := _eye()
	var turn := Engine.get_process_frames() % FAR_EVERY
	for id: int in _others:
		_draw(_others[id], eye, id % FAR_EVERY == turn, delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_pointer(event.index, event.pressed, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			_pointer(MOUSE, event.pressed, event.position)


# A press and release in one spot is a click on whoever is under it.
func _pointer(pointer: int, pressed: bool, at: Vector2) -> void:
	if pressed:
		if not _is_on_controls(at):
			_presses[pointer] = [at, Time.get_ticks_msec()]
		return
	var press: Variant = _presses.get(pointer)
	_presses.erase(pointer)
	var camera := get_viewport().get_camera_3d()
	if press == null or camera == null or at.distance_to(press[0]) > CLICK_SLOP:
		return
	if Time.get_ticks_msec() - press[1] > CLICK_MSEC:
		return
	var id := pick(camera.project_ray_origin(at), camera.project_ray_normal(at))
	if id != NOBODY:
		player_clicked.emit(id)


func _is_on_controls(at: Vector2) -> bool:
	for controls in get_tree().get_nodes_in_group(Services.SCREEN_CONTROLS):
		if controls.covers(at):
			return true
	return false


# Distance along the ray to the ball, or MISSED when the ray passes it by.
func _ray_meets(ball: Node3D, origin: Vector3, direction: Vector3) -> float:
	if not ball.visible:
		return MISSED
	var half: float = ball.height() * 0.5
	var centre := ball.position + ball.basis.y * half
	var along := (centre - origin).dot(direction)
	var miss := (origin + direction * along).distance_to(centre)
	return along if along > 0.0 and miss <= maxf(half, PICK_RADIUS) else MISSED


func _show_everyone() -> void:
	_clear()
	var everyone: Dictionary = Services.game().players
	for id: Variant in everyone:
		_add(everyone[id])


func _clear() -> void:
	_shown_elsewhere.clear()
	for id: int in _others.keys():
		_remove(id)


func _add(player: Variant) -> void:
	if not _is_player(player) or _others.size() >= MOST_SHOWN:
		return
	var id := int(player["id"])
	if id == Services.game().me.get("id") or _others.has(id) or _shown_elsewhere.has(id):
		return
	var ball: Node3D = Countryball.new()
	add_child(ball)
	ball.set_label(player["name"])
	ball.apply_look(player["look"])
	var entry := {"ball": ball, "moves": MoveBuffer.new(), "rest": false, "placed": _clock}
	entry.merge({"speed": 0.0, "rise": 0.0, "state": int(player["s"])})
	entry["moves"].push(_clock - MoveBuffer.DELAY, player["p"], player["yaw"], int(player["s"]))
	_others[id] = entry
	_place(entry)


static func _is_player(player: Variant) -> bool:
	if not player is Dictionary:
		return false
	for key: String in ["id", "yaw", "s"]:
		if not _is_number(player.get(key)):
			return false
	var at: Variant = player.get("p")
	if not at is Vector3 or not at.is_finite() or at.is_zero_approx():
		return false
	return player.get("name") is String and player.get("look") is Dictionary


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


# Whoever comes later under the same id is shown here until something says otherwise.
func _forget(id: int) -> void:
	_shown_elsewhere.erase(id)
	_remove(id)


func _remove(id: int) -> void:
	if _others.has(id):
		_others[id]["ball"].queue_free()
		_others.erase(id)


# Each row is [id, x, y, z, yaw, state].
func _on_moved(rows: Variant) -> void:
	if not rows is Array:
		return
	for row: Variant in rows:
		if not row is Array or row.size() != ROW_LENGTH or not row.all(_is_number):
			continue
		var at := Vector3(row[1], row[2], row[3])
		var entry: Variant = _others.get(int(row[0]))
		if entry != null and not at.is_zero_approx():
			entry["moves"].push(_clock, at, row[4], int(row[5]))
			entry["rest"] = false


func _on_look(id: Variant, look: Variant) -> void:
	if _others.has(id) and look is Dictionary:
		_others[id]["ball"].apply_look(look)


func _on_chat(id: Variant, _speaker: Variant, text: Variant) -> void:
	if _others.has(id) and text is String:
		_others[id]["ball"].say(text)


# Near players move and animate every frame; far ones are moved now and then and not animated.
func _draw(entry: Dictionary, eye: Vector3, far_turn: bool, delta: float) -> void:
	var ball: Node3D = entry["ball"]
	var away := ball.position.distance_to(eye)
	var near := away < ANIMATE_RANGE
	if far_turn:
		ball.visible = away < shown_range()
	if not entry["rest"] and (near or far_turn):
		_place(entry)
	if near:
		ball.vertical_speed = entry["rise"]
		var state: int = entry["state"]
		var on_floor := state & Services.ON_FLOOR != 0
		ball.animate(entry["speed"], on_floor, state & Services.SWIMMING != 0, delta)


func _place(entry: Dictionary) -> void:
	var ball: Node3D = entry["ball"]
	var shown: Dictionary = entry["moves"].at(_clock)
	var at: Vector3 = shown["position"]
	var up := SurfaceFrame.up(Vector3.ZERO, at)
	var elapsed := maxf(_clock - entry["placed"], SHORTEST_STEP)
	entry["rest"] = entry["moves"].is_settled(_clock)
	entry["speed"] = 0.0 if entry["rest"] else (at - ball.position).slide(up).length() / elapsed
	entry["rise"] = 0.0 if entry["rest"] else (at.length() - ball.position.length()) / elapsed
	entry["state"] = shown["state"]
	entry["placed"] = _clock
	ball.transform = Transform3D(SurfaceFrame.basis_along(up, shown["facing"]), at)
