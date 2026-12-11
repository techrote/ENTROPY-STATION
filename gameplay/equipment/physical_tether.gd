extends RefCounted
## Unilateral compliant tether; the adapter applies equal/opposite anchor forces.
var active: bool = false
var anchor_id: String = ""
var rest_length_m: float = 5.0
var min_length_m: float = 0.8
var max_length_m: float = 30.0
var stiffness_n_m: float = 1800.0
var damping_ns_m: float = 260.0
var break_force_n: float = 5500.0
var reel_speed_m_s: float = 1.2
var reel_power_w: float = 700.0
var tension_n: float = 0.0
var spool_work_j: float = 0.0
var broken: bool = false

func attach(id: String, distance_m: float) -> bool:
	if id.is_empty() or not is_finite(distance_m) or distance_m < min_length_m or distance_m > max_length_m:
		return false
	anchor_id = id
	rest_length_m = distance_m
	active = true
	broken = false
	tension_n = 0.0
	return true

func release() -> void:
	active = false
	anchor_id = ""
	tension_n = 0.0

func evaluate(position_m: Vector3, velocity_m_s: Vector3, anchor_m: Vector3,
		anchor_velocity_m_s: Vector3, reel: float, delta: float) -> Dictionary:
	var result := {"force_n": Vector3.ZERO, "reaction_n": Vector3.ZERO, "tension_n": 0.0,
		"length_m": 0.0, "rest_length_m": rest_length_m, "broken": false, "work_j": 0.0}
	if not active or not position_m.is_finite() or not anchor_m.is_finite() or not velocity_m_s.is_finite() or not anchor_velocity_m_s.is_finite() or not is_finite(delta) or delta <= 0.0 or delta > 0.1 or not is_finite(reel):
		return result
	var displacement: Vector3 = anchor_m - position_m
	var distance: float = displacement.length()
	result.length_m = distance
	if distance < 0.00001:
		tension_n = 0.0
		return result
	var direction: Vector3 = displacement / distance
	var outward_speed: float = (velocity_m_s - anchor_velocity_m_s).dot(-direction)
	# Positive reel retracts; the motor limits work by shortening less under load.
	var requested_speed: float = clampf(reel, -1.0, 1.0) * reel_speed_m_s
	if requested_speed > 0.0:
		var baseline: float = maxf(0.0, (distance - rest_length_m) * stiffness_n_m + outward_speed * damping_ns_m)
		var power_limited_distance: float = (sqrt(baseline * baseline + 4.0 * stiffness_n_m * reel_power_w * delta) - baseline) / (2.0 * stiffness_n_m)
		requested_speed = minf(requested_speed, power_limited_distance / delta)
	var old_length: float = rest_length_m
	rest_length_m = clampf(rest_length_m - requested_speed * delta, min_length_m, max_length_m)
	var stretch: float = distance - rest_length_m
	tension_n = maxf(0.0, stretch * stiffness_n_m + outward_speed * damping_ns_m) if stretch > 0.0 else 0.0
	if tension_n > break_force_n:
		broken = true
		release()
		result.broken = true
		return result
	var work: float = tension_n * maxf(0.0, old_length - rest_length_m)
	spool_work_j += work
	result.force_n = direction * tension_n
	result.reaction_n = -result.force_n
	result.tension_n = tension_n
	result.rest_length_m = rest_length_m
	result.work_j = work
	return result

func snapshot() -> Dictionary:
	return {"active": active, "anchor_id": anchor_id, "rest_length_m": rest_length_m,
		"tension_n": tension_n, "spool_work_j": spool_work_j, "broken": broken}
