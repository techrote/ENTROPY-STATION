extends RefCounted
## Persistent expedition rules. Infrastructure is mutated only via an injected
## command bridge; inventory is charged only after the authoritative receipt.
const VALUES = preload("res://gameplay/habitat/habitat_values.gd")
const ACCOUNT = preload("res://gameplay/construction/resource_account.gd")
const SURVIVAL = preload("res://gameplay/habitat/survival_model.gd")
const AUTONOMY = preload("res://gameplay/autonomy/habitat_inhabitants.gd")
const CONSTRUCTION = preload("res://gameplay/construction/habitat_construction.gd")
const DAMAGE = preload("res://gameplay/combat/habitat_damage_adapter.gd")
const SAFE_DWELL_SECONDS: float = 30.0
const PROVISIONING: Dictionary = {"sealant": 1, "oxygen_cartridge": 1, "battery": 1, "medkit": 1, "sensor": 1}
const INFRASTRUCTURE_COSTS: Dictionary = {
	"repair_machine|anchorage:generator": {"fuse": 1},
	"repair_pipe|anchorage:coolant_return": {"coolant_patch": 1},
	"repair_structure|anchorage:scar_structure": {"sealant": 1, "metal": 1},
	"set_machine|anchorage:generator": {}, "set_machine|anchorage:ventilator": {},
	"set_breaker|anchorage:service_bus": {}, "reset_machine|anchorage:generator": {},
	"set_power_link|anchorage:bus_tie": {}, "set_ventilator_target|anchorage:ventilator": {}
}
var world: Dictionary = {}
var player: Dictionary = {"entity_id": "player:explorer", "sector_id": "", "generation": 0}
var inventory: RefCounted = ACCOUNT.new()
var survival: RefCounted = SURVIVAL.new()
var autonomy: RefCounted = AUTONOMY.new()
var construction: RefCounted = CONSTRUCTION.new()
var damage_adapter: RefCounted = DAMAGE.new()
var knowledge: Dictionary = {}
var discoveries: Dictionary = {}
var salvaged: Dictionary = {}
var diagnosed: Dictionary = {}
var safe_dwell_s: Dictionary = {}
var safe_compartments: Dictionary = {}
var visited: Dictionary = {}
var time_s: float = 0.0
var generation: int = 0
var action_sequence: int = 0
var event_sequence: int = 0
var consumable_ledger: Dictionary = {"oxygen_discarded_mol": 0.0, "battery_discarded_j": 0.0, "coolant_supplied_kg": 0.0}
var command_sequences: Dictionary = {}
var events: Array = []
var physical_requests: Array = []
var _environment: Dictionary = {}
var _bridge: Callable = Callable()
var _busy: bool = false

func setup(source_world: Dictionary, spawn_room: String = "", difficulty: String = "relaxed") -> Dictionary:
	if not VALUES.json_value(source_world) or not source_world.get("graph") is Dictionary:
		return VALUES.receipt(false, "Expedition requires a validated habitat world")
	var rooms: Dictionary = {}
	for room: Variant in source_world.graph.get("compartments", []):
		if not room is Dictionary or not room.get("id") is String or rooms.has(room.id):
			return VALUES.receipt(false, "Invalid or duplicate habitat room")
		rooms[room.id] = true
	var start: String = spawn_room if not spawn_room.is_empty() else str(source_world.get("start_sector_id", source_world.get("roles", {}).get("dock", "")))
	if not rooms.has(start):
		return VALUES.receipt(false, "Unknown expedition entrance")
	var staged_inventory: RefCounted = ACCOUNT.new()
	var staged_survival: RefCounted = SURVIVAL.new()
	var staged_autonomy: RefCounted = AUTONOMY.new()
	var staged_construction: RefCounted = CONSTRUCTION.new()
	var configured: Dictionary = staged_survival.set_difficulty(difficulty)
	if not configured.ok:
		return configured
	configured = staged_inventory.setup(PROVISIONING)
	if not configured.ok:
		return configured
	configured = staged_autonomy.setup(source_world)
	if not configured.ok:
		return configured
	configured = staged_construction.setup(source_world)
	if not configured.ok:
		return configured
	var definitions: Dictionary = {}
	for group: String in ["resources", "discoveries"]:
		for row: Variant in source_world.get(group, []):
			if not row is Dictionary or not row.get("id") is String or definitions.has(row.id) or not rooms.has(row.get("sector_id")):
				return VALUES.receipt(false, "Invalid expedition content reference")
			definitions[row.id] = true
	world = source_world.duplicate(true)
	player = {"entity_id": "player:explorer", "sector_id": start, "generation": 0}
	inventory = staged_inventory
	survival = staged_survival
	autonomy = staged_autonomy
	construction = staged_construction
	damage_adapter = DAMAGE.new()
	knowledge.clear()
	discoveries.clear()
	salvaged.clear()
	diagnosed.clear()
	safe_dwell_s.clear()
	safe_compartments.clear()
	visited = {start: true}
	time_s = 0.0
	generation = 0
	action_sequence = 0
	event_sequence = 0
	consumable_ledger = {"oxygen_discarded_mol": 0.0, "battery_discarded_j": 0.0, "coolant_supplied_kg": 0.0}
	command_sequences.clear()
	events.clear()
	physical_requests.clear()
	_environment.clear()
	_bridge = Callable()
	_busy = false
	_emit("arrival", "Boarded the damaged maintenance entrance. Survey the workshop for service components.")
	return VALUES.receipt(true)

func set_infrastructure_bridge(command_callable: Callable) -> void:
	_bridge = command_callable

func refresh_environment(snapshot: Dictionary) -> Dictionary:
	if not VALUES.json_value(snapshot):
		return VALUES.receipt(false, "Invalid environment snapshot")
	var normalized: Dictionary = snapshot.duplicate(true)
	for group: String in ["compartments", "connections", "machines", "circuits", "power_links", "pipes", "reservoirs", "structures"]:
		var source: Variant = normalized.get(group, {})
		if source is Array:
			var mapped: Dictionary = {}
			for row: Variant in source:
				if row is Dictionary and row.has("id"):
					mapped[str(row.id)] = row
			normalized[group] = mapped
		elif not source is Dictionary:
			return VALUES.receipt(false, "Invalid environment collection " + group)
		else:
			normalized[group] = source
	_environment = normalized
	return VALUES.receipt(true)

func advance(delta_s: float, environment_snapshot: Dictionary) -> Dictionary:
	if _busy or not is_finite(delta_s) or delta_s < 0.0 or delta_s > 3600.0:
		return VALUES.receipt(false, "Invalid or reentrant gameplay update")
	var refreshed: Dictionary = refresh_environment(environment_snapshot)
	if not refreshed.ok:
		return refreshed
	var room: Dictionary = _room_state(str(player.sector_id))
	var result: Dictionary = survival.advance(delta_s, room)
	if not result.ok:
		return result
	time_s += delta_s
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
		_environment.beacon_reports = equipment_result.get("beacon_reports", {})
		autonomy.advance(dt, _environment, str(player.sector_id), Callable(self, "_autonomy_command"))
		remaining -= dt
	_busy = false
	for event: Dictionary in autonomy.take_events():
		events.append(_stamp_event(event))
	for request: Dictionary in autonomy.take_physics_requests():
		physical_requests.append(_stamp_event(request))
	_trim_events()
	return VALUES.receipt(true, "", {"alive": float(survival.state.health) > 0.0, "warnings": survival.warnings(room)})

