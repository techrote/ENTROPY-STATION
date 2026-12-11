extends "res://gameplay/habitat/expedition_gameplay.gd"
## The original finite-resource game, with exposure supplied by the physical
## explorer. There is no survey avatar, motion integrator or second inventory.

func advance_physical(delta_s: float, environment_snapshot: Dictionary, exposure: Dictionary, occupied_compartment: String) -> Dictionary:
	if _busy or not is_finite(delta_s) or delta_s < 0.0 or delta_s > 3600.0:
		return VALUES.receipt(false, "Invalid or reentrant physical gameplay update")
	var refreshed: Dictionary = refresh_environment(environment_snapshot)
	if not refreshed.ok:
		return refreshed
	var result: Dictionary = survival.advance(delta_s, exposure)
	if not result.ok:
		return result
	time_s += delta_s
	# Residency and the explorer's exposure do not change another room's state.
	for room_id: String in _environment.get("compartments", {}):
		var safe: bool = _habitable(_room_state(room_id))
		safe_dwell_s[room_id] = minf(float(safe_dwell_s.get(room_id, 0.0)) + delta_s, SAFE_DWELL_SECONDS) if safe else 0.0
		if safe_compartments.has(room_id):
			safe_compartments[room_id].currently_safe = safe and float(safe_dwell_s[room_id]) >= SAFE_DWELL_SECONDS
	var remaining: float = delta_s
	_busy = true
	while remaining > 0.000000001:
		var dt: float = minf(remaining, 1.0)
		var equipment_result: Dictionary = construction.advance(dt, _environment)
		if not bool(equipment_result.get("ok", false)):
			_busy = false
			return equipment_result
		_environment.beacon_reports = equipment_result.get("beacon_reports", {})
		# Empty means physically outside: a sentinel cannot target the last room
		# the astronaut visited. NPC locomotion remains compartment-level.
		autonomy.advance(dt, _environment, occupied_compartment, Callable(self, "_autonomy_command"))
		remaining -= dt
	_busy = false
	for event: Dictionary in autonomy.take_events():
		events.append(_stamp_event(event))
	for request: Dictionary in autonomy.take_physics_requests():
		physical_requests.append(_stamp_event(request))
	_trim_events()
	return VALUES.receipt(true, "", {"alive": float(survival.state.health) > 0.0, "warnings": survival.warnings(exposure)})
