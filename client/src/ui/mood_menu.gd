# The "PICK A MOOD" popover: one countryball face for every mood in the catalog.
extends PanelContainer

signal mood_chosen(mood: String)

const UiTheme := preload("res://src/ui/ui_theme.gd")
const Looks := preload("res://src/ui/looks.gd")
const Catalog := preload("res://src/character/catalog.gd")
const TILE := Vector2(128, 110)
const FACE := Vector2(78, 76)
const TALL_COLUMNS := 2
const WIDE_COLUMNS := 4
const SEPARATION := 8
# The frame, the heading and the gaps around the tiles.
const FRAME_HEIGHT := 86.0
const NAME_SIZE := 15

var _tiles: GridContainer
var _painter: Node
var _painted := {}


func _init(painter: Node) -> void:
	_painter = painter
	_painter.painted.connect(_on_painted)
	mouse_filter = MOUSE_FILTER_STOP
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UiTheme.GAP)
	add_child(column)
	column.add_child(UiTheme.heading("PICK A MOOD", UiTheme.CARD_TITLE_SIZE))
	_tiles = GridContainer.new()
	_tiles.name = "Tiles"
	_tiles.add_theme_constant_override("h_separation", SEPARATION)
	_tiles.add_theme_constant_override("v_separation", SEPARATION)
	column.add_child(_tiles)


# Shows the catalog's moods with the look's own marked; a low room gets one wide row.
func open(look: Dictionary, room: Vector2) -> void:
	for tile in _tiles.get_children():
		tile.free()
	_painted.clear()
	var moods := Catalog.moods()
	_tiles.columns = TALL_COLUMNS
	if room.y < _height(ceili(moods.size() / float(TALL_COLUMNS))):
		_tiles.columns = WIDE_COLUMNS
	for mood in moods:
		_tiles.add_child(_tile(mood, look))
	show()
	reset_size()


func _height(rows: int) -> float:
	return FRAME_HEIGHT + rows * (TILE.y + SEPARATION)


func _tile(mood: String, look: Dictionary) -> Button:
	var tile := Button.new()
	tile.name = mood
	tile.theme_type_variation = "ListButton"
	tile.custom_minimum_size = TILE
	tile.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	tile.toggle_mode = true
	tile.button_pressed = mood == look["mood"]
	tile.pressed.connect(mood_chosen.emit.bind(mood))
	var content := VBoxContainer.new()
	content.mouse_filter = MOUSE_FILTER_IGNORE
	tile.add_child(content)
	content.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	content.offset_top = 6
	content.add_child(_face(mood, look))
	var caption := UiTheme.heading(Looks.label(Catalog.moods(), mood), NAME_SIZE, "")
	content.add_child(caption)
	return tile


# The drawn face for the mood, or a picture of the player's own countryball when none is drawn.
func _face(mood: String, look: Dictionary) -> TextureRect:
	if UiTheme.has_portrait(mood):
		return UiTheme.illustration(mood, FACE)
	var worn := Looks.changed(Looks.changed(look, "mood", mood), "items", [])
	var face := UiTheme.picture_frame(FACE)
	face.texture = _painter.picture(worn)
	_painted[_painter.key_of(worn)] = face
	return face


func _on_painted(key: String, picture: Texture2D) -> void:
	if _painted.has(key):
		_painted[key].texture = picture
