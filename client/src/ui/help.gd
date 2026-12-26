# The "HOW TO PLAY" window: a welcome and the keys.
extends "res://src/ui/window.gd"

signal settings_requested

const WIDTH := 704.0
const KEYS := [
	["W A S D", "Move"],
	["SHIFT / SPACE", "Run / jump"],
	["CTRL", "Dive"],
	["ENTER", "Chat"],
	["TAB", "Players"],
	["M", "Galactic map"],
	["V", "First person"],
]
const KEY_WIDTH := 135.0
const FACE := Vector2(210, 188)
const ACTION_SIZE := Vector2(180, 50)
const SOURCE_KEY := "source"
const SOURCE_TIP := "This game is free software under the GNU AGPL. This opens its source."

# What opens the source's address; a test puts its own here so that no browser opens.
var open_address := OS.shell_open

var _columns: BoxContainer
var _source: Button
var _address := ""


func _init() -> void:
	super("HOW TO PLAY", WIDTH)
	body.add_theme_constant_override("separation", 16)
	_columns = BoxContainer.new()
	_columns.add_theme_constant_override("separation", 20)
	body.add_child(_columns)
	_columns.add_child(_welcome())
	_columns.add_child(_keys())
	body.add_child(_actions())


func fit(room: Vector2) -> void:
	_columns.vertical = room.x < WIDTH
	super(room)


# Offers the game's source at this address, or hides the button when there is none.
func show_source(address: String) -> void:
	_address = address
	_source.visible = address != ""


func _welcome() -> Control:
	var welcome := VBoxContainer.new()
	welcome.alignment = BoxContainer.ALIGNMENT_CENTER
	welcome.add_child(UiTheme.illustration("happy", FACE))
	welcome.add_child(UiTheme.heading(str(Identity.value("short_title")), 23))
	welcome.add_child(UiTheme.heading("A little world for\nyour countryball.", 17, ""))
	return welcome


func _keys() -> Control:
	var keys := VBoxContainer.new()
	keys.size_flags_horizontal = SIZE_EXPAND_FILL
	keys.alignment = BoxContainer.ALIGNMENT_CENTER
	keys.add_theme_constant_override("separation", 7)
	for pair in KEYS:
		var panel := PanelContainer.new()
		panel.theme_type_variation = "RowPanel"
		keys.add_child(panel)
		var row := HBoxContainer.new()
		panel.add_child(row)
		var key := UiTheme.label(pair[0], UiTheme.SMALL_SIZE, "KeyLabel")
		key.custom_minimum_size.x = KEY_WIDTH
		row.add_child(key)
		row.add_child(UiTheme.label(pair[1], 16))
	return keys


func _actions() -> Control:
	var actions := HFlowContainer.new()
	actions.alignment = FlowContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("h_separation", 18)
	actions.add_child(_action("Settings", "Settings", settings_requested.emit))
	_source = _action("Source", "Source", _open_source)
	_source.tooltip_text = SOURCE_TIP
	actions.add_child(_source)
	actions.add_child(_action("Play", "Let's play!", close_requested.emit))
	show_source(Identity.optional(SOURCE_KEY))
	return actions


func _open_source() -> void:
	open_address.call(_address)
func _action(node_name: String, text: String, action: Callable) -> Button:
	var button := UiTheme.button(text, action, ACTION_SIZE.y)
	button.name = node_name
	button.custom_minimum_size.x = ACTION_SIZE.x
	return button
