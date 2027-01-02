# The first screen: the servers this site offers, how full each is, and a way to other sites.
extends Control

signal chosen(server: Dictionary)

const UiTheme := preload("res://src/ui/ui_theme.gd")
const Account := preload("res://src/ui/account.gd")
const ServerRow := preload("res://src/ui/server_row.gd")
const PopulationBars := preload("res://src/ui/population_bars.gd")
const AddressWindow := preload("res://src/ui/address_window.gd")
const LIST := "/api/servers"
const REFRESH_SECONDS := 20.0
const LIST_WIDTH := 460.0
const MARGIN := 18.0
const SEEKING := "Looking for servers…"
const OPENING := "Opening %s…"
const NOTE_SIZE := Vector2(132, 104)
const NOTE_TILT := deg_to_rad(-7.0)
const LEGEND_ICON := Vector2(20, 20)
const LEGEND_BAR := Vector2(9, 18)

# The path and title of a server to choose as soon as the list has it, for a player who chose
# it before the engine was started again; empty to let the player choose.
var awaited := {}

var _scroll: ScrollContainer
var _rows: VBoxContainer
var _status: Label
var _retry: Button
var _note: Button
var _note_room: Control
var _other: AddressWindow


func _ready() -> void:
	UiTheme.adopt(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(UiTheme.backdrop())
	var page := VBoxContainer.new()
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, int(MARGIN))
	page.add_theme_constant_override("separation", UiTheme.GAP)
	add_child(page)
	page.add_child(_middle())
	_note_room = Control.new()
	page.add_child(_note_room)
	page.add_child(_legend())
	_add_note()
	_other = AddressWindow.new()
	_other.hide()
	add_child(_other)
	_rows.minimum_size_changed.connect(_layout)
	resized.connect(_layout)
	_layout()
	_keep_up_to_date()
	arrive()


# Asks for the list. A site with a single server has nothing to choose, so it is chosen at once,
# and so is the server already chosen before the engine was started again.
func arrive() -> void:
	_say(SEEKING if awaited.is_empty() else OPENING % awaited["title"])
	_rows.visible = awaited.is_empty()
	if not await _refresh():
		return
	var already := _awaited_server()
	awaited = {}
	_rows.show()
	if Net.servers.size() == 1:
		chosen.emit(Net.servers[0])
	elif not already.is_empty():
		chosen.emit(already)


# Shows that this server is being opened, in place of the list, while the engine starts again.
func open(server: Dictionary) -> void:
	_rows.hide()
	_say(OPENING % server["title"])


func _awaited_server() -> Dictionary:
	for server: Dictionary in Net.servers:
		if server["path"] == awaited.get("path"):
			return server
	return {}


func _refresh() -> bool:
	var reply: Dictionary = await Net.api(LIST)
	var listed: Variant = reply["data"].get("servers")
	if reply["code"] != Account.OK or not listed is Array or listed.is_empty():
		_say(Account.failure(reply, ""), true)
		return false
	Net.servers = listed
	_status.hide()
	_retry.hide()
	_show_rows()
	return true


func _keep_up_to_date() -> void:
	var timer := Timer.new()
	timer.wait_time = REFRESH_SECONDS
	timer.autostart = true
	timer.timeout.connect(_refresh)
	add_child(timer)


func _show_rows() -> void:
	while _rows.get_child_count() > Net.servers.size():
		_rows.get_child(-1).free()
	for index in Net.servers.size():
		if index == _rows.get_child_count():
			var row := ServerRow.new()
			row.chosen.connect(chosen.emit)
			_rows.add_child(row)
		_rows.get_child(index).show_server(Net.servers[index])


func _say(text: String, can_retry := false) -> void:
	_status.text = text
	_status.show()
	_retry.visible = can_retry


func _middle() -> Control:
	var center := CenterContainer.new()
	center.size_flags_vertical = SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)
	column.add_child(UiTheme.heading("CHOOSE A SERVER", 32))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", UiTheme.GAP)
	_scroll.add_child(_rows)
	_status = UiTheme.centered("", UiTheme.BODY_SIZE, "StatusLabel")
	_status.name = "Status"
	column.add_child(_status)
	_retry = UiTheme.button("Try again", arrive)
	_retry.name = "Retry"
	_retry.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(_retry)
	return center


func _add_note() -> void:
	_note = UiTheme.button("MORE\nSERVERS\nclick here", _open_other)
	_note.name = "MoreServers"
	_note.theme_type_variation = "StickyNote"
	_note.size = NOTE_SIZE
	_note.pivot_offset = NOTE_SIZE * 0.5
	_note.rotation = NOTE_TILT
	add_child(_note)


func _open_other() -> void:
	_other.open(size)


func _legend() -> Control:
	var legend := HFlowContainer.new()
	legend.alignment = FlowContainer.ALIGNMENT_CENTER
	legend.add_theme_constant_override("h_separation", 34)
	legend.add_child(_meaning(UiTheme.icon("server_lively", LEGEND_ICON), "Someone is there"))
	legend.add_child(_meaning(PopulationBars.bar(LEGEND_BAR, true), "Players online"))
	legend.add_child(_meaning(UiTheme.icon("hammer", LEGEND_ICON), "Has building"))
	return legend


func _meaning(sign: Control, text: String) -> Control:
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 8)
	sign.size_flags_vertical = SIZE_SHRINK_CENTER
	pair.add_child(sign)
	pair.add_child(UiTheme.label(text, UiTheme.CAPTION_SIZE))
	return pair


# The note sits in the corner where there is room beside the list, and under the list elsewhere.
func _layout() -> void:
	var beside := (size.x - LIST_WIDTH) * 0.5 > NOTE_SIZE.x + MARGIN * 2.0
	_note_room.custom_minimum_size.y = 0.0 if beside else NOTE_SIZE.y
	var wanted := Vector2(LIST_WIDTH, _rows.get_combined_minimum_size().y)
	var taken := 0.0 if beside else NOTE_SIZE.y
	var room := Vector2(size.x - MARGIN * 2.0, maxf(size.y * 0.58 - taken, UiTheme.TOUCH))
	_scroll.custom_minimum_size = wanted.min(room)
	_place_note.call_deferred(beside)


func _place_note(beside: bool) -> void:
	var under := _note_room.position + Vector2((size.x - NOTE_SIZE.x) * 0.5, 0.0)
	var corner := size - NOTE_SIZE - Vector2(MARGIN * 2.0, MARGIN * 4.0)
	_note.position = corner if beside else under
