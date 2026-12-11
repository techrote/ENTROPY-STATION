extends "res://gameplay/habitat/expedition_gameplay.gd"
## The original finite-resource game, with exposure supplied by the physical
## explorer. There is no survey avatar, motion integrator or second inventory.
var physical_resource_access: Dictionary = {}

func _salvage(target_id: String) -> Dictionary:
	var resource: Dictionary = _definition("resources", target_id)
	var access: Dictionary = physical_resource_access.get(target_id, {})
	var actual_sector: String = str(access.get("sector_id", resource.get("sector_id", "")))
	if resource.is_empty() or actual_sector != str(player.sector_id):
		return VALUES.receipt(false, "Salvage requires access to its actual physical container")
	if salvaged.has(target_id) or bool(access.get("claimed", false)):
		return VALUES.receipt(false, "This salvage has already been recovered")
	var required: String = str(resource.get("requires_knowledge", ""))
	if not required.is_empty() and not knowledge.has(required):
		return VALUES.receipt(false, "Identify the equipment before disconnecting it")
	if not resource.get("items") is Dictionary:
		return VALUES.receipt(false, "Salvage inventory is invalid")
	var receipt: Dictionary = inventory.transact({}, resource.items, "salvage:" + target_id, "recover " + str(resource.get("label", target_id)))
	if not receipt.ok:
		return receipt
	salvaged[target_id] = {"time_s": time_s, "items": resource.items.duplicate(true)}
	return VALUES.receipt(true, "", {"message": "Recovered " + str(resource.get("label", target_id)), "items": resource.items.duplicate(true)})

func available_actions(room_id: String = "") -> Array:
	var room: String = room_id if not room_id.is_empty() else str(player.sector_id)
	var result: Array = super.available_actions(room_id)
	var retained: Array = []
	var seen: Dictionary = {}
	for action: Dictionary in result:
		if str(action.id) == "salvage":
			var access: Dictionary = physical_resource_access.get(str(action.target_id), {})
			if not access.is_empty() and str(access.sector_id) != room:
				continue
			seen[str(action.target_id)] = true
		retained.append(action)
	for resource: Dictionary in world.get("resources", []):
		var access: Dictionary = physical_resource_access.get(str(resource.id), {})
		if access.is_empty() or seen.has(str(resource.id)) or str(access.sector_id) != room:
			continue
		var required: String = str(resource.get("requires_knowledge", ""))
		retained.append(_action("salvage", "Recover " + str(resource.get("label", "salvage")), str(resource.id),
			room == str(player.sector_id) and not salvaged.has(resource.id) and not bool(access.get("claimed", false)) and (required.is_empty() or knowledge.has(required)),
			"Already recovered or identification is required", "Recover the original finite contents from its current physical location."))
	return retained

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
