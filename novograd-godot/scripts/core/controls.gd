class_name Controls
extends RefCounted
## Key bindings (physical keys, so they work on any keyboard layout).

const MAP := {
	"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
	"run": [KEY_SHIFT], "jump": [KEY_SPACE], "interact": [KEY_E], "car": [KEY_F], "camera": [KEY_C], "menu": [KEY_ESCAPE],
	"reload": [KEY_R], "w1": [KEY_1], "w2": [KEY_2], "w3": [KEY_3], "w0": [KEY_Q], "map": [KEY_M], "save": [KEY_F5],
}
const MOUSE := {"fire": MOUSE_BUTTON_LEFT, "aim": MOUSE_BUTTON_RIGHT}

static func setup() -> void:
	for action in MAP:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in MAP[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	for action in MOUSE:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE[action]
		InputMap.action_add_event(action, mb)
