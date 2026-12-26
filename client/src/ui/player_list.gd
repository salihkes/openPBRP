# The player list window: how many are here and everyone by name; a name opens that card.
extends "res://src/ui/window.gd"

signal player_chosen(id: int)

const FontCoverage := preload("res://src/ui/font_coverage.gd")
const WIDTH := 300.0
const TALLEST := 330.0
const ROW_SEPARATION := 6

var _count: Label
var _names: VBoxContainer


func _init() -> void:
	super("PLAYERS", WIDTH, 21)
	body.add_theme_constant_override("separation", UiTheme.GAP)
	_count = UiTheme.heading("", UiTheme.SMALL_SIZE, "HintLabel")
	_count.name = "Count"
	body.add_child(_count)
	_names = VBoxContainer.new()
	_names.name = "Names"
	_names.add_theme_constant_override("separation", ROW_SEPARATION)
	body.add_child(_names)


# Lists the players, sorted by name; players maps id to the server's player record.
func set_players(players: Dictionary) -> void:
	for row in _names.get_children():
		row.free()
	var ids := players.keys()
	ids.sort_custom(func(a, b): return _name_of(players[a]) < _name_of(players[b]))
	for id in ids:
		_names.add_child(_row(id, str(players[id].get("name", ""))))
	_count.text = "%d online" % ids.size()


# A long list scrolls instead of filling the screen.
func fit(room: Vector2) -> void:
	super(Vector2(room.x, minf(room.y, TALLEST)))


func _name_of(player: Dictionary) -> String:
	return str(player.get("name", "")).to_lower()


func _row(id: int, player_name: String) -> Button:
	FontCoverage.cover(player_name)
	var row := UiTheme.button(player_name, player_chosen.emit.bind(id), UiTheme.TOUCH)
	row.theme_type_variation = "ListButton"
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.clip_text = true
	row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return row
