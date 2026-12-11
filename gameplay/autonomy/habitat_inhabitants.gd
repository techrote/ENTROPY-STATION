extends RefCounted
## Local observations and finite resources drive representative inhabitants.
## Never owns a rigid body. Attack and movement requests are integration outputs.
const VALUES = preload("res://gameplay/habitat/habitat_values.gd")
var actors: Dictionary = {}
var world: Dictionary = {}
var elapsed_s: float = 0.0
var events: Array = []
var physics_requests: Array = []

func setup(source_world: Dictionary) -> Dictionary:
	var staged: Dictionary = {}
	var room_ids: Dictionary = {}
	for room: Dictionary in source_world.get("graph", {}).get("compartments", []):
		room_ids[str(room.id)] = true
	for row: Variant in source_world.get("inhabitants", []):
		if not row is Dictionary or not row.get("id") is String or not row.get("sector_id") is String:
			return VALUES.receipt(false, "Invalid inhabitant definition")
		var id: String = row.id
		var kind: String = str(row.get("kind", ""))
		if id.is_empty() or staged.has(id) or kind not in ["survivor", "maintenance_robot", "security"] or not room_ids.has(row.sector_id):
			return VALUES.receipt(false, "Duplicate or unsupported inhabitant")
		staged[id] = {
			"id": id, "kind": kind, "sector_id": row.sector_id,
			"label": row.get("label", kind), "health": 100.0,
			"energy_j": 360000.0 if kind == "maintenance_robot" else 0.0,
			"repair_parts": 1 if kind == "maintenance_robot" else 0,
			"goal": "observe", "move_cooldown_s": 0.0, "attack_cooldown_s": 0.0,
			"last_seen_player_sector": "", "memory_remaining_s": 0.0,
			"authorized_player": false, "observations": {}, "repairs": 0
		}
	world = source_world.duplicate(true)
	actors = staged
	elapsed_s = 0.0
	events.clear()
	physics_requests.clear()
	return VALUES.receipt(true)

func advance(delta_s: float, environment: Dictionary, player_sector: String, bridge: Callable = Callable()) -> Dictionary:
	if not is_finite(delta_s) or delta_s < 0.0 or delta_s > 60.0:
		return VALUES.receipt(false, "Autonomy update must be between 0 and 60 seconds")
	var remaining: float = delta_s
	while remaining > 0.000000001:
		var dt: float = minf(remaining, 1.0)
		elapsed_s += dt
		var ids: Array = actors.keys()
		ids.sort()
		for id: String in ids:
			var actor: Dictionary = actors[id]
			actor.move_cooldown_s = maxf(float(actor.move_cooldown_s) - dt, 0.0)
			actor.attack_cooldown_s = maxf(float(actor.attack_cooldown_s) - dt, 0.0)
			actor.memory_remaining_s = maxf(float(actor.memory_remaining_s) - dt, 0.0)
			_observe(actor, environment)
			match str(actor.kind):
				"survivor":
					_survivor(actor, environment, dt)
				"maintenance_robot":
					_robot(actor, environment, dt, bridge)
				"security":
					_security(actor, environment, player_sector)
		remaining -= dt
	return VALUES.receipt(true, "", {"actor_count": actors.size()})

func _observe(actor: Dictionary, environment: Dictionary) -> void:
	# Only own room and directly connected open hatches are visually observed.
	var visible: Array = [str(actor.sector_id)]
	for edge: Dictionary in _edges_from(str(actor.sector_id)):
		if _edge_open(edge, environment):
			visible.append(_other(edge, str(actor.sector_id)))
	var rooms: Dictionary = environment.get("compartments", {})
	for room: String in visible:
		if rooms.has(room):
			actor.observations[room] = {"observed_s": elapsed_s, "environment": rooms[room].duplicate(true)}
	# A constructed, battery-powered service beacon is an explicit radio sensor.
	# Only the survivor uses its authenticated reports; hostile vision is unchanged.
	if actor.kind == "survivor":
		for report: Dictionary in environment.get("beacon_reports", {}).values():
			var reported_room: String = str(report.get("sector_id", ""))
			if rooms.has(reported_room) and report.get("environment") is Dictionary:
				actor.observations[reported_room] = {"observed_s": elapsed_s, "environment": report.environment.duplicate(true), "source_id": str(report.get("source_id", ""))}
	# Room observations expire; remembered paths remain a map, not live sensors.
	for room: String in actor.observations.keys():
		if elapsed_s - float(actor.observations[room].observed_s) > 30.0:
			actor.observations.erase(room)

