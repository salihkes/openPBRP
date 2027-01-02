# Streams a map's buildings: fetches each district's pieces as the viewer nears, then keeps them.
@tool
extends Node3D

# Emitted with each piece as it takes its place in the scene.
signal piece_placed(piece: Node3D)

const JsonFile := preload("res://src/core/json_file.gd")
const Budget := preload("res://src/core/frame_budget.gd")
const PlanetSpace := preload("res://src/core/planet_space.gd")
const WebSurface := preload("res://src/sky/web_surface.gd")
const Lamps := preload("res://src/planet/lamps.gd")
# Marks a piece for the weather to leave alone: indoors, or ground that takes it by itself.
const META_EXPOSED := &"weather"
const INDEX := "districts.json"
const PACKS := "/root/Packs"
const REASSESS := 0.2
const IN_FLIGHT_LIMIT := 2
# Solid shapes this near the viewer must be in place before the ground counts as ready.
const FOOTING := 10.0
# A building's whole inside is fetched once the viewer is this near its box.
const DOORSTEP := 1.0
# Details are hidden this many times farther out than they are shown, so a border does not flicker.
const HYSTERESIS := 1.1
# Runs after the ground's own scripts, which so get first use of the shared frame allowance.
const AFTER_GROUND := 1
const SOLID := "solid"
# Rock with a passage through it, solid too but in sight from farther off.
const GROUND := "ground"
const ROOMS := "rooms"
# How the packs that hold a region's materials are named (tools/districts_export.gd).
const MATERIALS := "_materials"

# Farther than this a building shows its simplified outside. Nothing is given up, only hidden.
var draw_distance := INF
# Folder of the index; empty means the folder of the planet's scene.
var index_folder := ""
# Folder that holds one folder per pack.
var content_folder := "res://content"

# Kind of piece -> metres from which it is fetched.
var _reach := {}
var _planet: Node3D
var _districts: Array[District] = []
var _pieces: Array[Piece] = []
var _queue: Array[Piece] = []
var _in_flight := 0
var _since := REASSESS
# Until there is ground to arrive on, only what stands underfoot is fetched and loaded.
var _waits_for_ground := false
# Whether the server's lamps light by the lamps' texture, asked as the first piece arrives:
# where they do not, nothing of it is run, and pieces arrive exactly as they did.
var _lights_by_texture := false
var _is_light_asked := false


class Piece:
	var path := ""
	var packs := []
	var centre := Vector3.ZERO
	# The box that holds the piece: its three axes and half its length along each.
	var axes := Basis.IDENTITY
	var half := Vector3.ZERO
	var kind := ""
	var gap := INF
	var node: Node3D
	var is_fetching := false
	var is_mounted := false
	var has_failed := false
	var is_entered := false
	var is_underfoot := false


class District:
	var is_close := true
	var outline: Piece
	var mid: Piece
	var solid: Piece
	var near: Array[Piece] = []
	var rooms: Array[Piece] = []


func _ready() -> void:
	process_priority = AFTER_GROUND
	_planet = get_parent() as Node3D
	if _planet == null or not _planet.has_method("viewer"):
		return
	var folder := index_folder
	if folder == "":
		folder = _planet.scene_file_path.get_base_dir()
	var index := JsonFile.read(folder.path_join(INDEX))
	_reach = index.get("reach", {}).duplicate()
	for entry: Dictionary in index.get("districts", []):
		_districts.append(_district(entry, folder))
	if _planet.has_method("wait_for_solid"):
		_planet.wait_for_solid(is_solid_near)
	if _planet.has_signal("surface_ready") and not Engine.is_editor_hint():
		_waits_for_ground = true
		_planet.surface_ready.connect(_on_surface_ready, CONNECT_ONE_SHOT)


func _exit_tree() -> void:
	if _lights_by_texture:
		Lamps.clear()


func _process(delta: float) -> void:
	if _districts.is_empty():
		return
	if _lights_by_texture:
		Lamps.place(global_transform.affine_inverse())
	_since += delta
	if _since >= REASSESS:
		_since = 0.0
		_reassess(_planet.viewer())
	_fetch_next()
	_load_next()


