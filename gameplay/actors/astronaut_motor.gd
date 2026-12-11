extends RefCounted
## Dimension-independent bounded force planning. Never writes a transform.
var mode: String = "drift"
var support_grace: float = 0.0
var jump_buffer: float = 0.0
var launch_lock: float = 0.0
var jump_was_held: bool = false

func plan(view: Dictionary, command: Dictionary, profile: Dictionary, delta: float) -> Dictionary:
	var out := {"acceleration_m_s2": Vector3.ZERO, "angular_accel_rad_s2": Vector3.ZERO,
		"jump_delta_m_s": Vector3.ZERO, "support_accel_m_s2": Vector3.ZERO,
		"propulsion_accel_m_s2": Vector3.ZERO, "mode": "drift", "jumped": false}
	if not is_finite(delta) or delta <= 0.0 or delta > 0.1:
		return out
	var velocity: Vector3 = view.get("velocity_m_s", Vector3.ZERO)
	var move: Vector3 = command.get("move", Vector3.ZERO)
	var rotate: Vector3 = command.get("rotate", Vector3.ZERO)
	var gravity: Vector3 = view.get("gravity_m_s2", Vector3.ZERO)
	if not velocity.is_finite() or not move.is_finite() or not rotate.is_finite() or not gravity.is_finite():
		return out
	move = move.limit_length(1.0)
	rotate = rotate.limit_length(1.0)
	var up: Vector3 = view.get("up", Vector3.UP)
	var right: Vector3 = view.get("right", Vector3.RIGHT)
	var forward: Vector3 = view.get("forward", Vector3.FORWARD)
	var basis: Basis = view.get("basis", Basis.IDENTITY)
	var angular: Vector3 = view.get("angular_velocity_rad_s", Vector3.ZERO)
	var support_velocity: Vector3 = view.get("support_velocity_m_s", Vector3.ZERO)
	var support_angular: Vector3 = view.get("support_angular_velocity_rad_s", Vector3.ZERO)
	var supported: bool = bool(view.get("supported", false))
	var magnetic: bool = bool(view.get("magnetic", false))
	var climbing: bool = bool(view.get("climbing", false))
	var seated: bool = bool(view.get("seated", false))
	var can_thrust: bool = bool(view.get("can_thrust", true))
	var eva: bool = bool(view.get("eva", gravity.length_squared() < 0.01)) and not supported and not magnetic and not climbing
	launch_lock = maxf(0.0, launch_lock - delta)
	support_grace = float(profile.support_grace_s) if supported and launch_lock <= 0.0 else maxf(0.0, support_grace - delta)
	jump_buffer = maxf(0.0, jump_buffer - delta)
	var jump: bool = bool(command.get("jump", false))
	if jump and not jump_was_held:
		jump_buffer = float(profile.jump_buffer_s)
	jump_was_held = jump
	if seated:
		mode = "seated"
		out.mode = mode
		return out
	out.acceleration_m_s2 = gravity
	if climbing:
		mode = "climb"
		var climb_axis: float = move.y
		if not bool(view.get("planar", false)) and absf(climb_axis) < 0.1:
			climb_axis = -move.z
		var target: Vector3 = up * climb_axis * float(profile.climb_speed_m_s) + right * move.x * float(profile.climb_speed_m_s) * 0.45
		var accel: Vector3 = ((target - (velocity - support_velocity)) / 0.18).limit_length(float(profile.climb_accel_m_s2))
		out.support_accel_m_s2 = accel - gravity
		out.acceleration_m_s2 += out.support_accel_m_s2
	elif magnetic or supported:
		mode = "magnetic" if magnetic else ("compact" if bool(command.get("crouch", false)) else "walk")
		var top_speed: float = float(profile.crouch_speed_m_s) if bool(command.get("crouch", false)) else float(profile.walk_speed_m_s)
		var relative: Vector3 = velocity - support_velocity
		var tangent: Vector3 = relative - up * relative.dot(up)
		var target: Vector3 = (right * move.x - forward * move.z).limit_length(1.0) * top_speed
		var hold: Vector3 = view.get("magnetic_hold_error_m", Vector3.ZERO) if magnetic else Vector3.ZERO
		var walking: Vector3 = ((target - tangent) / 0.15 + hold * float(profile.magnet_hold_stiffness_s2)).limit_length(float(profile.walk_accel_m_s2))
		out.support_accel_m_s2 = walking
		out.acceleration_m_s2 += walking
		if magnetic:
			var distance_error: float = float(view.get("support_distance_m", 0.9)) - float(view.get("standing_distance_m", 0.9))
			var adhesion: float = clampf(float(profile.magnet_accel_m_s2) + distance_error * 18.0 + relative.dot(up) * 5.0, 0.0, 32.0)
			out.support_accel_m_s2 -= up * adhesion
			out.acceleration_m_s2 -= up * adhesion
	elif eva:
		mode = "eva-assisted" if bool(view.get("translation_assist", true)) else "eva-inertial"
		var translation: Vector3 = basis * move
		var thrust: Vector3 = translation * float(profile.eva_accel_m_s2)
		if bool(view.get("translation_assist", true)):
			thrust = ((translation * float(profile.eva_speed_m_s) - velocity) / float(profile.eva_response_s)).limit_length(float(profile.eva_accel_m_s2))
		if bool(command.get("brake", false)):
			thrust = (-velocity / 0.35).limit_length(float(profile.eva_accel_m_s2))
		if can_thrust:
			out.propulsion_accel_m_s2 = thrust
			out.acceleration_m_s2 += thrust
	else:
		mode = "airborne"
		if can_thrust:
			var air: Vector3 = (right * move.x - forward * move.z) * float(profile.air_accel_m_s2)
			out.propulsion_accel_m_s2 = air
			out.acceleration_m_s2 += air
	if jump_buffer > 0.0 and launch_lock <= 0.0 and (support_grace > 0.0 or magnetic or climbing):
		var already_up: float = (velocity - support_velocity).dot(up)
		out.jump_delta_m_s = up * maxf(0.0, float(profile.jump_speed_m_s) - already_up)
		out.jumped = true
		jump_buffer = 0.0
		support_grace = 0.0
		launch_lock = 0.2
		mode = "airborne"
	if supported or magnetic or climbing or (not eva and gravity.length_squared() > 0.01):
		var axis: Vector3 = basis.y.cross(up)
		var angle: float = atan2(axis.length(), clampf(basis.y.dot(up), -1.0, 1.0))
		if axis.length_squared() < 0.00001 and basis.y.dot(up) < 0.0:
			axis = Vector3.BACK if bool(view.get("planar", false)) else right
		var relative_angular: Vector3 = angular - support_angular if (supported or magnetic or climbing) else angular
		var desired: Vector3 = axis.normalized() * angle * float(profile.upright_stiffness) - relative_angular * float(profile.upright_damping)
		if not bool(view.get("planar", false)):
			desired += up * rotate.y * float(profile.rotation_speed_rad_s) * float(profile.upright_damping)
		var attitude_limit: float = float(profile.upright_accel_rad_s2) if (supported or magnetic or climbing) else float(profile.rotation_accel_rad_s2)
		out.angular_accel_rad_s2 = desired.limit_length(attitude_limit) if (supported or magnetic or climbing or can_thrust) else Vector3.ZERO
	else:
		var control: Vector3 = basis * rotate * float(profile.rotation_accel_rad_s2)
		if bool(view.get("rotation_assist", true)) or bool(command.get("brake", false)):
			var target: Vector3 = basis * rotate * float(profile.rotation_speed_rad_s)
			if bool(command.get("brake", false)):
				target = Vector3.ZERO
			control = ((target - angular) / float(profile.rotation_response_s)).limit_length(float(profile.rotation_accel_rad_s2))
		out.angular_accel_rad_s2 = control if can_thrust else Vector3.ZERO
	out.mode = mode
	return out
