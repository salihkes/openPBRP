# The windows another game's player meets here: a player's card and the server's notice.
extends Control

const UiTheme := preload("res://src/ui/ui_theme.gd")
const PlayerCard := preload("res://src/ui/player_card.gd")
const ServerNotice := preload("res://src/ui/server_notice.gd")
const TilePainter := preload("res://src/ui/tile_painter.gd")
const EDGE := 12.0

var _card: HBoxContainer
var _notice: Control
var _card_at := Vector2.INF


func _ready() -> void:
	theme = UiTheme.make()
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var painter := TilePainter.new()
	add_child(painter)
	_card = PlayerCard.new(painter)
	_card.name = "PlayerCard"
	_card.close_requested.connect(_card.hide)
	_card.moved.connect(_on_card_moved)
	_card.resized.connect(_place_card)
	_card.hide()
	add_child(_card)
	_notice = ServerNotice.new()
	_notice.name = "Notice"
	add_child(_notice)
	resized.connect(_layout)


func show_player(id: int) -> void:
	_card.show_player(id)
	_layout()


func show_notice(text: String) -> void:
	_notice.open(text, false)


func is_open() -> bool:
	return _card.visible or _notice.visible


# Closes the window on top; false when none was open.
func close_topmost() -> bool:
	for window: Control in [_notice, _card]:
		if window.visible:
			window.hide()
			return true
	return false


func _room() -> Vector2:
	return size - Vector2.ONE * EDGE * 2.0


func _layout() -> void:
	_card.fit(_room())
	_place_card()


func _on_card_moved() -> void:
	_card_at = _card.position
	_place_card()


func _place_card() -> void:
	var at := _card_at
	if at == Vector2.INF:
		at = (Vector2.ONE * EDGE + (_room() - _card.size) * 0.5).round()
	var farthest := (Vector2.ONE * EDGE + _room() - _card.size).max(Vector2.ONE * EDGE)
	_card.position = at.clamp(Vector2.ONE * EDGE, farthest)