# True once every solid shape close to a point is in place, or cannot be had.
func is_solid_near(point: Vector3) -> bool:
	for district in _districts:
		var solid := district.solid
		if solid == null or solid.node != null or solid.has_failed:
			continue
		if _gap(solid, point) < FOOTING:
			return false
	return true


# Changes how near the viewer must be for a kind of piece to be fetched: near or rooms.
func set_reach(kind: String, metres: float) -> void:
	_reach[kind] = metres


# Every piece in the scene now.
func placed() -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	for piece in _pieces:
		if piece.node != null:
			nodes.append(piece.node)
	return nodes


# How many pieces are in the scene now.
func shown() -> int:
	return placed().size()


# True when nothing wanted is still on its way.
func is_settled() -> bool:
	return _queue.is_empty() and _in_flight == 0


func _district(entry: Dictionary, folder: String) -> District:
	var district := District.new()
	if entry.has("outline"):
		district.outline = _piece({}, entry, "outline")
		district.outline.path = folder.path_join(entry["outline"])
	if entry.has("mid"):
		district.mid = _piece(entry["mid"], entry, "mid")
	if entry.has("solid"):
		district.solid = _piece(entry["solid"], entry, SOLID)
	if entry.has("ground"):
		district.solid = _piece(entry["ground"], entry, GROUND)
	for part: Dictionary in entry["near"]:
		district.near.append(_piece(part, entry, "near"))
	for part: Dictionary in entry["rooms"]:
		district.rooms.append(_piece(part, part, ROOMS))
	return district


# The piece an entry names, fetched within reach of the box that bounds describes.
func _piece(entry: Dictionary, bounds: Dictionary, kind: String) -> Piece:
	var piece := Piece.new()
	var axes: Array = bounds["axes"]
	piece.centre = _point(bounds["centre"])
	piece.axes = Basis(_point(axes.slice(0, 3)), _point(axes.slice(3, 6)), _point(axes.slice(6, 9)))
	piece.half = _point(bounds["half"])
	piece.kind = kind
	if not entry.is_empty():
		piece.path = content_folder.path_join(entry["pack"]).path_join(entry["file"])
		piece.packs = entry["needs"] + [entry["pack"]]
	_pieces.append(piece)
	return piece


func _point(numbers: Array) -> Vector3:
	return Vector3(numbers[0], numbers[1], numbers[2])


# Metres from a point to the piece's box; 0 inside it.
func _gap(piece: Piece, point: Vector3) -> float:
	var along := ((point - piece.centre) * piece.axes).abs()
	return (along - piece.half).max(Vector3.ZERO).length()


# Lines up what is now near enough and not yet here, most urgent first.
func _reassess(viewer: Vector3) -> void:
	_queue.clear()
	for piece in _pieces:
		piece.gap = _gap(piece, viewer)
	for district in _districts:
		_approach(district)
	for piece in _pieces:
		piece.is_underfoot = piece.kind in [SOLID, GROUND] and piece.gap < FOOTING
		if piece.node != null:
			continue
		if not _is_in_reach(piece):
			piece.has_failed = false
		if _is_wanted(piece):
			_queue.append(piece)
	_queue.sort_custom(_is_more_urgent)


# Solid shapes underfoot come first, as the player cannot enter without them; then the nearest.
func _is_more_urgent(a: Piece, b: Piece) -> bool:
	if a.is_underfoot != b.is_underfoot:
		return a.is_underfoot
	return a.gap < b.gap


# What has been fetched is wanted however far the viewer has gone since.
func _is_wanted(piece: Piece) -> bool:
	if _waits_for_ground and not piece.is_underfoot:
		return false
	return piece.is_mounted or (_is_in_reach(piece) and not piece.has_failed)


func _is_in_reach(piece: Piece) -> bool:
	return piece.is_entered or piece.gap < _reach[piece.kind]


# Notes whether the viewer has entered a building, and whether its details are to be drawn.
func _approach(district: District) -> void:
	var outside: Piece = district.near[0] if not district.near.is_empty() else district.mid
	if outside == null:
		return
	for room in district.rooms:
		room.is_entered = outside.gap < DOORSTEP
	var is_close := outside.gap < draw_distance * (HYSTERESIS if district.is_close else 1.0)
	if is_close != district.is_close:
		district.is_close = is_close
		_show(district)