func _survivor(actor: Dictionary, environment: Dictionary, dt: float) -> void:
	var rooms: Dictionary = environment.get("compartments", {})
	var current: Dictionary = rooms.get(str(actor.sector_id), {})
	var o2_pa: float = float(current.get("oxygen_partial_pa", 0.0))
	var risk: float = _risk(current)
	if o2_pa < 15000.0:
		actor.health = maxf(float(actor.health) - (1.0 - o2_pa / 15000.0) * 0.08 * dt, 0.0)
	actor.goal = "seek_breathable_shelter" if risk > 0.5 else "recover_and_survey"
	if float(actor.health) <= 0.0 or float(actor.move_cooldown_s) > 0.0:
		return
	var target: String = str(actor.sector_id)
	var best_risk: float = risk
	for edge: Dictionary in _edges_from(str(actor.sector_id)):
		if not _edge_open(edge, environment):
			continue
		var other: String = _other(edge, str(actor.sector_id))
		if not actor.observations.has(other):
			continue
		var candidate: float = _risk(actor.observations[other].environment)
		if candidate + 0.1 < best_risk:
			target = other
			best_risk = candidate
	if target == str(actor.sector_id):
		var reports: Dictionary = environment.get("beacon_reports", {})
		var report_ids: Array = reports.keys()
		report_ids.sort()
		for report_id: String in report_ids:
			var destination: String = str(reports[report_id].get("sector_id", ""))
			if destination == str(actor.sector_id) or not actor.observations.has(destination) or _risk(actor.observations[destination].environment) > 0.5:
				continue
			var next_step: String = _mapped_next_step(str(actor.sector_id), destination)
			if next_step.is_empty() or not _adjacent_open(str(actor.sector_id), next_step, environment) or not actor.observations.has(next_step):
				continue
			if _risk(actor.observations[next_step].environment) <= maxf(risk, 0.6):
				target = next_step
				best_risk = _risk(actor.observations[next_step].environment)
				actor.goal = "follow_powered_service_beacon"
				break
	if target != str(actor.sector_id):
		_move(actor, target, "hazard_evacuation")
		if actor.goal != "follow_powered_service_beacon":
			actor.goal = "recover_and_survey" if best_risk <= 0.5 else "seek_breathable_shelter"

func _mapped_next_step(source: String, target: String) -> String:
	# Static route knowledge is distinct from live door/hazard observation.
	# Each immediate hop is checked against locally observed state by the caller.
	var queue: Array = [source]
	var previous: Dictionary = {source: ""}
	while not queue.is_empty():
		var room: String = str(queue.pop_front())
		if room == target:
			break
		for edge: Dictionary in _edges_from(room):
			var other: String = _other(edge, room)
			if not previous.has(other):
				previous[other] = room
				queue.append(other)
	if not previous.has(target):
		return ""
	var step: String = target
	while str(previous.get(step, "")) != source and not str(previous.get(step, "")).is_empty():
		step = str(previous[step])
	return step if str(previous.get(step, "")) == source else ""

func _robot(actor: Dictionary, environment: Dictionary, dt: float, bridge: Callable) -> void:
	actor.energy_j = maxf(float(actor.energy_j) - 8.0 * dt, 0.0)
	if float(actor.energy_j) <= 0.0:
		actor.goal = "power_reserve_exhausted"
		return
	actor.goal = "inspect_local_infrastructure"
	var machines: Dictionary = environment.get("machines", {})
	var ids: Array = machines.keys()
	ids.sort()
	for id: String in ids:
		var machine: Dictionary = machines[id]
		var room: String = str(machine.get("compartment_id", machine.get("sector_id", "")))
		if room != str(actor.sector_id) and not actor.observations.has(room):
			continue
		var damaged: bool = bool(machine.get("damaged", false))
		var overheated: bool = bool(machine.get("overheated", false)) or float(machine.get("temperature_k", 293.15)) > float(machine.get("trip_temperature_k", 360.0))
		if not damaged and not overheated:
			continue
		actor.goal = "isolate_heat_fault" if overheated else "repair_local_machine"
		if room != str(actor.sector_id):
			if float(actor.move_cooldown_s) <= 0.0 and _adjacent_open(str(actor.sector_id), room, environment):
				_move(actor, room, "inspect_fault")
			return
		# A robot cannot invent replacement fuses or repair a failed coolant pipe.
		var kind: String = str(machine.get("kind", machine.get("type", "")))
		if damaged and kind in ["pump", "ventilator", "coolant_pump"] and int(actor.repair_parts) > 0 and bridge.is_valid():
			var receipt: Variant = bridge.call({"action": "repair_machine", "target_id": id, "source_id": str(actor.id)})
			if receipt is Dictionary and bool(receipt.get("ok", false)):
				actor.repair_parts = int(actor.repair_parts) - 1
				actor.repairs = int(actor.repairs) + 1
				events.append({"event_type": "robot_repair", "entity_id": actor.id, "payload": {"machine_id": id, "parts_used": 1}, "time_s": elapsed_s})
		elif overheated and bool(machine.get("enabled", false)) and bridge.is_valid():
			var receipt: Variant = bridge.call({"action": "set_machine", "target_id": id, "enabled": false, "source_id": str(actor.id)})
			if receipt is Dictionary and bool(receipt.get("ok", false)):
				events.append({"event_type": "robot_isolation", "entity_id": actor.id, "payload": {"machine_id": id}, "time_s": elapsed_s})
		else:
			actor.goal = "request_specialist_component"
		return

