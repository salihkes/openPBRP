# The map's flat layer over the 3D picture: orbits, markers, names and the scale bar.
extends Control

const SpaceMath := preload("res://src/galaxy/space_math.gd")
const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const Model := preload("res://src/galaxy/map_model.gd")
const Scene := preload("res://src/galaxy/map_scene.gd")
const Lens := preload("res://src/galaxy/map_lens.gd")
const Guides := preload("res://src/galaxy/map_guides.gd")
const Units := preload("res://src/galaxy/map_units.gd")

const ORBIT_COLOR := Color(0.55, 0.72, 0.95)
const SELECT_COLOR := Color(1.0, 0.88, 0.42)
const PLAYER_COLOR := Color(1.0, 1.0, 1.0)
const YOU_COLOR := Color(0.35, 1.0, 0.62)
const OUTLINE_COLOR := Color(0.0, 0.0, 0.0, 0.7)
const OUTLINE_SIZE := 4
const ORBIT_WIDTH := 1.5
const ORBIT_OPACITY := 0.6
# An orbit shows while the view is between these multiples of its size.
const ORBIT_SHOWN := [0.01, 0.06, 150.0, 600.0]
# Fainter than this, an orbit or a marker is left out; fainter than the second, a name.
const FAINTEST_MARK := 0.01
const FAINTEST_NAME := 0.05
const MARKER_RADIUS := {
	Model.KIND_SUN: 6.0, Model.KIND_PLANET: 4.5, Model.KIND_MOON: 3.0,
	Model.KIND_EXOPLANET: 4.5, Model.KIND_SYSTEM: 6.0, Model.KIND_STAR: 0.0,
}
const MARKER_OUTLINE := 1.0
# A body filling more of the view height than this needs no ring to be found.
const SELECTION_LIMIT := 0.04
const SELECTION_SMALLEST := 6.0
const SELECTION_GAP := 5.0
const SELECTION_WIDTH := 2.0
const SELECTION_STEPS := 48
const TOUCH_REACH := 16.0
const LABEL_GAP := 7.0
const LABEL_SPACING := 2.0
const STAR_LABELS := 34
const STAR_LABEL_CLEARANCE := 4.0
# Stars within this many view half-heights of the centre count as inside the view.
const NEARBY_REACH := 1.3
# A planetary system's bodies are marked while the view is inside the system, or its
# star is within this many view half-heights of the centre.
const SYSTEM_REACH := 4.0
const SKY_LABEL_MAGNITUDE := 1.6
const SYSTEM_RING := 7.0
const SYSTEM_RING_WIDTH := 1.5
const SYSTEM_RING_COLOR := Guides.FIELD_COLOR
const MARK_STEPS := 24
const PLAYERS_SHOWN_FROM := 40.0
const PLAYER_NAMES_FROM := 150.0
const PLAYER_DOT := 3.5
const PLAYER_OUTLINE := 1.5
const PLAYER_NAME_CLEARANCE := 4.0
const YOU_RING_GAP := 5.0
const YOU_RING_WIDTH := 2.0
const SCALE_BAR_PIXELS := 130.0
const SCALE_BAR_WIDTH := 2.0
const SCALE_BAR_TICK := 6.0
const SCALE_BAR_OPACITY := 0.9
const SCALE_TEXT_LIFT := 10.0
const CAPTION_GAP := "   "

var model: Model
var selected := ""
var hovered := ""
# Each {direction: Vector3 (the planet's own frame), name: String, you: bool}.
var players: Array[Dictionary] = []
var caption := ""
var _lens := Lens.new()
var _guides := Guides.new()
var _hits: Array[Dictionary] = []
var _taken: Array[Rect2] = []
var _discs: Array[Dictionary] = []
var _font: Font
var _font_size := 16
var _ink := Color.WHITE


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


# Sets what the next redraw shows: the view centre, scale, camera pose and span.
func show_frame(centre: PackedFloat64Array, units_per_metre: float, pose: Transform3D,
		span: float, galactic: float) -> void:
	_lens.aim(centre, units_per_metre, pose, span, galactic)
	queue_redraw()


# The key of the thing nearest a point of the overlay, or "" if none is in reach.
func pick(point: Vector2) -> String:
	var best := ""
	var best_distance := INF
	for hit in _hits:
		var away: float = point.distance_to(hit["at"])
		if away <= hit["reach"] and away < best_distance:
			best_distance = away
			best = hit["key"]
	return best


func _draw() -> void:
	if model == null or size.y < 1.0:
		return
	_font = get_theme_default_font()
	_font_size = get_theme_default_font_size()
	_ink = get_theme_color("font_color", "Label")
	_lens.fit(size)
	_guides.setup(self, model, _lens, _label)
	_hits.clear()
	_taken.clear()
	_discs.clear()
	if _lens.galactic > 0.0:
		_guides.draw_distance_rings()
		_guides.draw_field()
	_draw_orbits()
	_draw_bodies()
	_draw_players()
	_draw_stars()
	_draw_selection()
	_draw_scale_bar()


