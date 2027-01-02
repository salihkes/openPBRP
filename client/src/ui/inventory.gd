# The fold-out inventory: items, flags and shapes to wear, six tiles to a page.
extends PanelContainer

signal close_requested

const Services := preload("res://src/core/services.gd")
const UiTheme := preload("res://src/ui/ui_theme.gd")
const FontCoverage := preload("res://src/ui/font_coverage.gd")
const Looks := preload("res://src/ui/looks.gd")
const Catalog := preload("res://src/character/catalog.gd")
const Flags := preload("res://src/character/flags.gd")
const SIZE := Vector2(410, 496)
const PAGE_SIZE := 6
const COLUMNS := 3
const TILE := Vector2(100, 122)
const SEPARATION := 8
const GRID_HEIGHT := TILE.y * 2.0 + SEPARATION
const SHORTEST_GRID := 60.0
const TABS := [["items", "Items"], ["flags", "Flags"], ["shapes", "Shapes"]]
const ALL_ITEMS := ""
const WORN_ITEMS := "worn"
const FILTERS := {
	ALL_ITEMS: "All items", WORN_ITEMS: "Equipped", "head": "Hats", "face": "Face",
	"neck": "Neck", "chest": "Clothing", "outerwear": "Outerwear", "decoration": "Awards",
}
const STATUS_HEIGHT := 36.0
const SEARCH_WIDTH := 142.0
const TILE_PADDING := 5
const TOO_MANY := "You can wear %d things at most. Take one off first."
const NOTHING := "There is nothing here yet."
const NOTHING_WORN := "You have no items equipped."
const LOADING_FLAGS := "Loading the flags…"
const NO_MORPHS := "No matching morphs."
const MORPH_HINT := "Choose a morph to wear it."
const NO_FLAGS := "Can't load the flags. Choose Flags to try again."
const HINTS := {
	"items": "Choose to wear; choose again to take off.",
	"flags": "Choose a flag to wear it.",
	"shapes": "Choose a shape to take it.",
}

var _tab := "items"
var _page := 0
var _flags := []
var _flags_ready := false
var _flags_loading := false
var _look := {}
var _painter: Node
var _tabs := {}
var _grid: GridContainer
var _grid_scroll: ScrollContainer
var _page_label: Label
var _search := LineEdit.new()
# Whether this server offers drawn balls to choose from rather than flags.
var _has_morphs: bool = Services.packs().catalog().has("morphs")
var _filter := OptionButton.new()
var _filter_key := ALL_ITEMS
var _previous: BaseButton
var _next: BaseButton
var _status: Label
var _pictures := {}


func _init(painter: Node) -> void:
	theme_type_variation = "InventoryPanel"
	mouse_filter = MOUSE_FILTER_STOP
	if _has_morphs:
		_tab = "flags"
	_painter = painter
	_painter.painted.connect(_on_painted)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UiTheme.GAP)
	add_child(column)
	column.add_child(_header())
	column.add_child(_tab_row())
	column.add_child(_tiles())
	column.add_child(_pagination())
	_status = UiTheme.centered("", UiTheme.CAPTION_SIZE, "InkLabel")
	_status.name = "Status"
	_status.custom_minimum_size.y = STATUS_HEIGHT
	_status.size.x = SIZE.x
	column.add_child(_status)


# Shows what there is to wear around this look, marking what is worn.
func show_look(look: Dictionary) -> void:
	_look = look
	_rebuild()


func select_tab(tab: String) -> void:
	_tab = tab
	_page = 0
	_rebuild()


func fit(room: Vector2) -> void:
	var spare := room.y - (SIZE.y - GRID_HEIGHT)
	_grid_scroll.custom_minimum_size.y = clampf(spare, SHORTEST_GRID, GRID_HEIGHT)
	custom_minimum_size.x = minf(SIZE.x, room.x)
	reset_size()


