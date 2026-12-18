class_name Controls
extends RefCounted
## Key bindings (physical keys, so they work on any keyboard layout).

const MAP := {
	"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
	"run": [KEY_SHIFT], "jump": [KEY_SPACE], "interact": [KEY_E], "car": [KEY_F], "camera": [KEY_C], "menu": [KEY_ESCAPE],
}

static func setup() -> void:
	for action in MAP:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in MAP[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