func enter_compartment(target_id: String) -> Dictionary:
	if _busy or float(survival.state.health) <= 0.0:
		return VALUES.receipt(false, "Explorer cannot traverse now")
	if target_id == str(player.sector_id):
		return VALUES.receipt(true, "Already in compartment")
	var edge: Dictionary = {}
	for candidate: Dictionary in world.get("graph", {}).get("connections", []):
		if (str(candidate.a) == str(player.sector_id) and str(candidate.b) == target_id) or (str(candidate.b) == str(player.sector_id) and str(candidate.a) == target_id):
			edge = candidate
			break
	if edge.is_empty() or target_id == "vacuum":
		return VALUES.receipt(false, "Destination is not an adjacent traversable compartment")
	if world.has("traversal"):
		var route: Dictionary = {}
		for candidate: Dictionary in world.traversal:
			if str(candidate.get("connection_id", "")) == str(edge.id):
				route = candidate
				break
		if route.is_empty() or bool(route.get("blocked", false)):
			return VALUES.receipt(false, "The physical route is unavailable even though the pressure graph is connected")
		var required_knowledge: String = str(route.get("requires_knowledge", ""))
		if not required_knowledge.is_empty() and not knowledge.has(required_knowledge):
			return VALUES.receipt(false, "The route requires an understood operating sequence")
	var live: Dictionary = _environment.get("connections", {}).get(str(edge.id), edge)
	if float(live.get("open_fraction", 0.0)) < 0.9:
		return VALUES.receipt(false, "Open the physical hatch before crossing")
	if target_id == _role("machine_vault") and not knowledge.has("vault_protocol"):
		return VALUES.receipt(false, "The vault service interlock requires an understood operating sequence")
	var previous: String = str(player.sector_id)
	player.sector_id = target_id
	player.generation = int(player.generation) + 1
	visited[target_id] = true
	generation += 1
	_emit("traversal", "Entered " + _room_label(target_id), {"from": previous, "to": target_id})
	return VALUES.receipt(true, "", {"sector_id": target_id, "generation": generation})

func perform(action_id: String, target_id: String = "", params: Dictionary = {}) -> Dictionary:
	if _busy:
		return VALUES.receipt(false, "Another expedition transaction is in progress")
	if not VALUES.json_value(params):
		return VALUES.receipt(false, "Invalid action parameters")
	if params.has("expected_generation") and params.expected_generation != generation:
		return VALUES.receipt(false, "Stale expedition command")
	if float(survival.state.health) <= 0.0 and action_id not in ["inspect", "set_difficulty"]:
		return VALUES.receipt(false, "Explorer incapacitated; load a checkpoint")
	if params.has("sequence"):
		if not VALUES.integer_count(params.sequence) or int(params.sequence) <= action_sequence:
			return VALUES.receipt(false, "Duplicate or stale action sequence")
		action_sequence = int(params.sequence)
	else:
		action_sequence += 1
	_busy = true
	var previous_inventory_mass: float = inventory.mass_kg()
	var result: Dictionary
	match action_id:
		"inspect":
			result = _inspect()
		"salvage":
			result = _salvage(target_id)
		"observe":
			result = _observe_discovery(target_id)
		"decipher":
			result = _decipher(target_id)
		"diagnose":
			result = _diagnose(target_id)
		"replace_fuse":
			result = _repair_action("anchorage:generator", "repair_machine", {"fuse": 1}, [_role("switchroom")], "", true)
		"repair_coolant":
			result = _repair_action("anchorage:coolant_return", "repair_pipe", {"coolant_patch": 1}, [_role("coolant_gallery")], "coolant_route", false)
		"refill_coolant":
			result = _refill_coolant()
		"reset_thermal_trip":
			result = _repair_action("anchorage:generator", "reset_machine", {}, [_role("switchroom")], "", false)
		"isolate_generator":
			result = _repair_action("anchorage:generator", "set_machine", {}, [_role("switchroom")], "", false, {"enabled": false})
		"reroute_power":
			result = _repair_action("anchorage:bus_tie", "set_power_link", {}, [_role("switchroom")], "coolant_route", false, {"closed": true})
		"reset_breaker":
			result = _repair_action("anchorage:service_bus", "set_breaker", {}, [_role("switchroom")], "", false, {"closed": true})
		"restore_ventilation":
			result = _repair_action("anchorage:ventilator", "set_machine", {}, [_role("switchroom"), _role("refuge")], "coolant_route", false, {"enabled": true})
		"supply_refuge":
			result = _repair_action("anchorage:ventilator", "set_ventilator_target", {}, [_role("switchroom"), _role("refuge")], "coolant_route", false, {"target_compartment_id": _role("refuge")})
		"supply_archive":
			result = _repair_action("anchorage:ventilator", "set_ventilator_target", {}, [_role("switchroom"), _role("refuge")], "coolant_route", false, {"target_compartment_id": _role("archive")})
		"restart_generator":
			result = _repair_action("anchorage:generator", "set_machine", {}, [_role("switchroom")], "", false, {"enabled": true})
		"patch_breach":
			result = _repair_action("anchorage:scar_structure", "repair_structure", {"sealant": 1, "metal": 1}, [_role("scar")], "", false)
		"authenticate_security":
			result = _authenticate_security()
		"construct":
			result = _construct(str(params.get("recipe", "shelter")), target_id)
		"store_items":
			result = _storage_transfer(target_id, true, params.get("items", {})) if params.get("items", {}) is Dictionary else VALUES.receipt(false, "Invalid storage items")
		"retrieve_items":
			result = _storage_transfer(target_id, false, params.get("items", {})) if params.get("items", {}) is Dictionary else VALUES.receipt(false, "Invalid storage items")
		"set_beacon":
			result = construction.set_beacon(target_id, bool(params.get("enabled", true)), str(player.sector_id)) if params.get("enabled", true) is bool else VALUES.receipt(false, "Beacon state must be boolean")
		"establish_refuge":
			result = _establish_refuge(target_id)
		"refill_oxygen":
			result = _refill_oxygen()
		"replace_battery":
			result = _replace_battery()
		"repair_suit":
			result = _repair_suit()
		"treat_injury":
			result = _treat_injury()
		"set_difficulty":
			result = survival.set_difficulty(str(params.get("difficulty", target_id)))
		_:
			result = VALUES.receipt(false, "Unknown expedition action")
	_busy = false
	if bool(result.get("ok", false)):
		generation += 1
		result.generation = generation
		if absf(previous_inventory_mass - inventory.mass_kg()) > 0.00000001:
			physical_requests.append(_stamp_event({"event_type": "inventory_mass_update_request", "entity_id": "player:explorer", "payload": {"previous_inventory_mass_kg": previous_inventory_mass, "inventory_mass_kg": inventory.mass_kg(), "requires_physics_owner": true}}))
		if action_id not in ["inspect", "diagnose"]:
			_emit(action_id, str(result.get("message", "Action completed: " + action_id)), {"target_id": target_id})
	else:
		result.generation = generation
	return result

func _inspect() -> Dictionary:
	var local_machines: Dictionary = {}
	for id: String in _environment.get("machines", {}):
		var machine: Dictionary = _environment.machines[id]
		if str(machine.get("compartment_id", machine.get("sector_id", ""))) == str(player.sector_id):
			local_machines[id] = machine.duplicate(true)
	return VALUES.receipt(true, "", {
		"message": "Compartment telemetry is a direct simulation snapshot.",
		"compartment": _room_state(str(player.sector_id)).duplicate(true),
		"machines": local_machines, "warnings": survival.warnings(_room_state(str(player.sector_id)))
	})

