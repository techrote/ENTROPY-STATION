extends RefCounted
## Optional laboratory bindings; named actions are additive and can be rebound.
static var sequence: int = 0
static var mouse_turn := Vector2.ZERO
const PREFIX: String = "es_actor_"

static func install(overrides: Dictionary = {}) -> void:
	var keys := {"left": [KEY_A], "right": [KEY_D], "forward": [KEY_W], "back": [KEY_S],
		"up": [KEY_SPACE], "down": [KEY_CTRL], "roll_left": [KEY_Q], "roll_right": [KEY_Z],
		"pitch_up": [KEY_UP], "pitch_down": [KEY_DOWN], "yaw_left": [KEY_LEFT], "yaw_right": [KEY_RIGHT],
		"boots": [KEY_B], "assist": [KEY_F], "brake": [KEY_SHIFT], "grab": [KEY_G],
		"tether": [KEY_T], "reel_in": [KEY_R], "reel_out": [KEY_V], "switch": [KEY_TAB],
		"reset": [KEY_BACKSPACE], "gravity": [KEY_F3], "profile": [KEY_F2]}
	for key: String in overrides:
		if keys.has(key) and overrides[key] is Array:
			keys[key] = overrides[key]
	for action: String in keys:
		if InputMap.has_action(PREFIX + action):
			continue
		InputMap.add_action(PREFIX + action, 0.18)
		for key: int in keys[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(PREFIX + action, event)
	var buttons := {"up": JOY_BUTTON_A, "boots": JOY_BUTTON_X, "switch": JOY_BUTTON_Y,
		"assist": JOY_BUTTON_BACK, "brake": JOY_BUTTON_LEFT_SHOULDER,
		"tether": JOY_BUTTON_RIGHT_SHOULDER, "grab": JOY_BUTTON_B, "down": JOY_BUTTON_LEFT_STICK,
		"roll_left": JOY_BUTTON_DPAD_LEFT, "roll_right": JOY_BUTTON_DPAD_RIGHT}
	for action: String in buttons:
		var event := InputEventJoypadButton.new()
		event.button_index = int(buttons[action])
		if not InputMap.action_has_event(PREFIX + action, event):
			InputMap.action_add_event(PREFIX + action, event)
	for row: Array in [["left", JOY_AXIS_LEFT_X, -1.0], ["right", JOY_AXIS_LEFT_X, 1.0],
		["forward", JOY_AXIS_LEFT_Y, -1.0], ["back", JOY_AXIS_LEFT_Y, 1.0],
		["yaw_left", JOY_AXIS_RIGHT_X, -1.0], ["yaw_right", JOY_AXIS_RIGHT_X, 1.0],
		["pitch_up", JOY_AXIS_RIGHT_Y, -1.0], ["pitch_down", JOY_AXIS_RIGHT_Y, 1.0],
		["reel_in", JOY_AXIS_TRIGGER_RIGHT, 1.0], ["reel_out", JOY_AXIS_TRIGGER_LEFT, 1.0]]:
		var event := InputEventJoypadMotion.new()
		event.axis = int(row[1])
		event.axis_value = float(row[2])
		if not InputMap.action_has_event(PREFIX + row[0], event):
			InputMap.action_add_event(PREFIX + row[0], event)

static func motion(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		mouse_turn += event.relative * 0.025

static func sample(domain: String, tick: int, generation: int) -> Dictionary:
	sequence += 1
	var horizontal: float = Input.get_axis(PREFIX + "left", PREFIX + "right")
	var longitudinal: float = Input.get_axis(PREFIX + "forward", PREFIX + "back")
	var vertical: float = Input.get_axis(PREFIX + "down", PREFIX + "up")
	var move := Vector3(horizontal, -longitudinal, 0.0) if domain == "2d" else Vector3(horizontal, vertical, longitudinal)
	var roll: float = Input.get_axis(PREFIX + "roll_right", PREFIX + "roll_left")
	var yaw: float = Input.get_axis(PREFIX + "yaw_right", PREFIX + "yaw_left")
	var pitch: float = Input.get_axis(PREFIX + "pitch_down", PREFIX + "pitch_up")
	var rotate := Vector3(0.0, 0.0, roll + yaw - mouse_turn.x) if domain == "2d" else Vector3(pitch - mouse_turn.y, yaw - mouse_turn.x, roll)
	mouse_turn = Vector2.ZERO
	return {"tick": tick, "sequence": sequence, "generation": generation, "move": move.limit_length(1.0),
		"rotate": rotate.limit_length(1.0), "jump": Input.is_action_pressed(PREFIX + "up"),
		"brake": Input.is_action_pressed(PREFIX + "brake"), "crouch": Input.is_action_pressed(PREFIX + "down"),
		"climb": Input.is_action_pressed(PREFIX + "forward") or Input.is_action_pressed(PREFIX + "back"), "boots_toggle": Input.is_action_just_pressed(PREFIX + "boots"),
		"assist_toggle": Input.is_action_just_pressed(PREFIX + "assist"),
		"reel": Input.get_axis(PREFIX + "reel_out", PREFIX + "reel_in")}

static func pressed(action: String) -> bool:
	return Input.is_action_just_pressed(PREFIX + action)