func _header() -> Control:
	var header := HBoxContainer.new()
	var balance := Control.new()
	balance.custom_minimum_size.x = UiTheme.TOUCH
	header.add_child(balance)
	var title := UiTheme.heading("YOUR INVENTORY", UiTheme.CARD_TITLE_SIZE, "InkHeading")
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.clip_text = true
	header.add_child(title)
	var close := UiTheme.round_button("close", "Close inventory", close_requested.emit)
	close.name = "Close"
	header.add_child(close)
	return header


func _tab_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for pair in TABS:
		if _has_morphs and pair[0] == "items" and Catalog.items().is_empty():
			continue
		var title: String = "Morphs" if _has_morphs and pair[0] == "flags" else pair[1]
		var tab := UiTheme.button(title, select_tab.bind(pair[0]), UiTheme.TOUCH)
		tab.name = pair[1]
		tab.theme_type_variation = "TabButton"
		tab.toggle_mode = true
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(tab)
		_tabs[pair[0]] = tab
	return row


func _tiles() -> Control:
	_grid_scroll = ScrollContainer.new()
	_grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_grid_scroll.custom_minimum_size.y = GRID_HEIGHT
	_grid = GridContainer.new()
	_grid.name = "Tiles"
	_grid.columns = COLUMNS
	_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", SEPARATION)
	_grid.add_theme_constant_override("v_separation", SEPARATION)
	_grid_scroll.add_child(_grid)
	return _grid_scroll


func _pagination() -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_filter.name = "Filter"
	_filter.theme_type_variation = "TabButton"
	_filter.add_theme_constant_override("arrow_margin", 12)
	_filter.custom_minimum_size.y = UiTheme.TOUCH
	_filter.tooltip_text = "Filter items"
	for label: String in FILTERS.values():
		_filter.add_item(label)
	_filter.item_selected.connect(_filter_items)
	row.add_child(_filter)
	_search.placeholder_text = "Find a morph"
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(SEARCH_WIDTH, UiTheme.TOUCH)
	_search.text_changed.connect(_search_flags.unbind(1))
	row.add_child(_search)
	_previous = UiTheme.round_button("up", "Previous page", _turn_page.bind(-1))
	_previous.name = "Previous"
	row.add_child(_previous)
	_page_label = UiTheme.label("", UiTheme.BODY_SIZE, "InkLabel")
	row.add_child(_page_label)
	_next = UiTheme.round_button("down", "Next page", _turn_page.bind(1))
	_next.name = "Next"
	row.add_child(_next)
	return row


func _search_flags() -> void:
	_page = 0
	_rebuild()


func _filter_items(index: int) -> void:
	_filter_key = FILTERS.keys()[index]
	_page = 0
	_rebuild()


func _matches(id: String, item: Dictionary) -> bool:
	if _tab != "items" or _filter_key == ALL_ITEMS:
		return true
	if _filter_key == WORN_ITEMS:
		return _worn(id)
	return item.get("slot", "") == _filter_key


func _is_sought(flag: Array) -> bool:
	var query := _search.text.strip_edges().to_lower()
	return query == "" or query in flag[0] or query in flag[1].to_lower()


# Every choice on the current tab, as [id, label] pairs.
func _choices() -> Array:
	if _tab == "flags":
		return _flags.filter(_is_sought)
	var entries := Catalog.shapes() if _tab == "shapes" else Catalog.items()
	var choices := []
	for id: String in entries:
		if _matches(id, entries[id]):
			choices.append([id, Looks.label(entries, id)])
	return choices


func _page_count(choices: int) -> int:
	return maxi(1, ceili(choices / float(PAGE_SIZE)))


func _turn_page(direction: int) -> void:
	_page = clampi(_page + direction, 0, _page_count(_choices().size()) - 1)
	_rebuild()


func _rebuild() -> void:
	for tile in _grid.get_children():
		tile.free()
	_pictures.clear()
	for tab in _tabs:
		_tabs[tab].set_pressed_no_signal(tab == _tab)
	_filter.visible = _tab == "items"
	_search.visible = _tab == "flags" and _has_morphs
	var choices := _choices()
	var pages := _page_count(choices.size())
	_page = mini(_page, pages - 1)
	_page_label.text = "%d / %d" % [_page + 1, pages]
	_previous.disabled = _page == 0
	_next.disabled = _page >= pages - 1
	for choice in choices.slice(_page * PAGE_SIZE, (_page + 1) * PAGE_SIZE):
		_grid.add_child(_tile(choice[0], choice[1]))
	_status.text = _status_text(choices.is_empty())
	if _tab == "flags" and not _flags_ready and not _flags_loading:
		_fetch_flags()