func _salvage(target_id: String) -> Dictionary:
	var resource: Dictionary = _definition("resources", target_id)
	if resource.is_empty() or str(resource.get("sector_id", "")) != str(player.sector_id):
		return VALUES.receipt(false, "Salvage requires local access")
	if salvaged.has(target_id):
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

func _observe_discovery(target_id: String) -> Dictionary:
	var discovery: Dictionary = _definition("discoveries", target_id)
	if discovery.is_empty() or str(discovery.get("sector_id", "")) != str(player.sector_id):
		return VALUES.receipt(false, "Observation requires local access")
	if discoveries.has(target_id):
		return VALUES.receipt(false, "This evidence is already recorded")
	discoveries[target_id] = {"observed_s": time_s, "interpreted": false}
	return VALUES.receipt(true, "", {"message": str(discovery.get("observation", "Physical service markings recorded.")), "discovery_id": target_id})

func _decipher(target_id: String) -> Dictionary:
	var discovery: Dictionary = _definition("discoveries", target_id)
	if discovery.is_empty() or str(discovery.get("sector_id", "")) != str(player.sector_id) or not discoveries.has(target_id):
		return VALUES.receipt(false, "Observe the local evidence before interpreting it")
	if bool(discoveries[target_id].interpreted):
		return VALUES.receipt(false, "Operating relationship already understood")
	var key: String = str(discovery.get("knowledge_id", ""))
	if key.is_empty():
		return VALUES.receipt(false, "This evidence has no known operational interpretation")
	if key == "vault_protocol" and not knowledge.has("coolant_route"):
		return VALUES.receipt(false, "Compare the workshop service diagram before interpreting the archive interlock")
	knowledge[key] = {"discovery_id": target_id, "observed_s": time_s}
	discoveries[target_id].interpreted = true
	var explanation: String = "The labels trace the coolant return through the gallery. A failed sleeve interrupts heat rejection." if key == "coolant_route" else "The installation accepts a service cadence, not a key: the archive records the vault and defence handshake."
	return VALUES.receipt(true, "", {"message": explanation, "knowledge_id": key, "unlocks": discovery.get("unlocks", []).duplicate(true)})

func _diagnose(target_id: String) -> Dictionary:
	var machine: Dictionary = _environment.get("machines", {}).get(target_id, {})
	if machine.is_empty():
		return VALUES.receipt(false, "Unknown or unavailable machine")
	if str(machine.get("compartment_id", machine.get("sector_id", ""))) != str(player.sector_id):
		return VALUES.receipt(false, "Diagnostics require local machine access")
	var faults: Array = []
	if bool(machine.get("damaged", false)):
		faults.append("Replace the damaged service component")
	if float(machine.get("temperature_k", 293.15)) > float(machine.get("trip_temperature_k", 360.0)):
		faults.append("Thermal protection: isolate and restore coolant before restart")
	if float(machine.get("power_fraction", 0.0)) < 0.01 and float(machine.get("output_w", 0.0)) <= 0.0 and str(machine.get("operating_state", "")) != "running":
		faults.append("No operating supply: inspect generator and service breaker")
	if bool(machine.get("tripped", false)):
		faults.append("Thermal latch remains set: cool below reset temperature, then reset")
	if not bool(machine.get("enabled", true)):
		faults.append("Machine is isolated")
	diagnosed[target_id] = {"time_s": time_s, "faults": faults.duplicate()}
	return VALUES.receipt(true, "", {"message": "Diagnostic complete" if faults.is_empty() else "; ".join(PackedStringArray(faults)), "faults": faults, "machine": machine.duplicate(true)})

func _repair_action(target: String, action: String, cost: Dictionary, rooms: Array, required_knowledge: String, require_diagnosis: bool, fields: Dictionary = {}) -> Dictionary:
	if str(player.sector_id) not in rooms:
		return VALUES.receipt(false, "Use the local service interface")
	if not required_knowledge.is_empty() and not knowledge.has(required_knowledge):
		return VALUES.receipt(false, "The service routing is not yet understood")
	if require_diagnosis and not diagnosed.has(target):
		return VALUES.receipt(false, "Inspect the machine fault before replacing a component")
	if not inventory.can_pay(cost):
		return VALUES.receipt(false, "Required component is missing")
	# Prevent repeat payment when a repaired object no longer needs parts.
	if action == "repair_machine" and not bool(_environment.get("machines", {}).get(target, {}).get("damaged", true)):
		return VALUES.receipt(false, "Machine component is already intact")
	if action == "repair_pipe":
		var pipe: Dictionary = _environment.get("pipes", {}).get(target, {})
		if not pipe.is_empty() and not bool(pipe.get("damaged", float(pipe.get("leak_kg_s", pipe.get("leak_rate_kg_s", 0.0))) > 0.0)):
			return VALUES.receipt(false, "Coolant pipe is already sealed")
	var command: Dictionary = {"action": action, "target_id": target}
	command.merge(fields, true)
	var transaction: String = "action:" + str(action_sequence) + ":" + action + ":" + target
	if not cost.is_empty():
		var planned_payment: Dictionary = inventory.preflight(cost, {}, transaction)
		if not planned_payment.ok:
			return planned_payment
	var accepted: Dictionary = _submit(command, "player:explorer")
	if not accepted.ok:
		return accepted
	if not cost.is_empty():
		var payment: Dictionary = inventory.transact(cost, {}, transaction, "infrastructure " + action)
		if not payment.ok:
			# Cannot occur after validated synchronous preflight; never hide a fault.
			return VALUES.receipt(false, "Resource accounting invariant failed after infrastructure receipt", {"infrastructure_receipt": accepted})
	_update_cached_command(command)
	return VALUES.receipt(true, "", {"message": "Service operation accepted: " + action.replace("_", " "), "infrastructure_receipt": accepted, "resources_used": cost.duplicate(true)})

func _authenticate_security() -> Dictionary:
	if not knowledge.has("vault_protocol"):
		return VALUES.receipt(false, "The service cadence is not understood")
	if str(player.sector_id) != _role("machine_vault"):
		return VALUES.receipt(false, "The defence interface must be reached locally")
	var result: Dictionary = autonomy.authorize_security(str(player.sector_id))
	if result.ok:
		result.message = "The obsolete defence accepts the recovered service cadence."
	return result

func _construct(recipe: String, slot_id: String) -> Dictionary:
	var checked: Dictionary = construction.check_placement(recipe, slot_id, str(player.sector_id), knowledge, _room_state(str(player.sector_id)))
	if not checked.ok:
		return checked
	if not inventory.can_pay(checked.cost):
		return VALUES.receipt(false, "Construction resources are missing")
	var transaction: String = "construct:" + slot_id
	var paid: Dictionary = inventory.transact(checked.cost, {}, transaction, "construct " + recipe)
	if not paid.ok:
		return paid
	var result: Dictionary = construction.commit_placement(recipe, slot_id, transaction)
	if result.ok:
		physical_requests.append(_stamp_event({"schema_version": 1, "event_type": "construction_attachment_request", "entity_id": result.entity.entity_id, "generation": 0, "payload": result.entity.duplicate(true)}))
		result.message = "Built " + str(CONSTRUCTION.RECIPES[recipe].label) + " at its surveyed mounting point."
	return result