# Whether a body's planetary system is being shown, which also takes its star being in
# or near the view.
func _live(key: String) -> bool:
	if not model.is_live(key):
		return false
	var system: String = model.things[key]["system"]
	var away := SpaceMath.length(model.relative(system, _lens.centre))
	return away < maxf(SYSTEM_REACH * _lens.span, 2.0 * model.extent(system))


# 0 to 1: how clearly something of a given size in metres reads at this span.
func _shown(extent: float) -> float:
	var span := log(_lens.span)
	var rise := smoothstep(log(ORBIT_SHOWN[0] * extent), log(ORBIT_SHOWN[1] * extent), span)
	var fall := smoothstep(log(ORBIT_SHOWN[2] * extent), log(ORBIT_SHOWN[3] * extent), span)
	return rise * (1.0 - fall)


# How far a body is from what it goes around, metres; 0 for a star.
func _orbit_extent(key: String) -> float:
	var thing: Dictionary = model.things[key]
	if thing["parent"].is_empty() or thing["kind"] in [Model.KIND_STAR, Model.KIND_SYSTEM]:
		return 0.0
	return SpaceMath.distance(thing["offset"], model.things[thing["parent"]]["offset"])


func _draw_orbits() -> void:
	for key: String in model.order:
		var path: PackedVector3Array = model.things[key]["path"]
		var extent := _orbit_extent(key)
		if path.is_empty() or extent <= 0.0 or not _live(key):
			continue
		var strength := _shown(extent)
		if strength <= FAINTEST_MARK:
			continue
		var base := _lens.place(model, model.things[key]["parent"])
		var place := Transform3D(Basis.from_scale(Vector3.ONE * _lens.units_per_metre), base)
		var color := SELECT_COLOR if key == selected else ORBIT_COLOR
		var faded := Color(color, ORBIT_OPACITY * strength)
		_lens.stroke(self, _lens.to_eye * place * path, faded, ORBIT_WIDTH)


func _draw_bodies() -> void:
	for key: String in model.order:
		var thing: Dictionary = model.things[key]
		var dot: float = MARKER_RADIUS[thing["kind"]]
		if dot <= 0.0 or not _live(key):
			continue
		var place := _lens.place(model, key)
		var at := _lens.project(place)
		if not _lens.on_screen(at):
			continue
		var ball := _ball_pixels(thing, place)
		var strength := _body_strength(key)
		if strength <= FAINTEST_MARK and ball < dot:
			continue
		_hits.append({"key": key, "at": at, "reach": maxf(ball, TOUCH_REACH)})
		if ball >= dot:
			_discs.append({"at": at, "radius": ball})
		else:
			_draw_marker(at, dot, Color(thing["color"], strength))
		_label(thing["name"], at, maxf(ball, dot), maxf(strength, float(ball >= dot)))


# The radius in pixels of a thing's sphere in the 3D picture.
func _ball_pixels(thing: Dictionary, place: Vector3) -> float:
	return float(thing["radius_m"]) * _lens.units_per_metre * _lens.focal / _lens.depth(place)


func _draw_marker(at: Vector2, radius: float, color: Color) -> void:
	draw_circle(at, radius + MARKER_OUTLINE, Color(OUTLINE_COLOR, color.a), true, -1.0, true)
	draw_circle(at, radius, color, true, -1.0, true)


# Markers fade with the body's orbit; a star's own marker gives way to the star field.
func _body_strength(key: String) -> float:
	var extent := _orbit_extent(key)
	if extent > 0.0:
		return _shown(extent)
	return 1.0 - _lens.galactic


# Writes a name beside a point unless that spot is taken; returns whether it was drawn.
func _label(text: String, at: Vector2, clearance: float, strength: float) -> bool:
	if strength <= FAINTEST_NAME:
		return false
	var extent := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size)
	var corner := at + Vector2(clearance + LABEL_GAP, -extent.y * 0.5)
	if corner.x + extent.x > size.x - Lens.MARGIN:
		corner.x = at.x - clearance - LABEL_GAP - extent.x
	var box := Rect2(corner, extent)
	for other in _taken:
		if other.intersects(box):
			return false
	_taken.append(box.grow(LABEL_SPACING))
	var baseline := corner + Vector2(0.0, _font.get_ascent(_font_size))
	_write(text, baseline, Color(OUTLINE_COLOR, OUTLINE_COLOR.a * strength), Color(_ink, strength))
	return true


func _write(text: String, baseline: Vector2, outline: Color, ink: Color) -> void:
	draw_string_outline(_font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size,
			OUTLINE_SIZE, outline)
	draw_string(_font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, ink)


func _draw_stars() -> void:
	var near: Array[Dictionary] = []
	var far: Array[Dictionary] = []
	var reach := NEARBY_REACH * Scene.view_half()
	for key: String in model.order:
		if not model.is_star(key):
			continue
		var place := _lens.place(model, key)
		var at := _lens.project(place)
		if not _lens.on_screen(at) or _behind_ball(at):
			continue
		_hits.append({"key": key, "at": at, "reach": TOUCH_REACH})
		var spot := {"key": key, "at": at, "place": place}
		if place.length() < reach:
			near.append(spot)
		else:
			far.append(spot)
	if _lens.galactic > 0.5:
		_draw_stalks(near)
	_label_stars(near, far)


