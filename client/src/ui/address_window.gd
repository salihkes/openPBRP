# Goes to a server on another site by its address. Each site is a page of its own.
extends "res://src/ui/window.gd"

const WIDTH := 460.0
const ADDRESS := ("^(?:(https?)://)?((?:localhost|[a-z0-9-]+(?:\\.[a-z0-9-]+)+)(?::[0-9]{1,5})?)"
		+ "(/[a-z0-9_./-]*)?$")
const LONGEST := 200
const UNFIT := "That is not a server address."

var _address: LineEdit
var _status: Label


func _init() -> void:
	super("MORE SERVERS", WIDTH)
	body.add_child(UiTheme.label("Server address", UiTheme.CAPTION_SIZE))
	_address = UiTheme.field(false, LONGEST)
	_address.name = "Address"
	_address.placeholder_text = "play.example.com"
	_address.text_submitted.connect(_join.unbind(1))
	body.add_child(_address)
	_status = UiTheme.wrapped("", UiTheme.CAPTION_SIZE, "StatusLabel")
	_status.name = "Status"
	body.add_child(_status)
	var join := UiTheme.button("Join", _join)
	join.name = "Join"
	body.add_child(join)
	close_requested.connect(hide)


func open(room: Vector2) -> void:
	_status.text = ""
	show()
	fit(room)
	position = ((room - size) * 0.5).max(Vector2.ZERO)
	_address.grab_focus()


# The page a typed address means, or "" when it cannot be one.
static func page_of(typed: String) -> String:
	var form := RegEx.create_from_string(ADDRESS)
	var found := form.search(typed.strip_edges().to_lower())
	if found == null:
		return ""
	var scheme := found.get_string(1) if found.get_string(1) != "" else "https"
	return "%s://%s%s" % [scheme, found.get_string(2), found.get_string(3)]


func _join() -> void:
	var page := page_of(_address.text)
	if page == "":
		_status.text = UNFIT
	elif OS.has_feature("web"):
		JavaScriptBridge.get_interface("window").location.assign(page)
	else:
		OS.shell_open(page)