func _establish_refuge(slot_id: String) -> Dictionary:
	var room_id: String = str(player.sector_id)
	if not _habitable(_room_state(room_id)) or float(safe_dwell_s.get(room_id, 0.0)) < SAFE_DWELL_SECONDS:
		return VALUES.receipt(false, "The compartment must remain safe for 30 continuous simulated seconds")
	if safe_compartments.has(room_id):
		return VALUES.receipt(false, "A shelter is already registered here")
	if not construction.placements.has(slot_id):
		var built: Dictionary = _construct("shelter", slot_id)
		if not built.ok:
			return built
	var entity: Dictionary = construction.placements.get(slot_id, {})
	if str(entity.get("kind", "")) != "shelter" or str(entity.get("sector_id", "")) != room_id:
		return VALUES.receipt(false, "A local survey shelter is required")
	safe_compartments[room_id] = {"established_s": time_s, "slot_id": slot_id, "currently_safe": true}
	return VALUES.receipt(true, "", {"message": "A persistent, breathable foothold has been established. Save the expedition."})

func _storage_transfer(slot_id: String, deposit: bool, requested: Dictionary) -> Dictionary:
	var entity: Dictionary = construction.placements.get(slot_id, {})
	if entity.is_empty() or entity.get("kind") != "storage" or entity.get("sector_id") != player.sector_id:
		return VALUES.receipt(false, "A local constructed salvage cache is required")
	var items: Dictionary = requested.duplicate(true)
	var stored: Dictionary = entity.state.stored_items
	if items.is_empty():
		if deposit:
			for item: String in ["metal", "ancient_coupler", "data_core"]:
				if inventory.count(item) > 0:
					items[item] = inventory.count(item)
		else:
			for item: String in stored:
				if int(stored[item]) > 0:
					items[item] = int(stored[item])
	if items.is_empty():
		return VALUES.receipt(false, "No selected items to transfer")
	for item: Variant in items:
		if not item is String or not ACCOUNT.CATALOG.has(item) or not VALUES.integer_count(items[item]):
			return VALUES.receipt(false, "Invalid stored resource count")
		if not deposit and int(items[item]) > int(stored.get(item, 0)):
			return VALUES.receipt(false, "Cache does not contain the selected items")
	if deposit and not inventory.can_pay(items):
		return VALUES.receipt(false, "Carried inventory is insufficient")
	var transaction: String = ("store:" if deposit else "retrieve:") + str(action_sequence) + ":" + slot_id
	var paid: Dictionary = inventory.transact(items if deposit else {}, {} if deposit else items, transaction, "cache transfer")
	if not paid.ok:
		return paid
	for item: String in items:
		stored[item] = int(stored.get(item, 0)) + int(items[item]) * (1 if deposit else -1)
		if int(stored[item]) == 0:
			stored.erase(item)
	entity.mass_kg = float(CONSTRUCTION.RECIPES.storage.mass_kg) + CONSTRUCTION.stored_mass_kg(stored)
	physical_requests.append(_stamp_event({"event_type": "construction_mass_update_request", "entity_id": entity.entity_id, "payload": {"mass_kg": entity.mass_kg, "requires_physics_owner": true}}))
	return VALUES.receipt(true, "", {"message": "Resources deposited in the persistent cache." if deposit else "Resources recovered from the persistent cache.", "items": items, "cache_mass_kg": entity.mass_kg})

func _refill_oxygen() -> Dictionary:
	if inventory.count("oxygen_cartridge") < 1:
		return VALUES.receipt(false, "No oxygen cartridge")
	var amount: float = SURVIVAL.MAX_OXYGEN_MOL - float(survival.state.oxygen_mol)
	if amount <= 0.000001:
		return VALUES.receipt(false, "Suit oxygen is already full")
	var planned: Dictionary = inventory.preflight({"oxygen_cartridge": 1}, {}, "oxygen:" + str(action_sequence))
	if not planned.ok:
		return planned
	var result: Dictionary = survival.refill_oxygen(amount)
	if not result.ok:
		return result
	var paid: Dictionary = inventory.transact({"oxygen_cartridge": 1}, {}, "oxygen:" + str(action_sequence), "suit refill")
	if not paid.ok:
		return paid
	consumable_ledger.oxygen_discarded_mol = float(consumable_ledger.oxygen_discarded_mol) + SURVIVAL.MAX_OXYGEN_MOL - amount
	return VALUES.receipt(true, "", {"message": "Suit oxygen restored.", "added_mol": amount, "unused_cartridge_mol": SURVIVAL.MAX_OXYGEN_MOL - amount})

func _replace_battery() -> Dictionary:
	if inventory.count("battery") < 1:
		return VALUES.receipt(false, "No spare battery")
	var planned: Dictionary = inventory.preflight({"battery": 1}, {}, "battery:" + str(action_sequence))
	if not planned.ok:
		return planned
	var discarded: float = float(survival.state.battery_j)
	var result: Dictionary = survival.replace_battery()
	if not result.ok:
		return result
	var paid: Dictionary = inventory.transact({"battery": 1}, {}, "battery:" + str(action_sequence), "suit battery replacement")
	if not paid.ok:
		return paid
	consumable_ledger.battery_discarded_j = float(consumable_ledger.battery_discarded_j) + discarded
	return VALUES.receipt(true, "", {"message": "Suit power restored.", "added_j": result.added_j})

func _refill_coolant() -> Dictionary:
	if str(player.sector_id) != _role("coolant_gallery") or not knowledge.has("coolant_route"):
		return VALUES.receipt(false, "Use the identified local coolant service port")
	if inventory.count("coolant_canister") < 1:
		return VALUES.receipt(false, "No sealed coolant supply")
	var planned: Dictionary = inventory.preflight({"coolant_canister": 1}, {}, "coolant:" + str(action_sequence))
	if not planned.ok:
		return planned
	# Each expedition canister carries 20 kg; the simulation validates capacity.
	var accepted: Dictionary = _submit({"action": "refill_coolant", "target_id": "anchorage:coolant_reservoir", "mass_kg": 20.0, "temperature_k": 293.15}, "player:explorer")
	if not accepted.ok:
		return accepted
	var paid: Dictionary = inventory.transact({"coolant_canister": 1}, {}, "coolant:" + str(action_sequence), "finite coolant resupply")
	if not paid.ok:
		return paid
	consumable_ledger.coolant_supplied_kg = float(consumable_ledger.coolant_supplied_kg) + 20.0
	return VALUES.receipt(true, "", {"message": "Transferred a finite 20 kg coolant supply.", "infrastructure_receipt": accepted})

func _repair_suit() -> Dictionary:
	if float(survival.state.suit_integrity) >= 1.0 or inventory.count("sealant") < 1:
		return VALUES.receipt(false, "An actual suit leak and a seal patch are required")
	var paid: Dictionary = inventory.transact({"sealant": 1}, {}, "suit:" + str(action_sequence), "suit seal repair")
	if paid.ok:
		survival.state.suit_integrity = 1.0
		paid.message = "Suit seal repaired."
	return paid

func _treat_injury() -> Dictionary:
	if float(survival.state.health) >= 100.0 or inventory.count("medkit") < 1:
		return VALUES.receipt(false, "A treatable injury and a field dressing are required")
	var paid: Dictionary = inventory.transact({"medkit": 1}, {}, "medical:" + str(action_sequence), "field treatment")
	if paid.ok:
		survival.state.health = minf(float(survival.state.health) + 25.0, 100.0)
		paid.message = "Injury stabilized; environmental exposure remains active."
	return paid

func _autonomy_command(command: Dictionary) -> Dictionary:
	var source: String = str(command.get("source_id", "robot"))
	var result: Dictionary = _submit(command, source)
	if result.ok:
		_update_cached_command(command)
	return result

