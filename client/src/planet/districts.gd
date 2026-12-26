# Streams a map's buildings: fetches each district's pieces as the viewer nears, drops them after.
@tool
extends Node3D

const JsonFile := preload("res://src/core/json_file.gd")
const Budget := preload("res://src/core/frame_budget.gd")
const INDEX := "districts.json"
const PACKS := "/root/Packs"
const REASSESS := 0.2
# A piece is dropped this many times farther out than it is fetched, so a border does not flicker.
const KEEP := 1.15
const IN_FLIGHT_LIMIT := 2
# Solid shapes this near the viewer must be in place before the ground counts as ready.
const FOOTING := 10.0
const KINDS := ["outline", "mid", "solid", "near", "rooms"]

# Folder of the index; empty means the folder of the planet's scene.
var index_folder := ""
# Folder that holds one folder per pack.
var content_folder := "res://content"

var _planet: Node3D
var _districts: Array[District] = []
var _pieces: Array[Piece] = []
var _queue: Array[Piece] = []
var _in_flight := 0
var _since := REASSESS


class Piece:
	var path := ""
	var packs := []
	var centre := Vector3.ZERO
	# The box that holds the piece: its three axes and half its length along each.
	var axes := Basis.IDENTITY
	var half := Vector3.ZERO
	var reach := 0.0
	var gap := INF
	var node: Node3D
	var is_fetching := false
	var is_mounted := false
	var has_failed := false


class District:
	var outline: Piece
	var mid: Piece
	var solid: Piece
	var near: Array[Piece] = []
	var rooms: Array[Piece] = []


func _ready() -> void:
	_planet = get_parent() as Node3D
	if _planet == null or not _planet.has_method("viewer"):
		return
	var folder := index_folder
	if folder == "":
		folder = _planet.scene_file_path.get_base_dir()
	var index := JsonFile.read(folder.path_join(INDEX))
	for entry: Dictionary in index.get("districts", []):
		_districts.append(_district(entry, index["reach"], folder))
	if _planet.has_method("wait_for_solid"):
		_planet.wait_for_solid(is_solid_near)


func _process(delta: float) -> void:
	if _districts.is_empty():
		return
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


# How many pieces are in the scene now.
func shown() -> int:
	var count := 0
	for piece in _pieces:
		count += 1 if piece.node != null else 0
	return count


# True when nothing wanted is still on its way.
func is_settled() -> bool:
	return _queue.is_empty() and _in_flight == 0


func _district(entry: Dictionary, reach: Dictionary, folder: String) -> District:
	var district := District.new()
	if entry.has("outline"):
		district.outline = _piece({}, entry, reach["outline"])
		district.outline.path = folder.path_join(entry["outline"])
	if entry.has("mid"):
		district.mid = _piece(entry["mid"], entry, reach["mid"])
	if entry.has("solid"):
		district.solid = _piece(entry["solid"], entry, reach["solid"])
	for part: Dictionary in entry["near"]:
		district.near.append(_piece(part, entry, reach["near"]))
	for part: Dictionary in entry["rooms"]:
		district.rooms.append(_piece(part, part, reach["rooms"]))
	return district


# The piece an entry names, fetched within reach of the box that bounds describes.
func _piece(entry: Dictionary, bounds: Dictionary, reach: float) -> Piece:
	var piece := Piece.new()
	var axes: Array = bounds["axes"]
	piece.centre = _point(bounds["centre"])
	piece.axes = Basis(_point(axes.slice(0, 3)), _point(axes.slice(3, 6)), _point(axes.slice(6, 9)))
	piece.half = _point(bounds["half"])
	piece.reach = reach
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


# Drops what is now too far and lines up what is now near enough, nearest first.
func _reassess(viewer: Vector3) -> void:
	_queue.clear()
	for piece in _pieces:
		piece.gap = _gap(piece, viewer)
		if not _is_wanted(piece):
			_drop(piece)
		elif piece.node == null and not piece.has_failed:
			_queue.append(piece)
	_queue.sort_custom(func(a: Piece, b: Piece) -> bool: return a.gap < b.gap)
	for district in _districts:
		_show(district)


func _is_wanted(piece: Piece) -> bool:
	var is_held := piece.node != null or piece.is_fetching
	return piece.gap < piece.reach * (KEEP if is_held else 1.0)


func _drop(piece: Piece) -> void:
	piece.has_failed = false
	if piece.node != null:
		piece.node.queue_free()
		piece.node = null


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
		return
	piece.node = scene.instantiate()
	piece.node.visible = false
	add_child(piece.node, false, Node.INTERNAL_MODE_BACK)
	for district in _districts:
		_show(district)


# Shows the finest outside that is whole: the full one, else the simplified one, else the outline.
func _show(district: District) -> void:
	var has_near := not district.near.is_empty()
	for piece in district.near:
		has_near = has_near and piece.node != null
	var has_mid := district.mid != null and district.mid.node != null
	for piece in district.near:
		_set_shown(piece, has_near or district.mid == null)
	_set_shown(district.mid, not has_near)
	_set_shown(district.outline, not has_near and not has_mid)
	_set_shown(district.solid, true)
	for piece in district.rooms:
		_set_shown(piece, true)


func _set_shown(piece: Piece, is_shown: bool) -> void:
	if piece != null and piece.node != null:
		piece.node.visible = is_shown
