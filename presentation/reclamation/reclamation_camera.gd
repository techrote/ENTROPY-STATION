extends Camera2D
## Continuous side-on camera. Presentation only: never moves a gameplay body.

const PROFILES := {
	"flight": {"zoom": 0.62, "response": 3.8, "lookahead_seconds": 0.45, "lookahead_limit": 250.0, "vertical_bias": -30.0},
	"exploration": {"zoom": 1.0, "response": 6.5, "lookahead_seconds": 0.22, "lookahead_limit": 140.0, "vertical_bias": -36.0},
	"drone": {"zoom": 1.18, "response": 6.0, "lookahead_seconds": 0.28, "lookahead_limit": 160.0, "vertical_bias": -8.0},
	"vehicle": {"zoom": 1.08, "response": 5.0, "lookahead_seconds": 0.28, "lookahead_limit": 180.0, "vertical_bias": -80.0},
	"overview": {"zoom": 0.42, "response": 2.8, "lookahead_seconds": 0.18, "lookahead_limit": 160.0, "vertical_bias": -60.0}
}

var target: Node2D
var profile: Dictionary = PROFILES.flight.duplicate(true)
var world_bounds := Rect2(0.0, 0.0, 6144.0, 2560.0)
var _previous_target_position := Vector2.ZERO
var _lookahead := Vector2.ZERO
var _has_initial_target := false
var _target_velocity := Vector2.ZERO
var profile_name := "flight"
var smoothing_enabled := true

func _ready() -> void:
	position_smoothing_enabled = false
	rotation_smoothing_enabled = false
	ignore_rotation = true
	process_callback = Camera2D.CAMERA2D_PROCESS_IDLE
	anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	zoom = Vector2.ONE * float(profile.zoom)
	enabled = true

func set_target(body: Node2D) -> void:
	target = body
	_lookahead = Vector2.ZERO
	_target_velocity = Vector2.ZERO
	if is_instance_valid(target):
		_previous_target_position = target.global_position
		if not _has_initial_target:
			global_position = _bounded(target.global_position)
			_has_initial_target = true

func set_profile(name_value: String) -> void:
	if name_value == "precision":
		name_value = "drone"
	elif name_value == "comfort":
		apply_profile({"zoom": 0.82, "response": 3.5, "lookahead_seconds": 0.0, "lookahead_limit": 0.0, "vertical_bias": -25.0})
		profile_name = "comfort"
		return
	if PROFILES.has(name_value):
		profile_name = name_value
		apply_profile(PROFILES[name_value])

func apply_profile(overrides: Dictionary) -> void:
	if overrides.has("follow_speed"):
		overrides = overrides.duplicate()
		overrides.response = overrides.follow_speed
	if overrides.has("lookahead_s"):
		overrides = overrides.duplicate()
		overrides.lookahead_seconds = overrides.lookahead_s
	if overrides.has("position_smoothing"):
		smoothing_enabled = bool(overrides.position_smoothing)
	for key in ["zoom", "response", "lookahead_seconds", "lookahead_limit", "vertical_bias"]:
		if overrides.has(key) and is_finite(float(overrides[key])):
			profile[key] = float(overrides[key])
	profile.zoom = clampf(float(profile.zoom), 0.35, 1.8)
	profile.response = clampf(float(profile.response), 0.5, 18.0)
	profile.lookahead_seconds = clampf(float(profile.lookahead_seconds), 0.0, 0.8)
	profile.lookahead_limit = clampf(float(profile.lookahead_limit), 0.0, 360.0)
	profile.vertical_bias = clampf(float(profile.vertical_bias), -200.0, 200.0)

func get_profile() -> Dictionary:
	return profile.duplicate(true)

func _process(delta: float) -> void:
	if not is_instance_valid(target) or delta <= 0.0:
		return
	var target_pose := target.global_position
	var sample_velocity := (target_pose - _previous_target_position) / maxf(delta, 0.0001)
	if target is RigidBody2D:
		sample_velocity = (target as RigidBody2D).linear_velocity
	_previous_target_position = target_pose
	_target_velocity = _target_velocity.lerp(sample_velocity, 1.0 - exp(-9.0 * delta))
	var requested_lead := (_target_velocity * float(profile.lookahead_seconds)).limit_length(float(profile.lookahead_limit))
	_lookahead = _lookahead.lerp(requested_lead, 1.0 - exp(-3.5 * delta))
	var desired_zoom := Vector2.ONE * float(profile.zoom)
	zoom = zoom.lerp(desired_zoom, 1.0 - exp(-3.0 * delta))
	var desired := target_pose + _lookahead + Vector2(0.0, float(profile.vertical_bias))
	global_position = global_position.lerp(_bounded(desired), 1.0 - exp(-float(profile.response) * delta)) if smoothing_enabled else _bounded(desired)
	# No rounding, pixel snapping, shake, fixed dead-zone jumps or z movement.

func _bounded(value: Vector2) -> Vector2:
	var half_size := get_viewport_rect().size / zoom / 2.0
	var result := value
	if half_size.x * 2.0 >= world_bounds.size.x:
		result.x = world_bounds.get_center().x
	else:
		result.x = clampf(result.x, world_bounds.position.x + half_size.x, world_bounds.end.x - half_size.x)
	if half_size.y * 2.0 >= world_bounds.size.y:
		result.y = world_bounds.get_center().y
	else:
		result.y = clampf(result.y, world_bounds.position.y + half_size.y, world_bounds.end.y - half_size.y)
	return result