func _submit(command: Dictionary, source_id: String) -> Dictionary:
	if not _bridge.is_valid():
		return VALUES.receipt(false, "Infrastructure command bridge is unavailable")
	var next_sequence: int = int(command_sequences.get(source_id, 0)) + 1
	var request: Dictionary = command.duplicate(true)
	request.source_id = source_id
	request.sequence = next_sequence
	request.expected_generation = int(_environment.get("generation", 0))
	command_sequences[source_id] = next_sequence
	var response: Variant = _bridge.call(request)
	if not response is Dictionary or not response.get("ok") is bool:
		return VALUES.receipt(false, "Infrastructure returned an invalid receipt")
	if response.has("generation") and VALUES.integer_count(response.generation):
		_environment.generation = int(response.generation)
	return response.duplicate(true)

func _update_cached_command(command: Dictionary) -> void:
	var target: String = str(command.get("target_id", ""))
	match str(command.get("action", "")):
		"repair_machine":
			if _environment.get("machines", {}).has(target):
				_environment.machines[target].damaged = false
		"reset_machine":
			if _environment.get("machines", {}).has(target):
				_environment.machines[target].tripped = false
		"set_machine":
			if _environment.get("machines", {}).has(target):
				_environment.machines[target].enabled = bool(command.get("enabled", false))
		"set_ventilator_target":
			if _environment.get("machines", {}).has(target):
				_environment.machines[target].target_compartment_id = str(command.get("target_compartment_id", ""))
		"repair_pipe":
			if _environment.get("pipes", {}).has(target):
				_environment.pipes[target].damaged = false
				_environment.pipes[target].leak_kg_s = 0.0
				_environment.pipes[target].leak_rate_kg_s = 0.0
		"set_power_link":
			if _environment.get("power_links", {}).has(target):
				_environment.power_links[target].closed = bool(command.get("closed", false))
		"set_breaker":
			if _environment.get("circuits", {}).has(target):
				_environment.circuits[target].breaker_closed = bool(command.get("closed", false))
		"repair_structure":
			if _environment.get("structures", {}).has(target):
				_environment.structures[target].integrity = 1.0

func available_actions(room_id: String = "") -> Array:
	var room: String = room_id if not room_id.is_empty() else str(player.sector_id)
	var local: bool = room == str(player.sector_id)
	var actions: Array = [_action("inspect", "Inspect compartment", "", local, "Telemetry requires local access", "Read pressure, oxygen, temperature, hazards and machinery.")]
	actions.append(_action("refill_oxygen", "Refill suit oxygen", "", local and inventory.count("oxygen_cartridge") > 0 and float(survival.state.oxygen_mol) < SURVIVAL.MAX_OXYGEN_MOL - 0.000001, "Requires a spare cartridge and available suit capacity", "Finite cartridge; unused gas is recorded as discarded."))
	actions.append(_action("replace_battery", "Replace suit battery", "", local and inventory.count("battery") > 0 and float(survival.state.battery_j) < SURVIVAL.MAX_BATTERY_J, "Requires a spare battery and a partially discharged cell", "Transfers finite stored energy; the removed cell is recorded."))
	actions.append(_action("repair_suit", "Patch suit seal", "", local and inventory.count("sealant") > 0 and float(survival.state.suit_integrity) < 1.0, "Requires an actual leak and seal patch", "Stops further oxygen loss from the suit."))
	actions.append(_action("treat_injury", "Apply field dressing", "", local and inventory.count("medkit") > 0 and float(survival.state.health) < 100.0, "Requires injury and a field dressing", "Stabilizes injury; underlying environment hazards remain."))
	for resource: Dictionary in world.get("resources", []):
		if str(resource.sector_id) == room:
			var required: String = str(resource.get("requires_knowledge", ""))
			actions.append(_action("salvage", "Recover " + str(resource.get("label", "salvage")), str(resource.id), local and not salvaged.has(resource.id) and (required.is_empty() or knowledge.has(required)), "Already recovered or identification is required", "Transfer the source inventory once, preserving item counts."))
	for discovery: Dictionary in world.get("discoveries", []):
		if str(discovery.sector_id) == room:
			if not discoveries.has(discovery.id):
				actions.append(_action("observe", "Observe " + str(discovery.get("label", "service evidence")), str(discovery.id), local, "Local access required", str(discovery.get("observation", ""))))
			else:
				var can_interpret: bool = not bool(discoveries[discovery.id].interpreted) and (str(discovery.get("knowledge_id", "")) != "vault_protocol" or knowledge.has("coolant_route"))
				actions.append(_action("decipher", "Interpret operating relationship", str(discovery.id), local and can_interpret, "Already understood or workshop service evidence is missing", "Knowledge unlocks an actual machine or traversal function."))
	for id: String in _environment.get("machines", {}):
		var machine: Dictionary = _environment.machines[id]
		if str(machine.get("compartment_id", machine.get("sector_id", ""))) == room:
			var machine_label: String = str(machine.get("label", "")).strip_edges()
			if machine_label.is_empty():
				machine_label = id.get_slice(":", id.get_slice_count(":") - 1).replace("_", " ").capitalize()
			actions.append(_action("diagnose", "Diagnose " + machine_label, id, local, "Local access required", "Identify actual power, damage and thermal state."))
	if room == _role("switchroom"):
		actions.append(_action("replace_fuse", "Replace generator fuse", "anchorage:generator", local and diagnosed.has("anchorage:generator") and inventory.can_pay({"fuse": 1}) and bool(_environment.get("machines", {}).get("anchorage:generator", {}).get("damaged", true)), "Diagnose the generator and recover a service fuse", "Restore the damaged generator component."))
		actions.append(_action("isolate_generator", "Isolate overheated generator", "anchorage:generator", local, "Local access required", "Disconnect the hot source so the reserve circuit can run the coolant pump."))
		actions.append(_action("reroute_power", "Tie reserve battery to service bus", "anchorage:bus_tie", local and knowledge.has("coolant_route"), "Identify the service bus routing first", "Uses the finite reserve cell. Close the service breaker to power the priority coolant pump."))
		actions.append(_action("reset_thermal_trip", "Reset generator thermal latch", "anchorage:generator", local, "Local access required", "Only succeeds after the generator has cooled below its reset threshold."))
		actions.append(_action("reset_breaker", "Close service breaker", "anchorage:service_bus", local, "Local access required", "Reconnect power; an uncorrected thermal fault can trip it again."))
		actions.append(_action("restart_generator", "Enable generator", "anchorage:generator", local, "Local access required", "Re-enable an isolated generator after correcting the heat fault."))
	if room in [_role("switchroom"), _role("refuge")]:
		var plant_destination: String = str(_environment.get("machines", {}).get("anchorage:ventilator", {}).get("target_compartment_id", _role("refuge")))
		actions.append(_action("restore_ventilation", "Enable atmosphere plant", "anchorage:ventilator", local and knowledge.has("coolant_route"), "Read the workshop service diagram", "Current destination: " + _room_label(plant_destination) + ". Power and finite gas reserves still constrain operation."))
		actions.append(_action("supply_refuge", "Route atmosphere supply to refuge", "anchorage:ventilator", local and knowledge.has("coolant_route"), "Identify the service network first", "Select the refuge pressure boundary; uses the existing finite gas reserve."))
		actions.append(_action("supply_archive", "Route atmosphere supply to archive", "anchorage:ventilator", local and knowledge.has("coolant_route"), "Identify the service network first", "Select the archive pressure boundary; isolating hatches preserves the reserve."))
	if room == _role("coolant_gallery"):
		var pipe: Dictionary = _environment.get("pipes", {}).get("anchorage:coolant_return", {})
		actions.append(_action("refill_coolant", "Transfer reserve coolant", "anchorage:coolant_reservoir", local and knowledge.has("coolant_route") and inventory.count("coolant_canister") > 0, "Requires identified service port and sealed coolant supply", "Transfer 20 kg from a finite canister; the reservoir must have room."))
		var leaking: bool = bool(pipe.get("damaged", float(pipe.get("leak_kg_s", pipe.get("leak_rate_kg_s", 1.0))) > 0.0))
		actions.append(_action("repair_coolant", "Sleeve the coolant return", "anchorage:coolant_return", local and knowledge.has("coolant_route") and inventory.can_pay({"coolant_patch": 1}) and leaking, "Identify the circuit and recover a pipe sleeve from the bypass", "Stop a real coolant leak before heat rejection is lost."))
	if room == _role("scar"):
		actions.append(_action("patch_breach", "Patch structural breach", "anchorage:scar_structure", local and inventory.can_pay({"sealant": 1, "metal": 1}), "A seal patch and usable alloy are required", "Seal the pressure boundary; atmosphere is conserved, not instantly restored."))
	if room == _role("machine_vault"):
		actions.append(_action("authenticate_security", "Present recovered service cadence", "", local and knowledge.has("vault_protocol"), "Interpret the archive interlock", "Convince the local obsolete defence that this is authorized servicing."))
	for slot_id: String in construction.slots:
		if str(construction.slots[slot_id].sector_id) == room:
			var slot: Dictionary = construction.slots[slot_id]
			var mount_label: String = str(slot.get("label", "")).strip_edges()
			if mount_label.is_empty():
				mount_label = slot_id.get_slice(":", slot_id.get_slice_count(":") - 1).replace("_", " ").capitalize()
			if construction.placements.has(slot_id):
				var entity: Dictionary = construction.placements[slot_id]
				if entity.kind == "storage":
					actions.append(_action("store_items", "Cache recovered equipment · " + mount_label, slot_id, local, "Local cache access required", "Moves carried alloy, couplers and data cores into this persistent cache; retains repair and survival supplies."))
					actions.append(_action("retrieve_items", "Retrieve cached equipment · " + mount_label, slot_id, local and not entity.state.stored_items.is_empty(), "The local cache is empty", "Transfers available cache contents back into carried inventory."))
				if entity.kind == "beacon":
					var enable: bool = not bool(entity.state.enabled)
					actions.append(_action("set_beacon", ("Enable service beacon" if enable else "Isolate service beacon") + " · " + mount_label, slot_id, local and (not enable or float(entity.state.battery_j) > 0.0), "Local access and battery energy required", "The 2 W sensor broadcasts actual local hazards to the survivor.", {"enabled": enable}))
			for recipe: String in slot.allowed:
				if recipe == "shelter":
					var safe: bool = _habitable(_room_state(room)) and float(safe_dwell_s.get(room, 0.0)) >= SAFE_DWELL_SECONDS
					var compatible: bool = not construction.placements.has(slot_id) or construction.placements[slot_id].kind == "shelter"
					actions.append(_action("establish_refuge", "Establish survey shelter · " + mount_label, slot_id, local and compatible and safe and not safe_compartments.has(room) and (construction.placements.has(slot_id) or inventory.can_pay(CONSTRUCTION.RECIPES.shelter.cost)), "Requires a free shelter mount, 30 seconds of safe atmosphere and shelter materials", "Create a persistent foothold at the surveyed mounting point."))
				elif CONSTRUCTION.RECIPES.has(recipe) and not construction.placements.has(slot_id):
					var checked: Dictionary = construction.check_placement(recipe, slot_id, room, knowledge, _room_state(room))
					var can_build: bool = local and checked.ok and inventory.can_pay(CONSTRUCTION.RECIPES[recipe].cost)
					actions.append(_action("construct", "Construct " + str(CONSTRUCTION.RECIPES[recipe].label) + " · " + mount_label, slot_id, can_build, "Requires compatible knowledge, resources and an unused mounting point", "Uses resources to place a persistent functional module.", {"recipe": recipe}))
	return actions

