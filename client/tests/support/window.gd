# Keeps a test's window drawing while the system has it hidden.
extends RefCounted


# A hidden window is not drawn at all; naming a second output keeps frames coming.
static func stay_awake(tree: SceneTree) -> void:
	DisplayServer.register_additional_output(tree)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
