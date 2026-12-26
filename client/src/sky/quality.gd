# The quality tier a module draws at, with a headset always held to the lowest.
extends RefCounted

const SettingsScript := preload("res://src/core/settings.gd")
const LOW := SettingsScript.QUALITY_LOW
const MEDIUM := SettingsScript.QUALITY_MEDIUM
const HIGH := SettingsScript.QUALITY_HIGH
const UNFORCED := -1
const SETTINGS_PATH := "/root/Settings"
const KEY := "quality"


static func tier(node: Node, forced: int) -> int:
	if forced != UNFORCED:
		return forced
	if not node.is_inside_tree():
		return MEDIUM
	if node.get_viewport().use_xr:
		return LOW
	var settings := node.get_node_or_null(SETTINGS_PATH)
	return settings.value(KEY) if settings != null else MEDIUM


# Calls on_change whenever the player picks another tier. The node must be inside the tree.
static func watch(node: Node, on_change: Callable) -> void:
	var settings := node.get_node_or_null(SETTINGS_PATH)
	if settings == null:
		return
	settings.changed.connect(func(key: String) -> void:
		if key == KEY:
			on_change.call()
	)