func status() -> Dictionary:
	return {
		"sector_id": player.sector_id, "sector_label": _room_label(str(player.sector_id)),
		"survival": survival.state.duplicate(true), "difficulty": survival.difficulty,
		"inventory": inventory.items.duplicate(true), "inventory_mass_kg": inventory.mass_kg(),
		"knowledge": knowledge.keys(), "visited": visited.keys(), "time_s": time_s,
		"warnings": survival.warnings(_room_state(str(player.sector_id))),
		"objective": _objective(), "safe_dwell_s": float(safe_dwell_s.get(str(player.sector_id), 0.0))
	}

func _objective() -> String:
	if not knowledge.has("coolant_route"):
		return "Survey the workshop and interpret its service markings."
	if not salvaged.has("anchorage:workshop_salvage"):
		return "Recover the workshop's generator fuse and useful alloy."
	if not salvaged.has("anchorage:bypass_salvage"):
		return "Explore the service bypass for a coolant sleeve."
	if bool(_environment.get("machines", {}).get("anchorage:generator", {}).get("damaged", true)):
		return "Diagnose the generator in the switchroom and replace its failed fuse."
	if not knowledge.has("vault_protocol"):
		return "Repair the coolant return, restore power, then interpret the archive interlock."
	if not salvaged.has("anchorage:vault_salvage"):
		return "Use the recovered service cadence to enter and salvage the machine vault."
	if safe_compartments.is_empty():
		return "Restore a breathable compartment and build a survey shelter."
	return "Foothold established. Save, explore another route, and resume from the same physical state."

func snapshot() -> Dictionary:
	return {
		"schema_version": 1, "player": player.duplicate(true), "inventory": inventory.snapshot(),
		"survival": survival.snapshot(), "autonomy": autonomy.snapshot(), "construction": construction.snapshot(),
		"damage": damage_adapter.snapshot(), "knowledge": knowledge.duplicate(true),
		"discoveries": discoveries.duplicate(true), "salvaged": salvaged.duplicate(true),
		"diagnosed": diagnosed.duplicate(true), "visited": visited.duplicate(true),
		"safe_dwell_s": safe_dwell_s.duplicate(true), "safe_compartments": safe_compartments.duplicate(true),
		"time_s": time_s, "generation": generation, "action_sequence": action_sequence,
		"command_sequences": command_sequences.duplicate(true), "event_sequence": event_sequence,
		"consumable_ledger": consumable_ledger.duplicate(true)
	}