func _security(actor: Dictionary, environment: Dictionary, player_sector: String) -> void:
	if bool(actor.authorized_player):
		actor.goal = "recognized_service_access"
		actor.last_seen_player_sector = ""
		return
	var visible: bool = player_sector == str(actor.sector_id) or _adjacent_open(str(actor.sector_id), player_sector, environment)
	if visible:
		actor.last_seen_player_sector = player_sector
		actor.memory_remaining_s = 6.0
		actor.goal = "challenge_unrecognized_intruder"
	elif float(actor.memory_remaining_s) <= 0.0:
		actor.last_seen_player_sector = ""
		actor.goal = "watch_local_threshold"
	else:
		actor.goal = "investigate_last_observation"
	# Fixed obsolete defence emits requests only for a locally visible target.
	# Mission 001 must prove trajectory/impact before player damage is applied.
	if visible and player_sector == str(actor.sector_id) and float(actor.attack_cooldown_s) <= 0.0:
		actor.attack_cooldown_s = 5.0
		var request: Dictionary = {
			"schema_version": 1, "event_type": "physical_attack_request",
			"entity_id": actor.id, "target_entity_id": "player:explorer",
			"sector_id": actor.sector_id, "payload": {"kind": "defence_pulse", "energy_j": 35.0, "requires_line_of_sight": true},
			"time_s": elapsed_s
		}
		physics_requests.append(request)
		events.append({"event_type": "security_warning", "entity_id": actor.id, "payload": {"sector_id": player_sector}, "time_s": elapsed_s})

func authorize_security(sector_id: String) -> Dictionary:
	var changed: int = 0
	for id: String in actors:
		var actor: Dictionary = actors[id]
		if str(actor.kind) == "security" and str(actor.sector_id) == sector_id:
			actor.authorized_player = true
			actor.goal = "recognized_service_access"
			changed += 1
	return VALUES.receipt(changed > 0, "" if changed > 0 else "No local defence interface")

func _move(actor: Dictionary, target: String, reason: String) -> void:
	var source: String = str(actor.sector_id)
	actor.sector_id = target
	actor.move_cooldown_s = 3.0
	events.append({"event_type": "inhabitant_moved", "entity_id": actor.id, "payload": {"from": source, "to": target, "reason": reason}, "time_s": elapsed_s})

func _risk(room: Dictionary) -> float:
	var oxygen_risk: float = maxf(16000.0 - float(room.get("oxygen_partial_pa", 0.0)), 0.0) / 16000.0
	var temperature: float = float(room.get("temperature_k", 260.0))
	var thermal_risk: float = (maxf(278.0 - temperature, 0.0) + maxf(temperature - 310.0, 0.0)) / 30.0
	return oxygen_risk * 2.0 + thermal_risk + float(room.get("radiation_sv_s", 0.0)) * 100000.0 + minf(float(room.get("fire_w", 0.0)) / 1000.0, 5.0)

func _edges_from(room: String) -> Array:
	var result: Array = []
	for edge: Variant in world.get("graph", {}).get("connections", []):
		if edge is Dictionary and (str(edge.get("a", "")) == room or str(edge.get("b", "")) == room) and str(edge.get("b", "")) != "vacuum":
			if world.has("traversal"):
				var found: bool = false
				for route: Dictionary in world.traversal:
					if str(route.get("connection_id", "")) == str(edge.id) and not bool(route.get("blocked", false)):
						found = true
						break
				if not found:
					continue
			result.append(edge)
	return result

