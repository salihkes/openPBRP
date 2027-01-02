# What a server asks of the engine that only a start of the engine gives, and that start.
extends RefCounted

# As "engine" in the contract lists them: the Godot project setting each name stands for, the
# engine's own value and the most a server may ask for.
const SETTINGS := {
	"lights_per_object": ["rendering/limits/opengl/max_lights_per_object", 8, 64],
	"renderable_lights": ["rendering/limits/opengl/max_renderable_lights", 32, 128],
}
const SETTING := 0
const OWN := 1
const MOST := 2
const ENTRY := "engine"
const PATH := "path"
const TITLE := "title"
const PAGE := "engineStart"
const STARTED_WITH := "Engine started with %s."
const STAYS := "This server asks the engine for %s; it stays at %s."
const OTHER_START := " tools/dev/engine_twin.py starts it with them."

# What starts the engine again, window.engineStart of the page; null where there is no page.
var page: Object
var started_with := {}
# The server the engine was started again to go to, as its path and title; empty for none.
var _heading := {}
# Its path for as long as this engine runs, as the engine is not started twice for one server.
var _started_for: Variant


func _init(page_half: Object = _page_half()) -> void:
	page = page_half
	started_with = running()
	if page == null:
		return
	var kept: Variant = page.heading()
	var json := JSON.new()
	if not kept is String or json.parse(kept) != OK:
		return
	var heading: Variant = json.data
	if heading is Dictionary and heading.get(PATH) is String and heading.get(TITLE) is String:
		_heading = {PATH: heading[PATH], TITLE: heading[TITLE]}
		_started_for = heading[PATH]


# Every known name, with the engine's own value where the server's entry gives no whole number
# in the name's range. Whatever else the entry holds is ignored.
static func wanted(server: Dictionary) -> Dictionary:
	var asked: Variant = server.get(ENTRY)
	var found := {}
	for name: String in SETTINGS:
		var value: Variant = asked.get(name) if asked is Dictionary else null
		found[name] = int(value) if _fits(name, value) else int(SETTINGS[name][OWN])
	return found


static func running() -> Dictionary:
	var found := {}
	for name: String in SETTINGS:
		found[name] = int(ProjectSettings.get_setting(SETTINGS[name][SETTING]))
	return found


static func own() -> Dictionary:
	return wanted({})


# JSON has one number type, so a whole number may arrive as a float.
static func _fits(name: String, value: Variant) -> bool:
	if not (value is int or value is float):
		return false
	var row: Array = SETTINGS[name]
	return value >= row[OWN] and value <= row[MOST] and float(value) == floorf(value)


static func _page_half() -> Object:
	return JavaScriptBridge.get_interface(PAGE) if OS.has_feature("web") else null


static func _told(values: Dictionary) -> String:
	var parts := []
	for name: String in values:
		parts.append("%s %d" % [name, values[name]])
	return ", ".join(parts)


func report() -> void:
	if started_with != own():
		print(STARTED_WITH % _told(started_with))


# The path and title of the server the engine was started again to go to, told once; empty
# otherwise.
func take_heading() -> Dictionary:
	var heading := _heading
	_heading = {}
	return heading


# True when the engine is now being started again to go to this server; false when the server
# is to be gone to as the engine runs.
func restarts_for(server: Dictionary) -> bool:
	var asked := wanted(server)
	if asked == started_with:
		return false
	var heading := {PATH: server.get(PATH, ""), TITLE: server.get(TITLE, "")}
	if page == null or _started_for == heading[PATH]:
		print(STAYS % [_told(asked), _told(started_with)] + ("" if page != null else OTHER_START))
		return false
	return bool(page.restart(JSON.stringify(asked), JSON.stringify(heading)))
