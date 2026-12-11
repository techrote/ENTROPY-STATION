extends RefCounted
## Additive keyboard/controller mapping; no shared InputMap edits.
var assist: bool = true
var controller_enabled: bool = true
var deadzone: float = 0.18
var invert_pitch: bool = false
var translation_scale: float = 1.0
var rotation_scale: float = 1.0

func axis(positive: Key, negative: Key) -> float:
    return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))

func shaped(value: float) -> float:
    var threshold: float = clampf(deadzone, 0.0, 0.8)
    return 0.0 if absf(value) < threshold else signf(value) * (absf(value) - threshold) / (1.0 - threshold)

func sample(generation: int, sequence: int, tick: int, dimensions: int = 3) -> Dictionary:
    var translation := Vector3(axis(KEY_D, KEY_A), axis(KEY_SPACE, KEY_CTRL), axis(KEY_S, KEY_W))
    var rotation := Vector3(axis(KEY_UP, KEY_DOWN), axis(KEY_LEFT, KEY_RIGHT), axis(KEY_Q, KEY_E))
    var braking: bool = Input.is_physical_key_pressed(KEY_SHIFT)
    if dimensions == 2:
        translation = Vector3(axis(KEY_D, KEY_A), axis(KEY_W, KEY_S), 0)
        rotation = Vector3(0, 0, axis(KEY_Q, KEY_E))
    if controller_enabled and not Input.get_connected_joypads().is_empty():
        var device: int = Input.get_connected_joypads()[0]
        var horizontal: float = shaped(Input.get_joy_axis(device, JOY_AXIS_LEFT_X))
        var vertical: float = shaped(Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
        var lift: float = maxf(0.0, Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT)) - maxf(0.0, Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT))
        if dimensions == 2:
            translation += Vector3(horizontal, -vertical, 0)
            rotation.z -= shaped(Input.get_joy_axis(device, JOY_AXIS_RIGHT_X))
        else:
            translation += Vector3(horizontal, lift, vertical)
            rotation.x -= shaped(Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y))
            rotation.y -= shaped(Input.get_joy_axis(device, JOY_AXIS_RIGHT_X))
            rotation.z += float(Input.is_joy_button_pressed(device, JOY_BUTTON_LEFT_SHOULDER)) - float(Input.is_joy_button_pressed(device, JOY_BUTTON_RIGHT_SHOULDER))
        braking = braking or Input.is_joy_button_pressed(device, JOY_BUTTON_B)
    if invert_pitch:
        rotation.x = -rotation.x
    return {"generation": generation, "sequence": sequence, "tick": tick,
        "translation": (translation * clampf(translation_scale, 0.05, 1.0)).limit_length(1.0),
        "rotation": (rotation * clampf(rotation_scale, 0.05, 1.0)).limit_length(1.0),
        "assist": assist, "brake": braking}
