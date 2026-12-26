# The input actions every part of the game reads, defined once.
extends RefCounted

const KEYS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"run": [KEY_SHIFT],
	"dive": [KEY_CTRL],
	"chat_focus": [KEY_ENTER, KEY_KP_ENTER],
	"toggle_map": [KEY_M],
	"toggle_first_person": [KEY_KP_0, KEY_V],
	"toggle_players": [KEY_TAB],
	"toggle_debug": [KEY_F3],
}
const PAD_BUTTONS := {
	"jump": JOY_BUTTON_A,
	"run": JOY_BUTTON_LEFT_STICK,
	"dive": JOY_BUTTON_B,
	"toggle_map": JOY_BUTTON_BACK,
}
const PAD_AXES := {
	"move_forward": [JOY_AXIS_LEFT_Y, -1.0],
	"move_back": [JOY_AXIS_LEFT_Y, 1.0],
	"move_left": [JOY_AXIS_LEFT_X, -1.0],
	"move_right": [JOY_AXIS_LEFT_X, 1.0],
}
const DEADZONE := 0.25


static func install() -> void:
	for action in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, DEADZONE)
		_add_keys(action)
		_add_pad(action)


static func _add_keys(action: String) -> void:
	for code in KEYS[action]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		InputMap.action_add_event(action, event)


static func _add_pad(action: String) -> void:
	if PAD_BUTTONS.has(action):
		var button := InputEventJoypadButton.new()
		button.button_index = PAD_BUTTONS[action]
		InputMap.action_add_event(action, button)
	if PAD_AXES.has(action):
		var motion := InputEventJoypadMotion.new()
		motion.axis = PAD_AXES[action][0]
		motion.axis_value = PAD_AXES[action][1]
		InputMap.action_add_event(action, motion)
