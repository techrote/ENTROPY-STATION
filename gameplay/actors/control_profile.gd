extends RefCounted
## Original ES controls. SI units; backend scale is separate.
static func make(profile_id: String = "salvager") -> Dictionary:
	var p := {
		"id": profile_id, "mass_kg": 100.0, "height_m": 1.8, "radius_m": 0.32,
		"walk_speed_m_s": 3.2, "walk_accel_m_s2": 12.0, "air_accel_m_s2": 1.8,
		"crouch_speed_m_s": 1.35, "compact_height_m": 1.15, "jump_speed_m_s": 4.2,
		"jump_buffer_s": 0.13, "support_grace_s": 0.09, "max_slope_rad": deg_to_rad(52.0),
		"step_height_m": 0.28, "step_speed_m_s": 1.8, "climb_speed_m_s": 1.7,
		"climb_accel_m_s2": 13.0, "eva_accel_m_s2": 2.8, "eva_speed_m_s": 4.5,
		"eva_response_s": 0.65, "rotation_accel_rad_s2": 3.8, "rotation_speed_rad_s": 1.6,
		"rotation_response_s": 0.25, "upright_accel_rad_s2": 48.0,
		"upright_stiffness": 60.0, "upright_damping": 12.0,
		"magnet_accel_m_s2": 14.0, "magnet_reach_m": 1.2, "magnet_max_speed_m_s": 5.0,
		"magnet_hold_stiffness_s2": 24.0,
		"support_probe_m": 0.16, "propellant_ns": 42000.0,
		"tether_stiffness_n_m": 1800.0, "tether_damping_ns_m": 260.0,
		"tether_break_n": 5500.0, "tether_reel_m_s": 1.2, "tether_reel_power_w": 700.0,
		"grab_stiffness_n_m": 400.0, "grab_damping_ns_m": 95.0, "grab_max_force_n": 700.0,
		"grab_reach_m": 2.5, "grab_max_mass_kg": 300.0,
	}
	match profile_id:
		"precision":
			p.walk_speed_m_s = 2.4
			p.eva_speed_m_s = 2.5
			p.eva_response_s = 0.38
			p.rotation_speed_rad_s = 1.0
		"inertial":
			p.eva_accel_m_s2 = 2.1
			p.eva_speed_m_s = 5.0
			p.rotation_response_s = 0.5
	return p

static func available() -> Array[String]:
	return ["salvager", "precision", "inertial"]