func _on_surface_ready() -> void:
	_waits_for_ground = false


func _fetch_next() -> void:
	for piece in _queue:
		if _in_flight >= IN_FLIGHT_LIMIT:
			return
		if not piece.is_mounted and not piece.is_fetching:
			_fetch(piece)


func _fetch(piece: Piece) -> void:
	var packs := get_node_or_null(PACKS)
	if Engine.is_editor_hint() or packs == null or packs.is_local():
		piece.is_mounted = true
		return
	piece.is_fetching = true
	_in_flight += 1
	var ok: bool = await packs.need(piece.packs)
	_in_flight -= 1
	piece.is_fetching = false
	piece.is_mounted = ok
	piece.has_failed = not ok


# Brings the nearest fetched piece into the scene while this frame's allowance lasts.
func _load_next() -> void:
	for piece in _queue:
		if not piece.is_mounted:
			continue
		if not Budget.remains():
			return
		_queue.erase(piece)
		_load(piece)
		return


func _load(piece: Piece) -> void:
	var scene := load(piece.path) as PackedScene
	if scene == null:
		piece.has_failed = true
		piece.is_mounted = false
		return
	piece.node = scene.instantiate()
	piece.node.visible = false
	if piece.kind in [ROOMS, GROUND]:
		piece.node.set_meta(META_EXPOSED, false)
	add_child(piece.node, false, Node.INTERNAL_MODE_BACK)
	if not _is_light_asked:
		_is_light_asked = true
		_lights_by_texture = Lamps.is_on()
	if _lights_by_texture:
		Lamps.take(piece.node, self)
	PlanetSpace.fit_lights(piece.node, self)
	WebSurface.dress(piece.node)
	if piece.kind == GROUND:
		_planet.add_volume(piece.node)
	piece_placed.emit(piece.node)
	for district in _districts:
		_show(district)


# Awaited behind a loading screen: the shaders of the materials shown around a point are noted
# for WebSurface.warmed(), their packs fetched first. Far from every piece, the nearest's are.
func note_shaders_near(point: Vector3) -> void:
	if not WebSurface.is_needed():
		return
	var ids := _materials_near(point)
	var packs := get_node_or_null(PACKS)
	if packs != null and not packs.is_local() and not await packs.need(ids):
		return
	for id: String in ids:
		await WebSurface.warm(content_folder.path_join(id))


# The packs of materials needed by the pieces in reach of a point, else by the nearest piece.
func _materials_near(point: Vector3) -> Array:
	var ids := []
	var nearest: Piece = null
	for piece in _pieces:
		var needed := piece.packs.filter(func(id: String) -> bool: return id.ends_with(MATERIALS))
		if needed.is_empty():
			continue
		var gap := _gap(piece, point)
		if nearest == null or gap < _gap(nearest, point):
			nearest = piece
		if gap < _reach[piece.kind]:
			ids.append_array(needed.filter(func(id: String) -> bool: return not ids.has(id)))
	if ids.is_empty() and nearest != null:
		ids = nearest.packs.filter(func(id: String) -> bool: return id.ends_with(MATERIALS))
	return ids


# Shows every full piece of a close district; the simplified outside, else the outline, stands in
# until the full outside is whole, and for a district too far for details.
func _show(district: District) -> void:
	var has_near := not district.near.is_empty()
	for piece in district.near:
		has_near = has_near and piece.node != null
	var has_mid := district.mid != null and district.mid.node != null
	var has_outline := district.outline != null and district.outline.node != null
	var is_detailed := district.is_close or not (has_mid or has_outline)
	var is_whole := has_near and is_detailed
	for piece in district.near:
		_set_shown(piece, is_detailed)
	_set_shown(district.mid, not is_whole)
	_set_shown(district.outline, not is_whole and not has_mid)
	_set_shown(district.solid, true)
	for piece in district.rooms:
		_set_shown(piece, is_detailed)


func _set_shown(piece: Piece, is_shown: bool) -> void:
	if piece != null and piece.node != null:
		piece.node.visible = is_shown
		if _lights_by_texture:
			Lamps.show(piece.node, is_shown)
