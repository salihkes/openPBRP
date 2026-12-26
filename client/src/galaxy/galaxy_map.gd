# The galactic map screen: one zoom from the globe, through the Solar System, to the stars.
extends Control

signal closed

const SpaceMath := preload("res://src/galaxy/space_math.gd")
const Ephemeris := preload("res://src/galaxy/ephemeris.gd")
const Model := preload("res://src/galaxy/map_model.gd")
const View := preload("res://src/galaxy/map_view.gd")
const Scene := preload("res://src/galaxy/map_scene.gd")
const Overlay := preload("res://src/galaxy/map_overlay.gd")
const Info := preload("res://src/galaxy/map_info.gd")
const Pointer := preload("res://src/galaxy/map_pointer.gd")
const Players := preload("res://src/galaxy/map_players.gd")

const GAME_PATH := "/root/Game"
const GLOBE_PATH := "res://content/%s/globe.jpg"
const DEFAULT_BODY := "earth"
const CLOSE_ACTIONS := ["toggle_map", "ui_cancel"]
const SIDE_WIDTH := 300.0
# The most of the screen the side panel may take, across or down.
const SIDE_SHARE := 0.42
const LIST_HEIGHT := 150.0
const REFRESH_SECONDS := 1.0
const COMPRESSION_STEP := 0.004
const BUTTON_ZOOM := 1.6
const SOLAR_SYSTEM_MARGIN := 1.15
const SYSTEM_MARGIN := 1.4
const CLOSE_UP := 4.0
const NEARBY_STARS_SPAN := 18.0 * SpaceMath.LIGHT_YEAR_M
const STAR_SPAN := 6.0 * SpaceMath.LIGHT_YEAR_M
const KEPLER_FIELD_SPAN := 3200.0 * SpaceMath.LIGHT_YEAR_M
const COMPRESSED_NOTE := "distances compressed, not to scale"
# The node the selected thing's figures are written in.
const INFO_NAME := "Info"

# Seconds since 1970 for the positions shown; the game clock unless replaced.
var clock_source := Callable()
# The chart wrapped on the globe; loaded from the map's pack on first open unless set before it.
var globe_chart: Texture2D
# Where the map looks: what it is centred on, how wide, and how the camera is turned.
var view := View.new()

var _model: Model
var _scene: Scene
var _overlay: Overlay
var _pointer: Pointer
var _viewport: SubViewport
var _frame: BoxContainer
var _side: Control
var _stage: Control
var _search: LineEdit
var _list: ItemList
var _info: Label
var _compress: CheckButton
var _selected := ""
var _you := Vector3.ZERO
var _dirty := true
var _compression := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()


# Shows the map over the globe above the player: a position from the planet's centre, in
# the planet's own frame. The screen goes on a CanvasLayer and only looks, never travels.
func open(player_direction: Vector3) -> void:
	_build()
	_you = player_direction.normalized()
	_model.update(_now(), 0.0)
	view.reset(_you)
	_select(Ephemeris.EARTH)
	_dirty = true
	show()


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func is_open() -> bool:
	return visible


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	for action: String in CLOSE_ACTIONS:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			close()
			return


func _process(delta: float) -> void:
	if not visible or _model == null:
		return
	var moving := view.step(delta)
	var compression := view.compression(_compress.button_pressed)
	var squeezed := absf(compression - _compression) > COMPRESSION_STEP
	var stale := absf(_now() - _model.clock) > REFRESH_SECONDS
	if not (moving or squeezed or stale or _dirty):
		return
	_dirty = false
	if squeezed or stale or _model.open_system != _open_system():
		_compression = compression
		_model.open_system = _open_system()
		_model.update(_now(), compression)
		_info.text = Info.describe(_model, _selected, _model.clock)
	_show_frame()


func _show_frame() -> void:
	var centre := view.centre()
	var scale := view.units_per_metre()
	var pose := view.pose()
	_scene.render(centre, view.anchor(), scale, pose)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_overlay.selected = _selected
	_overlay.players = Players.listed(get_node_or_null(GAME_PATH), _you)
	_overlay.caption = _caption()
	_overlay.show_frame(centre, scale, pose, view.span, view.galactic_weight())


func _now() -> float:
	if clock_source.is_valid():
		return clock_source.call()
	var game := get_node_or_null(GAME_PATH)
	if game != null and game.has_method("clock"):
		return game.clock()
	return Time.get_unix_time_from_system()


func _caption() -> String:
	var date := Time.get_datetime_string_from_unix_time(int(_model.clock), true) + " UTC"
	return "%s   %s" % [date, COMPRESSED_NOTE] if _compression > 0.5 else date


# The planetary system whose planets are live: the one the view is centred in.
func _open_system() -> String:
	return _model.things[view.focus]["system"]


func _build() -> void:
	if _model != null:
		return
	if not Ephemeris.is_loaded():
		Ephemeris.load_data()
	_model = Model.new()
	_model.build()
	view.setup(_model)
	_build_layout()
	_scene.setup(_model, _load_chart())
	_fill_list("")


func _load_chart() -> Texture2D:
	if globe_chart != null:
		return globe_chart
	var game := get_node_or_null(GAME_PATH)
	var body: String = game.body if game != null and game.body != "" else DEFAULT_BODY
	var path := GLOBE_PATH % body
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	if not FileAccess.file_exists(path):
		return null
	var image := Image.new()
	if image.load_jpg_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _build_layout() -> void:
	_frame = BoxContainer.new()
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_frame)
	_frame.add_child(_build_stage())
	_side = _build_side()
	_frame.add_child(_side)
	resized.connect(_arrange)
	_arrange()