func _other(edge: Dictionary, room: String) -> String:
	return str(edge.b) if str(edge.a) == room else str(edge.a)

func _edge_open(edge: Dictionary, environment: Dictionary) -> bool:
	var connections: Dictionary = environment.get("connections", {})
	var live: Dictionary = connections.get(str(edge.id), edge)
	return float(live.get("open_fraction", 0.0)) >= 0.9

func _adjacent_open(source: String, target: String, environment: Dictionary) -> bool:
	for edge: Dictionary in _edges_from(source):
		if _other(edge, source) == target and _edge_open(edge, environment):
			return true
	return false

func take_events() -> Array:
	var result: Array = events.duplicate(true)
	events.clear()
	return result

func take_physics_requests() -> Array:
	var result: Array = physics_requests.duplicate(true)
	physics_requests.clear()
	return result

func snapshot() -> Dictionary:
	return {"schema_version": 1, "elapsed_s": elapsed_s, "actors": actors.duplicate(true)}

func restore(data: Dictionary, source_world: Dictionary) -> Dictionary:
	if not VALUES.json_value(data) or data.get("schema_version") != 1 or not VALUES.nonnegative(data.get("elapsed_s")) or not data.get("actors") is Dictionary:
		return VALUES.receipt(false, "Invalid inhabitant snapshot")
	var expected: Dictionary = {}
	for row: Dictionary in source_world.get("inhabitants", []):
		expected[str(row.id)] = row
	if data.actors.size() != expected.size():
		return VALUES.receipt(false, "Inhabitant content mismatch")
	var rooms: Dictionary = {}
	for compartment: Dictionary in source_world.get("graph", {}).get("compartments", []):
		rooms[str(compartment.id)] = true
	for id: String in data.actors:
		var actor: Variant = data.actors[id]
		if not expected.has(id) or not actor is Dictionary or actor.get("id") != id or actor.get("kind") != expected[id].kind or not rooms.has(actor.get("sector_id")):
			return VALUES.receipt(false, "Invalid inhabitant identity")
		for field: String in ["health", "energy_j", "move_cooldown_s", "attack_cooldown_s", "memory_remaining_s"]:
			if not VALUES.nonnegative(actor.get(field)):
				return VALUES.receipt(false, "Invalid inhabitant state")
		for field: String in ["repair_parts", "repairs"]:
			if not VALUES.integer_count(actor.get(field)):
				return VALUES.receipt(false, "Invalid inhabitant inventory")
		if float(actor.health) > 100.0 or float(actor.energy_j) > 360000.0 or float(actor.move_cooldown_s) > 3.0 or float(actor.attack_cooldown_s) > 5.0 or float(actor.memory_remaining_s) > 6.0:
			return VALUES.receipt(false, "Inhabitant state exceeds capacity")
		var provisioned_parts: int = 1 if actor.kind == "maintenance_robot" else 0
		if int(actor.repair_parts) + int(actor.repairs) != provisioned_parts:
			return VALUES.receipt(false, "Robot repair supplies do not reconcile")
		if not actor.get("observations") is Dictionary or not actor.get("authorized_player") is bool or not actor.get("last_seen_player_sector") is String:
			return VALUES.receipt(false, "Invalid inhabitant memory")
		for observed: String in actor.observations:
			if not rooms.has(observed) or not actor.observations[observed] is Dictionary or not VALUES.nonnegative(actor.observations[observed].get("observed_s")) or not actor.observations[observed].get("environment") is Dictionary:
				return VALUES.receipt(false, "Invalid local observation")
			if float(actor.observations[observed].observed_s) > float(data.elapsed_s):
				return VALUES.receipt(false, "Inhabitant remembers a future observation")
			var observed_environment: Dictionary = actor.observations[observed].environment
			for field: String in ["pressure_pa", "oxygen_partial_pa", "temperature_k", "radiation_sv_s", "fire_w"]:
				if observed_environment.has(field) and not VALUES.nonnegative(observed_environment[field]):
					return VALUES.receipt(false, "Invalid observed environment")
	world = source_world.duplicate(true)
	actors = data.actors.duplicate(true)
	elapsed_s = float(data.elapsed_s)
	events.clear()
	physics_requests.clear()
	return VALUES.receipt(true)