func _draw_stalks(spots: Array[Dictionary]) -> void:
	var places: Array[Vector3] = []
	for spot in spots:
		places.append(spot["place"])
	_guides.draw_stalks(places)


# Names the stars inside the view first, then the bright ones beyond it.
func _label_stars(near: Array[Dictionary], far: Array[Dictionary]) -> void:
	var room := _label_spots(near, true, STAR_LABELS)
	_label_spots(far, false, room)


# Rings the planetary systems and names what should be named; returns the room left.
func _label_spots(spots: Array[Dictionary], are_near: bool, room: int) -> int:
	for spot in spots:
		var key: String = spot["key"]
		var thing: Dictionary = model.things[key]
		if thing["kind"] == Model.KIND_SYSTEM and key != model.open_system:
			var ring := Color(SYSTEM_RING_COLOR, _lens.galactic)
			draw_arc(spot["at"], SYSTEM_RING, 0.0, TAU, MARK_STEPS, ring, SYSTEM_RING_WIDTH, true)
		var wanted := _wants_name(key, are_near, room > 0)
		if wanted and _label(thing["name"], spot["at"], STAR_LABEL_CLEARANCE, 1.0):
			room -= 1
	return room


# The selected, hovered and home stars are always named; the rest while there is room:
# among the stars the near and the bright ones, from inside a system the bright stars.
func _wants_name(key: String, is_near: bool, has_room: bool) -> bool:
	var thing: Dictionary = model.things[key]
	if key == selected or key == hovered or thing["kind"] == Model.KIND_SUN:
		return true
	if not has_room:
		return false
	var bright: bool = thing["magnitude"] < SKY_LABEL_MAGNITUDE
	if _lens.galactic > 0.5:
		return is_near or bright
	return bright and thing["kind"] == Model.KIND_STAR


func _behind_ball(point: Vector2) -> bool:
	for disc in _discs:
		if point.distance_to(disc["at"]) < disc["radius"]:
			return true
	return false


func _draw_players() -> void:
	var earth: Dictionary = model.things[Ephemeris.EARTH]
	var centre := _lens.place(model, Ephemeris.EARTH)
	var radius := float(earth["radius_m"]) * _lens.units_per_metre
	var pixels := radius * _lens.focal / maxf(_lens.depth(centre), Lens.CLIP_DEPTH)
	if pixels < PLAYERS_SHOWN_FROM:
		return
	var turn: Basis = earth["turn"]
	var eye := _lens.camera_place()
	for player in players:
		var surface: Vector3 = centre + turn * (player["direction"] as Vector3) * radius
		if (surface - centre).dot(eye - surface) <= 0.0:
			continue
		var at := _lens.project(surface)
		if _lens.on_screen(at):
			_draw_player(player, at, pixels >= PLAYER_NAMES_FROM)


func _draw_player(player: Dictionary, at: Vector2, named: bool) -> void:
	var color := YOU_COLOR if player["you"] else PLAYER_COLOR
	draw_circle(at, PLAYER_DOT + PLAYER_OUTLINE, OUTLINE_COLOR, true, -1.0, true)
	draw_circle(at, PLAYER_DOT, color, true, -1.0, true)
	if player["you"]:
		draw_arc(at, PLAYER_DOT + YOU_RING_GAP, 0.0, TAU, MARK_STEPS, color, YOU_RING_WIDTH, true)
	if player["you"] or named:
		_label(player["name"], at, PLAYER_DOT + PLAYER_NAME_CLEARANCE, 1.0)


func _draw_selection() -> void:
	if not model.things.has(selected) or not (_live(selected) or model.is_star(selected)):
		return
	var place := _lens.place(model, selected)
	var at := _lens.project(place)
	if not _lens.on_screen(at):
		return
	var ball := _ball_pixels(model.things[selected], place)
	if ball < SELECTION_LIMIT * size.y:
		var radius := maxf(ball, SELECTION_SMALLEST) + SELECTION_GAP
		draw_arc(at, radius, 0.0, TAU, SELECTION_STEPS, SELECT_COLOR, SELECTION_WIDTH, true)


func _draw_scale_bar() -> void:
	var metres_per_pixel := 2.0 * _lens.span / size.y
	var length := Units.round_length(SCALE_BAR_PIXELS * metres_per_pixel)
	var left := Vector2(Lens.MARGIN, size.y - Lens.MARGIN)
	var right := left + Vector2(length / metres_per_pixel, 0.0)
	var color := Color(_ink, SCALE_BAR_OPACITY)
	var tick := Vector2(0.0, -SCALE_BAR_TICK)
	draw_line(left, right, color, SCALE_BAR_WIDTH)
	draw_line(left, left + tick, color, SCALE_BAR_WIDTH)
	draw_line(right, right + tick, color, SCALE_BAR_WIDTH)
	var text := Units.distance(length)
	if not caption.is_empty():
		text += CAPTION_GAP + caption
	_write(text, left + Vector2(0.0, -SCALE_TEXT_LIFT), OUTLINE_COLOR, _ink)
