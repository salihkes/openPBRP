# Connects browser paste and virtual-keyboard dismissal to the focused text field.
extends RefCounted

const PAGE_BRIDGE := "webInput"

static var _tree: SceneTree
static var _on_paste: JavaScriptObject
static var _on_blur: JavaScriptObject


static func install(tree: SceneTree) -> void:
	_tree = tree
	if not OS.has_feature("web"):
		return
	var page := JavaScriptBridge.get_interface(PAGE_BRIDGE)
	if page == null:
		return
	_on_paste = JavaScriptBridge.create_callback(_handle_paste)
	_on_blur = JavaScriptBridge.create_callback(_handle_blur)
	page.setCallbacks(_on_paste, _on_blur)


# Pastes text at the caret of control, replacing any selection without breaking single-line fields.
static func paste_into(control: Control, text: String) -> void:
	if control == null or text == "":
		return
	if control is LineEdit:
		_paste_line(control, text)
	elif control is TextEdit and control.editable:
		if control.has_selection():
			control.delete_selection()
		control.insert_text_at_caret(text)


# Ends editing and releases focus from whichever text field currently holds it.
static func blur_focused(viewport: Viewport) -> void:
	if viewport == null:
		return
	var focused := viewport.gui_get_focus_owner()
	if focused is LineEdit:
		if focused.is_editing():
			focused.unedit()
		focused.release_focus()
	elif focused is TextEdit:
		focused.release_focus()


static func _paste_line(field: LineEdit, text: String) -> void:
	if not field.editable:
		return
	var clean := text.replace("\r", "").replace("\n", "")
	if clean == "":
		return
	if field.has_selection():
		var from := field.get_selection_from_column()
		field.delete_text(from, field.get_selection_to_column())
		field.caret_column = from
	field.insert_text_at_caret(clean)


static func _handle_paste(args: Array) -> void:
	if _tree == null or args.is_empty():
		return
	paste_into(_tree.root.gui_get_focus_owner(), str(args[0]))


static func _handle_blur(_args: Array) -> void:
	if _tree != null:
		blur_focused(_tree.root)
