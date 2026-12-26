# Turns mouse, touch and trackpad input over the map into turns, zooms, taps and hovers.
extends RefCounted

signal turned(pixels: Vector2)
signal zoomed(factor: float)
signal tapped(point: Vector2, twice: bool)
signal hovered(point: Vector2)

const WHEEL_ZOOM := 1.2
const PAN_ZOOM := 0.05
const TAP_SLACK := 8.0
const DOUBLE_TAP_MSEC := 350

var _touches := {}
var _held := false
var _twice := false
var _moved := 0.0
var _pinch_gap := 0.0
var _last_tap_msec := -DOUBLE_TAP_MSEC


func handle(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_on_button(event)
	elif event is InputEventMouseMotion:
		_on_motion(event.position, event.relative)
	elif event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)
	elif event is InputEventMagnifyGesture and event.factor > 0.0:
		zoomed.emit(1.0 / event.factor)
	elif event is InputEventPanGesture:
		zoomed.emit(exp(event.delta.y * PAN_ZOOM))


func _on_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(event.double_click)
		else:
			_release(event.position)
	elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		zoomed.emit(1.0 / WHEEL_ZOOM)
	elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		zoomed.emit(WHEEL_ZOOM)


func _press(twice: bool) -> void:
	_held = true
	_twice = twice
	_moved = 0.0


func _release(point: Vector2) -> void:
	if _held and _moved < TAP_SLACK:
		tapped.emit(point, _twice)
	_held = false


func _on_motion(point: Vector2, relative: Vector2) -> void:
	if not _held:
		hovered.emit(point)
		return
	_moved += relative.length()
	if _touches.size() < 2:
		turned.emit(relative)


# With mouse emulation on, the first finger already arrives as the mouse.
func _on_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_touches[event.index] = event.position
	else:
		_touches.erase(event.index)
	if _touches.size() >= 2:
		_pinch_gap = _gap()
		_moved = TAP_SLACK
	if Input.emulate_mouse_from_touch or event.index != 0:
		return
	if event.pressed:
		var now := Time.get_ticks_msec()
		_press(now - _last_tap_msec < DOUBLE_TAP_MSEC)
		_last_tap_msec = now
	else:
		_release(event.position)


func _on_drag(event: InputEventScreenDrag) -> void:
	_touches[event.index] = event.position
	if _touches.size() >= 2:
		var gap := _gap()
		if gap > 1.0 and _pinch_gap > 1.0:
			zoomed.emit(_pinch_gap / gap)
		_pinch_gap = gap
	elif not Input.emulate_mouse_from_touch and event.index == 0:
		_on_motion(event.position, event.relative)


func _gap() -> float:
	var points := _touches.values()
	return (points[0] as Vector2).distance_to(points[1])