func restore(data: Dictionary, source_world: Dictionary = {}) -> Dictionary:
	var restored_world: Dictionary = source_world if not source_world.is_empty() else world
	if not VALUES.json_value(data) or data.get("schema_version") != 1 or not data.get("player") is Dictionary:
		return VALUES.receipt(false, "Invalid expedition snapshot")
	if data.player.get("entity_id") != "player:explorer" or not VALUES.integer_count(data.player.get("generation")):
		return VALUES.receipt(false, "Invalid explorer identity")
	var rooms: Dictionary = {}
	for row: Dictionary in restored_world.get("graph", {}).get("compartments", []):
		rooms[str(row.id)] = true
	if not rooms.has(data.player.get("sector_id")):
		return VALUES.receipt(false, "Explorer sector content is unavailable")
	for key: String in ["knowledge", "discoveries", "salvaged", "diagnosed", "visited", "safe_dwell_s", "safe_compartments", "command_sequences", "consumable_ledger"]:
		if not data.get(key) is Dictionary:
			return VALUES.receipt(false, "Missing expedition state " + key)
	for key: String in ["generation", "action_sequence", "event_sequence"]:
		if not VALUES.integer_count(data.get(key)):
			return VALUES.receipt(false, "Invalid expedition sequence")
	if not VALUES.nonnegative(data.get("time_s")):
		return VALUES.receipt(false, "Invalid expedition time")
	if int(data.player.generation) > int(data.generation) or data.visited.get(data.player.sector_id) != true:
		return VALUES.receipt(false, "Explorer location history does not reconcile")
	for room_id: String in data.visited:
		if not rooms.has(room_id) or data.visited[room_id] != true:
			return VALUES.receipt(false, "Unknown visited sector")
	for room_id: String in data.safe_dwell_s:
		if not rooms.has(room_id) or not VALUES.nonnegative(data.safe_dwell_s[room_id]) or float(data.safe_dwell_s[room_id]) > minf(SAFE_DWELL_SECONDS, float(data.time_s)):
			return VALUES.receipt(false, "Invalid safety history")
	for source: String in data.command_sequences:
		if not VALUES.integer_count(data.command_sequences[source]):
			return VALUES.receipt(false, "Invalid infrastructure replay fence")
	for key: String in ["oxygen_discarded_mol", "battery_discarded_j", "coolant_supplied_kg"]:
		if not VALUES.nonnegative(data.consumable_ledger.get(key)):
			return VALUES.receipt(false, "Invalid consumable ledger")
	var resource_definitions: Dictionary = {}
	var discovery_definitions: Dictionary = {}
	for row: Dictionary in restored_world.get("resources", []):
		resource_definitions[str(row.id)] = row
	for row: Dictionary in restored_world.get("discoveries", []):
		discovery_definitions[str(row.id)] = row
	for id: String in data.salvaged:
		if not resource_definitions.has(id) or not data.salvaged[id] is Dictionary or not VALUES.equivalent(data.salvaged[id].get("items"), resource_definitions[id].get("items")):
			return VALUES.receipt(false, "Unavailable or changed salvage source")
	for id: String in data.discoveries:
		if not discovery_definitions.has(id) or not data.discoveries[id] is Dictionary or not VALUES.nonnegative(data.discoveries[id].get("observed_s")) or not data.discoveries[id].get("interpreted") is bool:
			return VALUES.receipt(false, "Invalid archaeological discovery")
		if float(data.discoveries[id].observed_s) > float(data.time_s):
			return VALUES.receipt(false, "Discovery occurred after the saved time")
	for key: String in data.knowledge:
		var entry: Variant = data.knowledge[key]
		if not entry is Dictionary or not discovery_definitions.has(entry.get("discovery_id")):
			return VALUES.receipt(false, "Knowledge has no physical evidence")
		if discovery_definitions[entry.discovery_id].get("knowledge_id") != key or not data.discoveries.has(entry.discovery_id) or not bool(data.discoveries[entry.discovery_id].interpreted):
			return VALUES.receipt(false, "Knowledge progression mismatch")
		if not VALUES.nonnegative(entry.get("observed_s")) or float(entry.observed_s) > float(data.time_s):
			return VALUES.receipt(false, "Invalid knowledge chronology")
	for id: String in data.diagnosed:
		var record: Variant = data.diagnosed[id]
		if id.is_empty() or not record is Dictionary or not VALUES.nonnegative(record.get("time_s")) or float(record.time_s) > float(data.time_s) or not record.get("faults") is Array:
			return VALUES.receipt(false, "Invalid machinery inspection history")
		for fault: Variant in record.faults:
			if not fault is String:
				return VALUES.receipt(false, "Invalid machinery diagnostic")
	var staged_inventory: RefCounted = ACCOUNT.new()
	var staged_survival: RefCounted = SURVIVAL.new()
	var staged_autonomy: RefCounted = AUTONOMY.new()
	var staged_construction: RefCounted = CONSTRUCTION.new()
	var staged_damage: RefCounted = DAMAGE.new()
	for key: String in ["inventory", "survival", "autonomy", "construction", "damage"]:
		if not data.get(key) is Dictionary:
			return VALUES.receipt(false, "Missing model state " + key)
	var result: Dictionary = staged_inventory.restore(data.inventory)
	if not result.ok:
		return result
	result = staged_survival.restore(data.survival)
	if not result.ok:
		return result
	result = staged_autonomy.restore(data.autonomy, restored_world)
	if not result.ok:
		return result
	result = staged_construction.restore(data.construction, restored_world)
	if not result.ok:
		return result
	result = staged_damage.restore(data.damage)
	if not result.ok:
		return result
	if absf(float(staged_survival.state.elapsed_s) - float(data.time_s)) > 0.000001 or absf(staged_autonomy.elapsed_s - float(data.time_s)) > 0.000001:
		return VALUES.receipt(false, "Gameplay, survival and autonomous clocks disagree")
	if staged_damage.last_tick > int(floor(float(data.time_s) * 60.0)):
		return VALUES.receipt(false, "Physical impact history extends beyond the saved gameplay clock")
	result = _validate_resource_sources(data, resource_definitions, staged_inventory, staged_construction, staged_survival)
	if not result.ok:
		return result
	for id: String in data.salvaged:
		if not staged_inventory.transactions.has("salvage:" + id):
			return VALUES.receipt(false, "Salvage has no inventory receipt")
	for slot_id: String in staged_construction.placements:
		if not staged_inventory.transactions.has(staged_construction.placements[slot_id].state.transaction_id):
			return VALUES.receipt(false, "Construction has no inventory receipt")
	for room_id: String in data.safe_compartments:
		var record: Variant = data.safe_compartments[room_id]
		if not rooms.has(room_id) or not record is Dictionary or not staged_construction.placements.has(record.get("slot_id")) or not record.get("currently_safe") is bool or not VALUES.nonnegative(record.get("established_s")):
			return VALUES.receipt(false, "Invalid safe habitat record")
		var shelter: Dictionary = staged_construction.placements[record.slot_id]
		if shelter.sector_id != room_id or shelter.kind != "shelter":
			return VALUES.receipt(false, "Safe habitat lacks its shelter")
		if float(record.established_s) > float(data.time_s):
			return VALUES.receipt(false, "Shelter occurred after saved time")
	for actor: Dictionary in staged_autonomy.actors.values():
		if actor.kind == "security" and bool(actor.authorized_player) and not data.knowledge.has("vault_protocol"):
			return VALUES.receipt(false, "Defence authorization has no learned service protocol")
	world = restored_world.duplicate(true)
	player = data.player.duplicate(true)
	inventory = staged_inventory
	survival = staged_survival
	autonomy = staged_autonomy
	construction = staged_construction
	damage_adapter = staged_damage
	knowledge = data.knowledge.duplicate(true)
	discoveries = data.discoveries.duplicate(true)
	salvaged = data.salvaged.duplicate(true)
	diagnosed = data.diagnosed.duplicate(true)
	visited = data.visited.duplicate(true)
	safe_dwell_s = data.safe_dwell_s.duplicate(true)
	safe_compartments = data.safe_compartments.duplicate(true)
	command_sequences = data.command_sequences.duplicate(true)
	time_s = float(data.time_s)
	generation = int(data.generation)
	action_sequence = int(data.action_sequence)
	event_sequence = int(data.event_sequence)
	consumable_ledger = data.consumable_ledger.duplicate(true)
	events.clear()
	physical_requests.clear()
	_environment.clear()
	_bridge = Callable()
	_busy = false
	return VALUES.receipt(true)