# Side by side on a wide screen, stacked on a tall one.
func _arrange() -> void:
	var tall := size.y > size.x
	_frame.vertical = tall
	var across := 0.0 if tall else minf(SIDE_WIDTH, size.x * SIDE_SHARE)
	_side.custom_minimum_size = Vector2(across, size.y * SIDE_SHARE if tall else 0.0)
	_dirty = true


# The 3D picture with the flat layer over it; it takes the pointer.
func _build_stage() -> Control:
	_stage = Control.new()
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.clip_contents = true
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.add_child(holder)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	holder.add_child(_viewport)
	_scene = Scene.new()
	_viewport.add_child(_scene)
	_overlay = Overlay.new()
	_overlay.model = _model
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.add_child(_overlay)
	_stage.resized.connect(_mark_dirty)
	_build_pointer()
	return _stage


func _build_pointer() -> void:
	_pointer = Pointer.new()
	_pointer.turned.connect(_on_turned)
	_pointer.zoomed.connect(_on_zoomed)
	_pointer.tapped.connect(_on_tapped)
	_pointer.hovered.connect(_on_hovered)
	_stage.gui_input.connect(_pointer.handle)


# The controls, the finder and the figures, scrolling when the panel is short.
func _build_side() -> Control:
	var side := PanelContainer.new()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	_build_controls(column)
	_build_finder(column)
	_info = Label.new()
	_info.name = INFO_NAME
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_info)
	_add_button(column, "Centre view", _centre_on_selected)
	return side


func _build_controls(column: Container) -> void:
	var heading := HBoxContainer.new()
	column.add_child(heading)
	var title := Label.new()
	title.text = "Galactic map"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_add_button(heading, "Close", close)
	var scales := GridContainer.new()
	scales.columns = 2
	column.add_child(scales)
	_add_button(scales, "Earth", _go_to_earth)
	_add_button(scales, "Solar System", _go_to_solar_system)
	_add_button(scales, "Nearby stars", _go_to_span.bind(NEARBY_STARS_SPAN))
	_add_button(scales, "Kepler field", _go_to_span.bind(KEPLER_FIELD_SPAN))
	_add_button(scales, "Zoom in", _on_zoomed.bind(1.0 / BUTTON_ZOOM))
	_add_button(scales, "Zoom out", _on_zoomed.bind(BUTTON_ZOOM))
	_compress = CheckButton.new()
	_compress.text = "Compress Solar System distances"
	_compress.tooltip_text = "True distances leave the inner planets too close to tell apart."
	_compress.toggled.connect(func(_on: bool) -> void: _mark_dirty())
	column.add_child(_compress)


func _build_finder(column: Container) -> void:
	_search = LineEdit.new()
	_search.placeholder_text = "Find a planet, star or system"
	_search.text_changed.connect(_fill_list)
	column.add_child(_search)
	_list = ItemList.new()
	_list.custom_minimum_size.y = LIST_HEIGHT
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_on_list_selected)
	_list.item_activated.connect(func(_index: int) -> void: _centre_on_selected())
	column.add_child(_list)


func _add_button(parent: Container, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	if not parent is HBoxContainer:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)


func _fill_list(query: String) -> void:
	_list.clear()
	var wanted := query.strip_edges().to_lower()
	for key: String in _model.order:
		var thing: Dictionary = _model.things[key]
		var data: Dictionary = thing["data"]
		var words := "%s %s %s" % [thing["name"], data.get("designation", ""), data.get("id", "")]
		if not wanted.is_empty() and not words.to_lower().contains(wanted):
			continue
		var inset := "    " if thing["kind"] in [Model.KIND_EXOPLANET, Model.KIND_MOON] else ""
		var index := _list.add_item(inset + str(thing["name"]))
		_list.set_item_metadata(index, key)
		if key == _selected:
			_list.select(index)


func _select(key: String) -> void:
	if not _model.things.has(key):
		return
	_selected = key
	_info.text = Info.describe(_model, key, _model.clock)
	for index in _list.item_count:
		if _list.get_item_metadata(index) == key:
			_list.select(index)
			_list.ensure_current_is_visible()
	_dirty = true


# Flies the view to the selection at a span that suits what it is.
func _centre_on_selected() -> void:
	var thing: Dictionary = _model.things[_selected]
	match thing["kind"]:
		Model.KIND_SUN:
			_go_to_solar_system()
		Model.KIND_STAR:
			view.travel(_selected, STAR_SPAN)
		Model.KIND_SYSTEM:
			view.travel(_selected, SYSTEM_MARGIN * _model.extent(_selected))
		_:
			view.travel(_selected, CLOSE_UP * float(thing["radius_m"]))
	_dirty = true


func _go_to_earth() -> void:
	_select(Ephemeris.EARTH)
	view.travel(Ephemeris.EARTH, view.closest_span(Ephemeris.EARTH))


func _go_to_solar_system() -> void:
	_select(Model.SUN)
	view.travel(Model.SUN, SOLAR_SYSTEM_MARGIN * _model.sol_extent)


func _go_to_span(span: float) -> void:
	view.travel(Model.SUN, span)
	_dirty = true


func _mark_dirty() -> void:
	_dirty = true


func _on_turned(pixels: Vector2) -> void:
	view.turn(pixels, _stage.size.y)
	_dirty = true


func _on_zoomed(factor: float) -> void:
	view.zoom(factor)
	_dirty = true


func _on_tapped(point: Vector2, twice: bool) -> void:
	var key := _overlay.pick(point)
	if key.is_empty():
		return
	_select(key)
	if twice:
		_centre_on_selected()


func _on_hovered(point: Vector2) -> void:
	var key := _overlay.pick(point)
	if key == _overlay.hovered:
		return
	_overlay.hovered = key
	_dirty = true


func _on_list_selected(index: int) -> void:
	_select(_list.get_item_metadata(index))