func _status_text(empty: bool) -> String:
	if empty and _tab == "items" and _filter_key == WORN_ITEMS:
		return NOTHING_WORN
	if _tab == "flags" and _flags_loading:
		return LOADING_FLAGS
	if _tab == "flags" and _has_morphs:
		return NO_MORPHS if empty else MORPH_HINT
	return NOTHING if empty else HINTS[_tab]


# An empty list is how the flag list reports that the server could not be asked.
func _fetch_flags() -> void:
	_flags_loading = true
	_status.text = LOADING_FLAGS
	var listed: Array = await Flags.list()
	_flags_loading = false
	if listed.is_empty():
		_status.text = NO_FLAGS
		return
	_flags_ready = true
	_flags = _in_catalog_order(listed)
	if _tab == "flags":
		_rebuild()


# Rows of [id, label]: the morphs as the catalog orders them, then the flags it does not list.
func _in_catalog_order(listed: Array) -> Array:
	var labels := {}
	for flag: Dictionary in listed:
		labels[flag["id"]] = flag["label"]
	var ids := Catalog.morph_ids().filter(func(id: String): return labels.has(id))
	ids.append_array(labels.keys().filter(func(id: String): return Catalog.morph(id).is_empty()))
	return ids.map(func(id: String): return [id, labels[id]])


func _worn(id: String) -> bool:
	match _tab:
		"flags":
			return _look["flag"] == id
		"shapes":
			return _look["shape"] == id
	return _look["items"].has(id)


# How the countryball would look with this choice, for the tile's picture.
func _preview(id: String) -> Dictionary:
	match _tab:
		"flags":
			return Looks.changed(Looks.changed(_look, "flag", id), "items", [])
		"shapes":
			return Looks.changed(Looks.changed(_look, "shape", id), "items", [])
	return Looks.changed(_look, "items", [id])


# What the player would wear after choosing this.
func _chosen(id: String) -> Dictionary:
	match _tab:
		"flags":
			return Looks.changed(_look, "flag", id)
		"shapes":
			return Looks.changed(_look, "shape", id)
	return Looks.with_item_toggled(_look, id)


func _tile(id: String, caption_text: String) -> Button:
	var tile := UiTheme.button("", _use.bind(id), TILE.y)
	tile.name = id
	tile.theme_type_variation = "WornTile" if _worn(id) else "TileButton"
	tile.custom_minimum_size.x = TILE.x
	tile.size_flags_horizontal = SIZE_EXPAND_FILL
	tile.tooltip_text = caption_text
	FontCoverage.cover(caption_text)
	var content := VBoxContainer.new()
	content.mouse_filter = MOUSE_FILTER_IGNORE
	tile.add_child(content)
	content.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, TILE_PADDING)
	content.add_child(_picture(_preview(id)))
	var caption := UiTheme.heading(caption_text, UiTheme.SMALL_SIZE, "InkLabel")
	if _tab == "items":
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.max_lines_visible = 2
	else:
		caption.clip_text = true
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	content.add_child(caption)
	return tile


func _picture(look: Dictionary) -> TextureRect:
	var picture := UiTheme.picture_frame(Vector2.ZERO)
	picture.size_flags_vertical = SIZE_EXPAND_FILL
	picture.texture = _painter.picture(look)
	_pictures[_painter.key_of(look)] = picture
	return picture


func _on_painted(key: String, picture: Texture2D) -> void:
	if _pictures.has(key):
		_pictures[key].texture = picture


func _use(id: String) -> void:
	var look := _chosen(id)
	if look["items"].size() > Catalog.MAX_ITEMS:
		_status.text = TOO_MANY % Catalog.MAX_ITEMS
		return
	_status.text = "Updating your look…"
	Services.game().wear(look)
