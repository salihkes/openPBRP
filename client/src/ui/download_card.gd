# The small card that shows content arriving while the player is already in the world.
extends PanelContainer

const UiTheme := preload("res://src/ui/ui_theme.gd")
const WIDTH := 350.0
const BAR_HEIGHT := 20.0
const MEGABYTE := 1048576.0

var _detail: Label
var _bar: ProgressBar
var _active := {}
var _dismissed := false


func _init() -> void:
	custom_minimum_size.x = WIDTH
	mouse_filter = MOUSE_FILTER_STOP
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UiTheme.GAP)
	add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := UiTheme.heading("DOWNLOADING", 21)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(UiTheme.round_button("close", "Hide downloads", _dismiss))
	_detail = UiTheme.heading("", UiTheme.BODY_SIZE, "")
	_detail.clip_text = true
	_detail.name = "Detail"
	column.add_child(_detail)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = BAR_HEIGHT
	column.add_child(_bar)
	hide()


func _ready() -> void:
	Packs.download_progress.connect(_on_progress)
	Packs.download_finished.connect(_on_finished)


func fit(room: Vector2) -> void:
	custom_minimum_size.x = minf(WIDTH, room.x)


func _dismiss() -> void:
	_dismissed = true
	hide()


func _on_progress(label: String, received: int, total: int) -> void:
	_active[label] = true
	var share := clampf(received / float(maxi(total, 1)), 0.0, 1.0)
	_bar.value = _bar.max_value * share
	_detail.text = "%s\n%d%% · %.1f / %.1f MB" % [label.capitalize(), roundi(share * 100.0),
			received / MEGABYTE, total / MEGABYTE]
	visible = not _dismissed


func _on_finished(label: String) -> void:
	_active.erase(label)
	if _active.is_empty():
		_dismissed = false
		hide()
