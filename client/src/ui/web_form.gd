# Mirrors a screen's LineEdits into an HTML form on the web so autofill and paste work natively.
extends Node

const PAGE_BRIDGE := "webInput"

var _host: Control
var _clip: Control
var _fields := {}
var _submit := Callable()
var _cancel := Callable()
var _page: JavaScriptObject
var _on_change: JavaScriptObject
var _on_submit: JavaScriptObject
var _on_cancel: JavaScriptObject
var _mounted := false
var _last_layout := ""


func _init(host: Control, clip: Control) -> void:
	_host = host
	_clip = clip
	set_process(false)


func _exit_tree() -> void:
	unmount()


func _process(_delta: float) -> void:
	if not _mounted:
		return
	if not _is_active():
		unmount()
		return
	_sync_layout()


# Mounts entries ([{key, control, autocomplete}]) as HTML inputs over the host's LineEdits.
func mount(form_id: String, entries: Array, submit: Callable, cancel := Callable(),
		username := "") -> void:
	unmount()
	if not _is_active():
		return
	_page = JavaScriptBridge.get_interface(PAGE_BRIDGE)
	if _page == null:
		return
	_submit = submit
	_cancel = cancel
	var spec := {"id": form_id, "username": username, "fields": _prepare_fields(entries)}
	_on_change = JavaScriptBridge.create_callback(_handle_change)
	_on_submit = JavaScriptBridge.create_callback(_handle_submit)
	_on_cancel = JavaScriptBridge.create_callback(_handle_cancel)
	_page.mountForm(JSON.stringify(spec), _on_change, _on_submit, _on_cancel)
	_mounted = true
	set_process(true)
	_sync_layout()


func unmount() -> void:
	for key in _fields:
		_restore_field(_fields[key])
	_fields.clear()
	_last_layout = ""
	set_process(false)
	if _mounted and _page != null:
		_page.unmountForm()
	_mounted = false


# Copies current DOM input values into the mirrored LineEdits before reading or validating.
func pull() -> void:
	if not _mounted or _page == null:
		return
	var values: Variant = JSON.parse_string(str(_page.readForm()))
	if not values is Dictionary:
		return
	for key in _fields:
		if values.has(key) and is_instance_valid(_fields[key]):
			_fields[key].text = str(values[key])


func set_busy(busy: bool) -> void:
	if _mounted and _page != null:
		_page.setBusy(busy)


func clear_secrets() -> void:
	if not _mounted or _page == null:
		return
	for key in _fields:
		if is_instance_valid(_fields[key]) and _fields[key].secret:
			_page.setFieldValue(key, "")


func notify_submit() -> void:
	if _mounted and _page != null:
		_page.notifySubmit()


func _is_active() -> bool:
	if not OS.has_feature("web") or not is_inside_tree():
		return false
	return _host.is_visible_in_tree() and get_viewport() == get_tree().root


func _prepare_fields(entries: Array) -> Array:
	var list := []
	for entry: Dictionary in entries:
		var key: String = entry["key"]
		var field: LineEdit = entry["control"]
		_fields[key] = field
		_hide_field(field)
		list.append({
			"key": key,
			"type": "password" if field.secret else "text",
			"autocomplete": entry["autocomplete"],
			"maxLength": field.max_length,
			"value": field.text,
		})
	return list


func _hide_field(field: LineEdit) -> void:
	field.modulate.a = 0.0
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.focus_mode = Control.FOCUS_NONE


func _restore_field(field: LineEdit) -> void:
	if not is_instance_valid(field):
		return
	field.modulate.a = 1.0
	field.mouse_filter = Control.MOUSE_FILTER_STOP
	field.focus_mode = Control.FOCUS_ALL


func _sync_layout() -> void:
	var view := get_viewport().get_visible_rect().size
	if view.x <= 0.0 or view.y <= 0.0:
		return
	var boxes := {}
	for key in _fields:
		if is_instance_valid(_fields[key]):
			boxes[key] = _rect_array(_fields[key].get_global_rect())
	var layout := {"view": [view.x, view.y], "clip": _rect_array(_clip.get_global_rect()),
			"fields": boxes}
	var encoded := JSON.stringify(layout)
	if encoded != _last_layout:
		_last_layout = encoded
		_page.layoutForm(encoded)


static func _rect_array(rect: Rect2) -> Array:
	return [rect.position.x, rect.position.y, rect.size.x, rect.size.y]


func _handle_change(args: Array) -> void:
	if args.size() < 2:
		return
	var key := str(args[0])
	if _fields.has(key) and is_instance_valid(_fields[key]):
		_fields[key].text = str(args[1])


func _handle_submit(_args: Array) -> void:
	pull()
	if _submit.is_valid():
		_submit.call()


func _handle_cancel(_args: Array) -> void:
	if _cancel.is_valid():
		_cancel.call()