func _validate_resource_sources(data: Dictionary, sources: Dictionary, account: RefCounted, buildings: RefCounted, suit: RefCounted) -> Dictionary:
	var consumed_oxygen: int = 0
	var consumed_batteries: int = 0
	var consumed_coolant: int = 0
	var stored_balances: Dictionary = {}
	for entry: Dictionary in account.ledger:
		var id: String = str(entry.id)
		var expected_debit: Dictionary = {}
		var expected_credit: Dictionary = {}
		if id == "initial":
			expected_credit = PROVISIONING
		elif id.begins_with("salvage:"):
			var source_id: String = id.trim_prefix("salvage:")
			if not sources.has(source_id) or not data.salvaged.has(source_id):
				return VALUES.receipt(false, "Inventory credit has no recovered physical source")
			expected_credit = sources[source_id].items
		elif id.begins_with("construct:"):
			var slot_id: String = id.trim_prefix("construct:")
			if not buildings.placements.has(slot_id):
				return VALUES.receipt(false, "Construction payment has no placed entity")
			expected_debit = CONSTRUCTION.RECIPES[buildings.placements[slot_id].kind].cost
		else:
			var parts: PackedStringArray = id.split(":")
			if parts.size() < 2 or not str(parts[1]).is_valid_int() or int(parts[1]) <= 0 or int(parts[1]) > int(data.action_sequence):
				return VALUES.receipt(false, "Inventory transaction has an invalid action sequence")
			match str(parts[0]):
				"action":
					if parts.size() < 5:
						return VALUES.receipt(false, "Invalid infrastructure transaction")
					var key: String = str(parts[2]) + "|" + ":".join(parts.slice(3))
					if not INFRASTRUCTURE_COSTS.has(key):
						return VALUES.receipt(false, "Unknown infrastructure resource transaction")
					expected_debit = INFRASTRUCTURE_COSTS[key]
				"oxygen":
					expected_debit = {"oxygen_cartridge": 1}
					consumed_oxygen += 1
				"battery":
					expected_debit = {"battery": 1}
					consumed_batteries += 1
				"coolant":
					expected_debit = {"coolant_canister": 1}
					consumed_coolant += 1
				"suit":
					expected_debit = {"sealant": 1}
				"medical":
					expected_debit = {"medkit": 1}
				"store", "retrieve":
					var slot_id: String = ":".join(parts.slice(2))
					if not buildings.placements.has(slot_id) or buildings.placements[slot_id].kind != "storage":
						return VALUES.receipt(false, "Inventory transfer has no physical cache")
					if not stored_balances.has(slot_id):
						stored_balances[slot_id] = {}
					var depositing: bool = parts[0] == "store"
					var amounts: Dictionary = entry.debit if depositing else entry.credit
					for item: String in amounts:
						stored_balances[slot_id][item] = int(stored_balances[slot_id].get(item, 0)) + int(amounts[item]) * (1 if depositing else -1)
						if int(stored_balances[slot_id][item]) < 0:
							return VALUES.receipt(false, "Cache withdrawal precedes its physical deposit")
					if depositing:
						expected_debit = amounts
					else:
						expected_credit = amounts
				_:
					return VALUES.receipt(false, "Unknown inventory source or sink")
		if not VALUES.equivalent(entry.debit, expected_debit) or not VALUES.equivalent(entry.credit, expected_credit):
			return VALUES.receipt(false, "Inventory transaction disagrees with its physical source or recipe")
	for slot_id: String in buildings.placements:
		var entity: Dictionary = buildings.placements[slot_id]
		if entity.kind == "storage":
			var expected: Dictionary = stored_balances.get(slot_id, {})
			for item: String in ACCOUNT.CATALOG:
				if int(expected.get(item, 0)) != int(entity.state.stored_items.get(item, 0)):
					return VALUES.receipt(false, "Cache contents disagree with transfer journal")
	var oxygen_accounted: float = float(suit.ledger.oxygen_added_mol) + float(data.consumable_ledger.oxygen_discarded_mol)
	var battery_accounted: float = float(suit.ledger.battery_added_j) + float(data.consumable_ledger.battery_discarded_j)
	if absf(oxygen_accounted - consumed_oxygen * SURVIVAL.MAX_OXYGEN_MOL) > 0.000001 or absf(battery_accounted - consumed_batteries * SURVIVAL.MAX_BATTERY_J) > 0.001 or absf(float(data.consumable_ledger.coolant_supplied_kg) - consumed_coolant * 20.0) > 0.000001:
		return VALUES.receipt(false, "Consumable source/sink ledger does not reconcile")
	return VALUES.receipt(true)

func take_events() -> Array:
	var result: Array = events.duplicate(true)
	events.clear()
	return result

func take_physical_requests() -> Array:
	var result: Array = physical_requests.duplicate(true)
	physical_requests.clear()
	return result

func _action(id: String, label: String, target: String, enabled: bool, reason: String, description: String, params: Dictionary = {}) -> Dictionary:
	return {"id": id, "label": label, "target_id": target, "enabled": enabled, "reason": "" if enabled else reason, "description": description, "params": params.duplicate(true)}

func _definition(group: String, id: String) -> Dictionary:
	for row: Dictionary in world.get(group, []):
		if str(row.id) == id:
			return row
	return {}

func _room_state(id: String) -> Dictionary:
	return _environment.get("compartments", {}).get(id, {})

func _role(alias: String) -> String:
	return str(world.get("roles", {}).get(alias, "anchorage:" + alias))

func _room_label(id: String) -> String:
	var sectors: Variant = world.get("sectors", [])
	if sectors is Dictionary:
		return str(sectors.get(id, {}).get("label", id))
	for sector: Dictionary in sectors:
		if str(sector.get("id", sector.get("sector_id", ""))) == id:
			return str(sector.get("label", id))
	return id

func _habitable(room: Dictionary) -> bool:
	return float(room.get("pressure_pa", 0.0)) >= 50000.0 and float(room.get("oxygen_partial_pa", 0.0)) >= 16000.0 and float(room.get("temperature_k", 0.0)) >= 275.0 and float(room.get("temperature_k", 0.0)) <= 310.0 and float(room.get("radiation_sv_s", 0.0)) <= 0.000001 and float(room.get("fire_w", 0.0)) <= 0.0

func _emit(kind: String, message: String, details: Dictionary = {}) -> void:
	events.append(_stamp_event({"schema_version": 1, "event_type": kind, "entity_id": "player:explorer", "generation": generation, "time_s": time_s, "message": message, "payload": details.duplicate(true)}))
	_trim_events()

func _stamp_event(source: Dictionary) -> Dictionary:
	var event: Dictionary = source.duplicate(true)
	event_sequence += 1
	event.schema_version = 1
	event.tick = int(floor(float(event.get("time_s", time_s)) * 60.0))
	event.sequence = event_sequence
	if not event.has("generation"):
		event.generation = generation
	if event.get("event_type") == "physical_attack_request":
		# Aiming intent must not become a delayed shot after a queue stall.
		event.payload["request_sequence"] = event_sequence
		event.payload["expires_tick"] = int(event.tick) + 120
		event.payload["requires_physics_owner"] = true
	return event

func _trim_events() -> void:
	if events.size() > 200:
		events = events.slice(events.size() - 200)
