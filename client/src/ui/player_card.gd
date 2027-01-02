# The player card: a name, a portrait that turns, and for yourself the way into the inventory.
extends HBoxContainer

signal close_requested
signal moved

const Services := preload("res://src/core/services.gd")
const UiTheme := preload("res://src/ui/ui_theme.gd")
const FontCoverage := preload("res://src/ui/font_coverage.gd")
const Looks := preload("res://src/ui/looks.gd")
const Catalog := preload("res://src/character/catalog.gd")
const Portrait := preload("res://src/ui/portrait.gd")
const Inventory := preload("res://src/ui/inventory.gd")
const HANDLE := preload("res://assets/ui/chrome/player_handle.svg")
const FACE_SIZE := Vector2(356, 550)
const FACE_SHORTEST := 302.0
const HANDLE_SHOWING := 24.0
const STAGE_SHORTEST := 100.0
const SEPARATION := 6
const OPEN_INVENTORY := "Inventory  ›"
const CLOSE_INVENTORY := "‹  Close inventory"

var dragging := false

var _id := 0
var _narrow := false
var _grip := Vector2.ZERO
var _face: Control
var _name: Label
var _portrait: TextureRect
var _summary: Label
var _inventory_button: Button
var _inventory: PanelContainer


func _init(painter: Node) -> void:
	add_theme_constant_override("separation", SEPARATION)
	_build_face()
	_inventory = Inventory.new(painter)
	_inventory.name = "Inventory"
	_inventory.size_flags_vertical = SIZE_SHRINK_CENTER
	_inventory.close_requested.connect(toggle_inventory)
	_inventory.hide()
	add_child(_inventory)
	minimum_size_changed.connect(reset_size)


func _ready() -> void:
	var game := Services.game()
	game.look_changed.connect(func(id: int, _look: Dictionary): _refresh_if_shown(id))
	game.player_left.connect(_refresh_if_shown)


func _input(event: InputEvent) -> void:
	if not dragging:
		return
	if event is InputEventMouseButton and not event.pressed:
		dragging = false
	elif event is InputEventMouseMotion:
		global_position = event.global_position - _grip
		moved.emit()
		get_viewport().set_input_as_handled()


func show_player(id: int) -> void:
	_id = id
	_inventory.hide()
	_portrait.face_front()
	refresh()
	show()


func refresh() -> void:
	var game := Services.game()
	var player: Variant = game.players.get(_id)
	_inventory_button.visible = player != null and _id == game.me.get("id")
	if not player is Dictionary:
		_name.text = "PLAYER LEFT"
		_summary.text = "This player is no longer here."
		_inventory.hide()
	else:
		_show(str(player.get("name", "")), Looks.clean(player.get("look")))
	_arrange()


func toggle_inventory() -> void:
	_inventory.visible = not _inventory.visible
	_arrange()
	moved.emit()


# Takes its full size, or as much of the room as there is.
func fit(room: Vector2) -> void:
	_narrow = room.x < FACE_SIZE.x + SEPARATION + Inventory.SIZE.x
	_face.custom_minimum_size = Vector2(minf(FACE_SIZE.x, room.x),
			clampf(room.y, FACE_SHORTEST, FACE_SIZE.y))
	_inventory.fit(room)
	_arrange()


func _show(player_name: String, look: Dictionary) -> void:
	_name.text = player_name
	FontCoverage.cover(player_name)
	var flag: String = look["flag"]
	var parts := [Catalog.morph(flag).get("label", flag.capitalize()),
			Looks.label(Catalog.moods(), look["mood"]),
			Looks.label(Catalog.shapes(), look["shape"])]
	_summary.text = "  •  ".join(parts.filter(func(part): return part != ""))
	_portrait.show_look(look)
	if _inventory_button.visible:
		_inventory.show_look(look)


# A narrow screen has room for the card or the inventory, not both.
func _arrange() -> void:
	_face.visible = not (_narrow and _inventory.visible)
	_inventory_button.text = CLOSE_INVENTORY if _inventory.visible else OPEN_INVENTORY
	reset_size()


func _refresh_if_shown(id: int) -> void:
	if visible and id == _id:
		refresh()


func _build_face() -> void:
	_face = Control.new()
	_face.name = "Face"
	_face.custom_minimum_size = FACE_SIZE
	_face.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(_face)
	var handle := TextureRect.new()
	handle.texture = HANDLE
	_face.add_child(handle)
	handle.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	_grab_by(handle)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "CardPanel"
	_face.add_child(frame)
	frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	frame.offset_top = HANDLE_SHOWING
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UiTheme.GAP)
	frame.add_child(column)
	column.add_child(_header())
	column.add_child(_stage())
	_summary = UiTheme.heading("", UiTheme.CAPTION_SIZE, "")
	_summary.name = "Summary"
	_summary.clip_text = true
	_summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_summary)
	_inventory_button = UiTheme.button(OPEN_INVENTORY, toggle_inventory)
	_inventory_button.name = "InventoryButton"
	column.add_child(_inventory_button)


func _header() -> Control:
	var header := HBoxContainer.new()
	_name = UiTheme.heading("", UiTheme.CARD_TITLE_SIZE)
	_name.name = "PlayerName"
	_name.size_flags_horizontal = SIZE_EXPAND_FILL
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(_name)
	_grab_by(_name)
	var close := UiTheme.round_button("close", "Close player card", close_requested.emit)
	close.name = "Close"
	header.add_child(close)
	return header


func _stage() -> Control:
	var stage := PanelContainer.new()
	stage.theme_type_variation = "StagePanel"
	stage.custom_minimum_size.y = STAGE_SHORTEST
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	_portrait = Portrait.new()
	_portrait.name = "Portrait"
	_portrait.tooltip_text = "Drag to turn the countryball"
	stage.add_child(_portrait)
	return stage


func _grab_by(control: Control) -> void:
	control.mouse_filter = MOUSE_FILTER_STOP
	control.mouse_default_cursor_shape = CURSOR_DRAG
	control.gui_input.connect(_on_grip_input)


func _on_grip_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		dragging = true
		_grip = event.global_position - global_position
		accept_event()
