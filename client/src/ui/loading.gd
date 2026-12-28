# The full-screen loader shown while the content the world needs is fetched.
extends Control

signal retry_requested

const UiTheme := preload("res://src/ui/ui_theme.gd")
const LOADING := "Loading your community…"
const GROUND := "Preparing the ground…"
const BALL_SIZE := Vector2(72, 72)
const BAR_SIZE := Vector2(160, 18)
const TEXT_WIDTH := 300.0
const WOBBLE_SPEED := 3.0
const WOBBLE_ANGLE := 0.35

var _ball: TextureRect
var _bar: ProgressBar
var _detail: Label
var _count: Label
var _retry: Button
var _sizes := {}
var _received := {}
var _finished := {}
var _wobble := 0.0


func _ready() -> void:
	UiTheme.adopt(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	add_child(UiTheme.backdrop())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UiTheme.GAP)
	center.add_child(column)
	_build(column)
	Packs.download_progress.connect(_on_progress)
	Packs.download_finished.connect(_on_finished)
	_refresh()


func _process(delta: float) -> void:
	_wobble += delta * WOBBLE_SPEED
	_ball.rotation = sin(_wobble) * WOBBLE_ANGLE


# Starts over for these packs; those already here count as ready.
func track(pack_ids: Array) -> void:
	_sizes.clear()
	_received.clear()
	_finished.clear()
	for id in pack_ids:
		_sizes[id] = Packs.pending_bytes([id])
	_detail.text = LOADING
	_retry.hide()
	show()
	_refresh()


# Everything counted is here; what remains is the ground around the player.
func await_ground() -> void:
	_detail.text = GROUND


func finish() -> void:
	_bar.value = _bar.max_value
	hide()


func fail(message: String) -> void:
	_detail.text = message
	_retry.show()
	_retry.grab_focus()


func _build(column: VBoxContainer) -> void:
	_ball = UiTheme.illustration("happy", BALL_SIZE)
	_ball.pivot_offset = BALL_SIZE * 0.5
	_ball.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(_ball)
	_bar = ProgressBar.new()
	_bar.name = "Bar"
	_bar.theme_type_variation = "LoadingBar"
	_bar.show_percentage = false
	_bar.custom_minimum_size = BAR_SIZE
	_bar.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(_bar)
	_detail = UiTheme.centered(LOADING)
	_detail.name = "Detail"
	_detail.custom_minimum_size.x = TEXT_WIDTH
	column.add_child(_detail)
	_count = UiTheme.centered("", UiTheme.SMALL_SIZE)
	_count.name = "Count"
	column.add_child(_count)
	_retry = UiTheme.button("Try again", _try_again)
	_retry.name = "Try again"
	_retry.size_flags_horizontal = SIZE_SHRINK_CENTER
	_retry.custom_minimum_size.x = BAR_SIZE.x
	_retry.hide()
	column.add_child(_retry)


func _try_again() -> void:
	_detail.text = LOADING
	_retry.hide()
	retry_requested.emit()


func _on_progress(label: String, received: int, total: int) -> void:
	if not _sizes.has(label):
		return
	_sizes[label] = maxi(total, 0)
	_received[label] = clampi(received, 0, _sizes[label])
	_refresh()


func _on_finished(label: String) -> void:
	if _sizes.has(label):
		_finished[label] = true
		_refresh()


func _is_ready(id: String) -> bool:
	return _finished.has(id) or Packs.pending_bytes([id]) == 0


func _refresh() -> void:
	var total := 0
	var got := 0
	var ready := 0
	for id in _sizes:
		total += _sizes[id]
		got += _sizes[id] if _is_ready(id) else _received.get(id, 0)
		ready += int(_is_ready(id))
	var share := got / float(total) if total > 0 else float(not _sizes.is_empty())
	_bar.value = _bar.max_value * share
	_count.text = "%d / %d ready" % [ready, _sizes.size()]
	_count.visible = not _sizes.is_empty()
