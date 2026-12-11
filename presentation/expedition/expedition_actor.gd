extends "res://presentation/exhibition/preview_actor.gd"
## Original selected salvager model, registered to a physical capsule centre.
## Limb motion is a visual gait driven by completed grounded velocity only.

var _grounded_motion: bool = false
var _physical_height: float = 1.8

func apply_physical_motion(record: Dictionary) -> void:
	var state: Dictionary = record.get("state", {})
	_grounded_motion = bool(state.get("grounded", false)) or bool(state.get("magnetic", false))
	var geometry: Dictionary = state.get("physical_geometry", {})
	_physical_height = clampf(float(geometry.get("height_m", 1.8)), 0.8, 2.4)
	# The selected model was authored from its soles; the physical pose is the
	# standing capsule centre. Compact shapes retain the donor's fixed sole line.
	scale = Vector3(0.93, _physical_height / 1.94, 0.93)
	position.y = -0.9
	var velocity: Variant = record.get("linear_velocity_m_s", [0.0, 0.0, 0.0])
	if velocity is Vector3:
		velocity = [velocity.x, velocity.y, velocity.z]
	if velocity is Array:
		apply_motion_hint(velocity)
	if not _grounded_motion:
		_speed = 0.0

func _process(delta: float) -> void:
	super._process(delta)
	if not _grounded_motion and is_instance_valid(_left_arm):
		_left_arm.rotation.z = -0.25
		_right_arm.rotation.z = 0.25
		_left_leg.rotation.z = -0.055
		_right_leg.rotation.z = 0.055
