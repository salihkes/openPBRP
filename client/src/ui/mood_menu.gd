# The "PICK A MOOD" popover: one countryball face for every mood in the catalog.
extends "res://src/ui/window.gd"

signal mood_chosen(mood: String)

const Looks := preload("res://src/ui/looks.gd")
const Catalog := preload("res://src/character/catalog.gd")
const TILE := Vector2(128, 110)
const FACE := Vector2(78, 76)
const TALL_COLUMNS := 2
const WIDE_COLUMNS := 4
const TILE_GAP := 8
const MAX_ROWS := 4
const NAME_SIZE := 15

var _tiles := GridContainer.new()
var _selected: Button
var _painter: Node
var _pending := {}
var _painted := {}


func _init(painter: Node) -> void:
	super("PICK A MOOD", 0.0, UiTheme.CARD_TITLE_SIZE)
	close_requested.connect(hide)
	_painter = painter
	_painter.painted.connect(_on_painted)
	mouse_filter = MOUSE_FILTER_STOP
	# Following a tap would cancel a swipe that starts on a tile.
	scroll.follow_focus = not DisplayServer.is_touchscreen_available()
	scroll.get_v_scroll_bar().value_changed.connect(_paint_visible.unbind(1), CONNECT_DEFERRED)
	scroll.resized.connect(_reveal_selected, CONNECT_DEFERRED)
	_tiles.name = "Tiles"
	_tiles.add_theme_constant_override("h_separation", TILE_GAP)
	_tiles.add_theme_constant_override("v_separation", TILE_GAP)
	body.add_child(_tiles)


func open(look: Dictionary, room: Vector2) -> void:
	for tile in _tiles.get_children():
		tile.free()
	_pending.clear()
	_painted.clear()
	_selected = null
	# Keep the player's flag and shape, leaving the eyes clear of worn items.
	var preview := Looks.changed(look, "items", [])
	for mood in Catalog.moods():
		var tile := _tile(mood, preview)
		_tiles.add_child(tile)
		if tile.button_pressed:
			_selected = tile
	show()
	fit(room)
	# An updated look can arrive before the new buttons have their grid positions.
	await _tiles.sort_children
	_reveal_selected.call_deferred()


func _reveal_selected() -> void:
	if _selected != null:
		scroll.ensure_control_visible(_selected)
	_paint_visible.call_deferred()


func fit(room: Vector2) -> void:
	if not visible:
		return
	var frame := get_theme_stylebox("panel").get_minimum_size()
	var bar := scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var across := floori((room.x - frame.x - bar + TILE_GAP) / (TILE.x + TILE_GAP))
	var heading := frame.y + UiTheme.TOUCH + SEPARATION
	var rows := floori((room.y - heading + TILE_GAP) / (TILE.y + TILE_GAP))
	var compact := _tiles.get_child_count() <= TALL_COLUMNS * mini(rows, MAX_ROWS)
	_tiles.columns = clampi(across, 1, TALL_COLUMNS if compact else WIDE_COLUMNS)
	width = frame.x + _tiles.get_combined_minimum_size().x + bar
	var tallest := heading + MAX_ROWS * (TILE.y + TILE_GAP) - TILE_GAP
	super(Vector2(room.x, minf(room.y, tallest)))


func _tile(mood: String, look: Dictionary) -> Button:
	var tile := Button.new()
	tile.name = mood
	tile.theme_type_variation = "ListButton"
	tile.custom_minimum_size = TILE
	tile.size_flags_horizontal = SIZE_EXPAND_FILL
	tile.mouse_filter = MOUSE_FILTER_PASS
	tile.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	tile.tooltip_text = Looks.label(Catalog.moods(), mood)
	tile.toggle_mode = true
	tile.button_pressed = mood == look["mood"]
	tile.pressed.connect(mood_chosen.emit.bind(mood))
	var content := VBoxContainer.new()
	content.mouse_filter = MOUSE_FILTER_IGNORE
	tile.add_child(content)
	content.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	content.offset_top = 6
	var face := UiTheme.picture_frame(FACE)
	_pending[face] = Looks.changed(look, "mood", mood)
	content.add_child(face)
	var caption := UiTheme.heading(tile.tooltip_text, NAME_SIZE, "")
	caption.clip_text = true
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	content.add_child(caption)
	return tile


# The painter handles one portrait per frame. Give the visible rows first use of it.
func _paint_visible() -> void:
	if not is_visible_in_tree():
		return
	var area := scroll.get_global_rect()
	for face: TextureRect in _pending.keys():
		if not area.intersects(face.get_global_rect()):
			continue
		var worn: Dictionary = _pending[face]
		_pending.erase(face)
		face.texture = _painter.picture(worn)
		_painted[_painter.key_of(worn)] = face


func _on_painted(key: String, picture: Texture2D) -> void:
	if _painted.has(key):
		_painted[key].texture = picture
