# The web paste and blur helpers: pasting into secret and plain fields, and leaving focus cleanly.
extends "res://tests/ui/ui_test.gd"

const UiTheme := preload("res://src/ui/ui_theme.gd")
const WebInput := preload("res://src/ui/web_input.gd")
const WebForm := preload("res://src/ui/web_form.gd")


func run() -> void:
	fewest_checks = 12
	await _pastes_into_line_edits()
	await _blurs_focused_fields()
	await _web_form_stays_inert_off_web()


func _pastes_into_line_edits() -> void:
	var secret := UiTheme.field(true, 20)
	root.add_child(secret)
	await settle()
	WebInput.paste_into(secret, "p@ss\r\nword-123")
	checks.same(secret.text, "p@ssword-123", "pasting strips line breaks in password fields")
	secret.select(4, 8)
	WebInput.paste_into(secret, "WORD")
	checks.same(secret.text, "p@ssWORD-123", "pasting replaces the selected range")
	secret.clear()
	WebInput.paste_into(secret, "12345678901234567890EXTRA")
	checks.same(secret.text, "12345678901234567890", "pasting respects max_length")
	secret.editable = false
	WebInput.paste_into(secret, "nope")
	checks.same(secret.text, "12345678901234567890", "read-only fields ignore paste")
	secret.queue_free()
	await settle()


func _blurs_focused_fields() -> void:
	var field := UiTheme.field(false, 64)
	root.add_child(field)
	await settle()
	field.grab_focus()
	field.edit()
	field.text = "keep me"
	checks.ok(field.has_focus() and field.is_editing(), "field starts focused and editing")
	WebInput.blur_focused(root)
	checks.ok(not field.has_focus() and not field.is_editing(), "blur leaves focus and edit mode")
	checks.same(field.text, "keep me", "blur preserves unsent text")
	field.queue_free()
	await settle()


func _web_form_stays_inert_off_web() -> void:
	var holder := Control.new()
	var field := UiTheme.field(true, 64)
	holder.add_child(field)
	var form := WebForm.new(holder, holder)
	holder.add_child(form)
	root.add_child(holder)
	await settle()
	field.text = "secret-value"
	form.mount("sign_in", [{"key": "password", "control": field,
			"autocomplete": "current-password"}], Callable())
	form.pull()
	form.set_busy(true)
	form.notify_submit()
	form.clear_secrets()
	form.unmount()
	checks.same(field.text, "secret-value", "off-web WebForm leaves LineEdit values untouched")
	checks.near(field.modulate.a, 1.0, "off-web WebForm keeps LineEdit visible")
	checks.same(field.focus_mode, Control.FOCUS_ALL, "off-web WebForm keeps LineEdit focusable")
	checks.same(field.mouse_filter, Control.MOUSE_FILTER_STOP,
			"off-web WebForm keeps LineEdit clickable")
	checks.ok(field.context_menu_enabled, "desktop LineEdit keeps its context menu")
	holder.queue_free()
	await settle()
