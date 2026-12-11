extends RefCounted
## Laboratory input adapter. No authority lives in the InputMap or presentation.
## All gameplay actions are sampled once per fixed tick with explicit sequence.

var sequence: int = 0
var sensitivity: float = 1.0
var invert_pitch: bool = false

const KEYS: Dictionary = {
    "es_left": KEY_A, "es_right": KEY_D, "es_forward": KEY_W, "es_back": KEY_S,
    "es_up": KEY_SPACE, "es_down": KEY_CTRL, "es_yaw_left": KEY_LEFT,
    "es_yaw_right": KEY_RIGHT, "es_pitch_up": KEY_UP, "es_pitch_down": KEY_DOWN,
    "es_roll_left": KEY_Q, "es_roll_right": KEY_Z, "es_use": KEY_E,
    "es_brake": KEY_SHIFT, "es_assist": KEY_F, "es_boots": KEY_B,
    "es_tether": KEY_T, "es_reel": KEY_R, "es_grab": KEY_G,
    "es_help": KEY_F1, "es_reset": KEY_F5, "es_profile": KEY_F2,
    "es_gravity": KEY_V, "es_dock": KEY_C, "es_capture": KEY_F6
}
const BUTTONS: Dictionary = {
    "es_use": JOY_BUTTON_X, "es_up": JOY_BUTTON_A, "es_down": JOY_BUTTON_LEFT_SHOULDER,
    "es_boots": JOY_BUTTON_Y, "es_brake": JOY_BUTTON_RIGHT_SHOULDER,
    "es_tether": JOY_BUTTON_DPAD_UP, "es_reel": JOY_BUTTON_DPAD_DOWN,
    "es_grab": JOY_BUTTON_DPAD_RIGHT, "es_assist": JOY_BUTTON_DPAD_LEFT,
    "es_help": JOY_BUTTON_START, "es_dock": JOY_BUTTON_B
}

static func install() -> void:
    for action: String in KEYS:
        if not InputMap.has_action(action):
            InputMap.add_action(action, 0.18)
        var event := InputEventKey.new()
        event.physical_keycode = KEYS[action]
        if not InputMap.action_has_event(action, event):
            InputMap.action_add_event(action, event)
    for action: String in BUTTONS:
        var button := InputEventJoypadButton.new()
        button.button_index = BUTTONS[action]
        if not InputMap.action_has_event(action, button):
            InputMap.action_add_event(action, button)
    _axis("es_left", JOY_AXIS_LEFT_X, -1.0)
    _axis("es_right", JOY_AXIS_LEFT_X, 1.0)
    _axis("es_forward", JOY_AXIS_LEFT_Y, -1.0)
    _axis("es_back", JOY_AXIS_LEFT_Y, 1.0)
    _axis("es_yaw_left", JOY_AXIS_RIGHT_X, -1.0)
    _axis("es_yaw_right", JOY_AXIS_RIGHT_X, 1.0)
    _axis("es_pitch_up", JOY_AXIS_RIGHT_Y, -1.0)
    _axis("es_pitch_down", JOY_AXIS_RIGHT_Y, 1.0)
    _axis("es_roll_left", JOY_AXIS_TRIGGER_LEFT, 1.0)
    _axis("es_roll_right", JOY_AXIS_TRIGGER_RIGHT, 1.0)

static func _axis(action: String, axis: int, value: float) -> void:
    var event := InputEventJoypadMotion.new()
    event.axis = axis
    event.axis_value = value
    if not InputMap.action_has_event(action, event):
        InputMap.action_add_event(action, event)

func neutral_command(tick: int, generation: int) -> Dictionary:
    sequence += 1
    return {"tick":tick,"sequence":sequence,"generation":generation,
        "move":Vector3.ZERO,"translation":Vector3.ZERO,"rotate":Vector3.ZERO,"rotation":Vector3.ZERO,
        "jump":false,"crouch":false,"boots_toggle":false,"assist_toggle":false,
        "brake":false,"climb":false,"reel":0.0}

func command(tick: int, generation: int, planar: bool, flying: bool) -> Dictionary:
    sequence += 1
    var translation := Vector3(Input.get_axis("es_left", "es_right"),
        Input.get_axis("es_down", "es_up"), Input.get_axis("es_forward", "es_back"))
    if planar:
        translation = Vector3(translation.x, Input.get_axis("es_back", "es_forward"), 0.0)
    if translation.length() > 1.0:
        translation = translation.normalized()
    var rotation := Vector3(Input.get_axis("es_pitch_down", "es_pitch_up"),
        Input.get_axis("es_yaw_right", "es_yaw_left"),
        Input.get_axis("es_roll_right", "es_roll_left")) * sensitivity
    if invert_pitch:
        rotation.x = -rotation.x
    if planar:
        rotation = Vector3(0.0, 0.0, Input.get_axis("es_yaw_right", "es_yaw_left") * sensitivity)
    return {"tick": tick, "sequence": sequence, "generation": generation,
        "move": translation, "translation": translation, "rotate": rotation, "rotation": rotation,
        "jump": Input.is_action_just_pressed("es_up") and not flying,
        "crouch": Input.is_action_pressed("es_down") and not flying,
        "boots_toggle": Input.is_action_just_pressed("es_boots"),
        "assist_toggle": Input.is_action_just_pressed("es_assist"),
        "brake": Input.is_action_pressed("es_brake"),
        "climb": Input.is_action_pressed("es_forward") or Input.is_action_pressed("es_back"),
        "reel": 1.0 if Input.is_action_pressed("es_reel") else 0.0}

static func mapping_snapshot() -> Dictionary:
    var out: Dictionary = {}
    for action: String in KEYS:
        out[action] = OS.get_keycode_string(KEYS[action])
    return out
