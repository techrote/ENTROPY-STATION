extends RefCounted
## Presentation residency and explicit reconciliation accounting.
## A sector leaving the screen does not freeze the physically connected graph.
const GENERATOR = preload("res://core/world/orbital_generator.gd")
const JSON_CONTRACT = preload("res://core/persistence/json_contract.gd")
const EPS: float = 0.0000001
var world_id: String = ""
var clock_s: float = 0.0
var generation: int = 0
var _focus: String = ""
var _resident: Array = []
var _records: Dictionary = {}
var _adjacency: Dictionary = {}
var _plans: Dictionary = {}
var _next_plan: int = 1

func configure(world: Dictionary) -> Dictionary:
	var check: Dictionary = GENERATOR.validate(world)
	if not check.ok:
		return check
	world_id = str(world.world_id)
	clock_s = 0.0
	generation = 0
	_records.clear()
	_adjacency.clear()
	_plans.clear()
	_resident.clear()
	_next_plan = 1
	for sector in world.sectors:
		_records[sector.id] = {"sector_id": sector.id, "simulated_until_s": 0.0, "generation": 0, "state": {}}
		_adjacency[sector.id] = []
	for edge in world.traversal:
		if not bool(edge.get("blocked", false)):
			_adjacency[edge.a].append(edge.b)
			_adjacency[edge.b].append(edge.a)
	return set_focus(str(world.start_sector_id))

func set_focus(sector_id: String, radius: int = 1) -> Dictionary:
	if not _records.has(sector_id):
		return {"ok": false, "reason": "unknown_sector"}
	if radius < 0 or radius > 8:
		return {"ok": false, "reason": "invalid_residency_radius"}
	var next_resident: Array = [sector_id]
	var frontier: Array = [sector_id]
	for ring in range(radius):
		var next_frontier: Array = []
		for id in frontier:
			for neighbor in _adjacency[id]:
				if not neighbor in next_resident:
					next_resident.append(neighbor)
					next_frontier.append(neighbor)
		frontier = next_frontier
	next_resident.sort()
	var activated: Array = []
	var retired: Array = []
	for id in next_resident:
		if not id in _resident:
			activated.append(id)
	for id in _resident:
		if not id in next_resident:
			retired.append(id)
	_focus = sector_id
	_resident = next_resident
	generation += 1
	return {"ok": true, "focus": _focus, "resident": _resident.duplicate(), "activated": activated, "retired": retired, "generation": generation, "physics_paused": false}

func resident_sectors() -> Array:
	return _resident.duplicate()

func advance_clock(delta_s: float) -> Dictionary:
	if not is_finite(delta_s) or delta_s < 0.0 or not is_finite(clock_s + delta_s):
		return {"ok": false, "reason": "invalid_elapsed_time"}
	clock_s += delta_s
	return {"ok": true, "clock_s": clock_s, "pending_elapsed_s": total_pending_elapsed_s()}

func cache_sector_state(sector_id: String, state: Dictionary, simulated_until_s: float) -> Dictionary:
	if not _records.has(sector_id):
		return {"ok": false, "reason": "unknown_sector"}
	if not is_finite(simulated_until_s) or simulated_until_s < float(_records[sector_id].simulated_until_s) - EPS or simulated_until_s > clock_s + EPS:
		return {"ok": false, "reason": "invalid_simulation_clock"}
	var check: Dictionary = JSON_CONTRACT.validate(state)
	if not check.ok:
		return check
	_records[sector_id].state = state.duplicate(true)
	_records[sector_id].simulated_until_s = minf(simulated_until_s, clock_s)
	_records[sector_id].generation = int(_records[sector_id].generation) + 1
	_plans.erase(sector_id)
	return {"ok": true, "sector_id": sector_id, "pending_elapsed_s": pending_elapsed_s(sector_id)}

func cached_sector(sector_id: String) -> Dictionary:
	if not _records.has(sector_id):
		return {}
	var result: Dictionary = _records[sector_id].duplicate(true)
	result["resident"] = sector_id in _resident
	result["pending_elapsed_s"] = pending_elapsed_s(sector_id)
	result["ready"] = pending_elapsed_s(sector_id) <= EPS
	return result

func pending_elapsed_s(sector_id: String) -> float:
	if not _records.has(sector_id):
		return -1.0
	return maxf(0.0, clock_s - float(_records[sector_id].simulated_until_s))

func total_pending_elapsed_s() -> float:
	var result: float = 0.0
	for id in _records:
		result += pending_elapsed_s(str(id))
	return result

func plan_reconciliation(sector_id: String, budget_s: float = 60.0, step_s: float = 1.0) -> Dictionary:
	if not _records.has(sector_id):
		return {"ok": false, "reason": "unknown_sector"}
	if not is_finite(budget_s) or not is_finite(step_s) or budget_s <= 0.0 or budget_s > 3600.0 or step_s <= 0.0 or step_s > budget_s:
		return {"ok": false, "reason": "invalid_reconciliation_budget"}
	var from_s: float = float(_records[sector_id].simulated_until_s)
	var target_s: float = minf(clock_s, from_s + budget_s)
	var elapsed_s: float = target_s - from_s
	var steps: Array = []
	var remaining: float = elapsed_s
	while remaining > EPS and steps.size() < 10000:
		var delta: float = minf(step_s, remaining)
		steps.append(delta)
		remaining -= delta
	if remaining > EPS:
		return {"ok": false, "reason": "step_budget_exceeded"}
	var plan: Dictionary = {
		"ok": true, "plan_id": _next_plan, "sector_id": sector_id,
		"generation": int(_records[sector_id].generation), "from_s": from_s,
		"through_s": target_s, "elapsed_s": elapsed_s, "steps_s": steps,
		"remaining_elapsed_s": maxf(0.0, clock_s - target_s), "complete": target_s >= clock_s - EPS
	}
	_next_plan += 1
	_plans[sector_id] = plan.duplicate(true)
	return plan

func commit_reconciliation(sector_id: String, through_s: float, state: Dictionary) -> Dictionary:
	if not _records.has(sector_id) or not _plans.has(sector_id):
		return {"ok": false, "reason": "missing_reconciliation_plan"}
	var plan: Dictionary = _plans[sector_id]
	if not is_finite(through_s) or abs(through_s - float(plan.through_s)) > EPS or int(_records[sector_id].generation) != int(plan.generation) or abs(float(_records[sector_id].simulated_until_s) - float(plan.from_s)) > EPS:
		return {"ok": false, "reason": "stale_reconciliation_plan"}
	# Caller must advance the actual physical model by steps_s before commit.
	# No equilibrium reset, guessed resource refill or discarded elapsed time.
	var receipt: Dictionary = cache_sector_state(sector_id, state, through_s)
	if receipt.ok:
		receipt["plan_id"] = plan.plan_id
		receipt["ready"] = pending_elapsed_s(sector_id) <= EPS
	return receipt

func snapshot() -> Dictionary:
	var rows: Array = []
	var ids: Array = _records.keys()
	ids.sort()
	for id in ids:
		rows.append(_records[id].duplicate(true))
	return {"schema_version": 1, "world_id": world_id, "clock_s": clock_s, "generation": generation, "focus": _focus, "resident": _resident.duplicate(), "sectors": rows, "next_plan": _next_plan}

func restore(data: Dictionary, world: Dictionary) -> Dictionary:
	var check: Dictionary = GENERATOR.validate(world)
	if not check.ok:
		return check
	var json_check: Dictionary = JSON_CONTRACT.validate(data)
	if not json_check.ok:
		return json_check
	if data.get("schema_version") != 1 or data.get("world_id") != world.world_id:
		return {"ok": false, "reason": "stream_world_version_mismatch"}
	if not JSON_CONTRACT.is_number(data.get("clock_s")) or float(data.clock_s) < 0.0 or not JSON_CONTRACT.is_integer(data.get("generation")) or int(data.generation) < 0:
		return {"ok": false, "reason": "invalid_stream_clock"}
	if not data.get("sectors") is Array or not data.get("resident") is Array or not data.get("focus") is String:
		return {"ok": false, "reason": "invalid_stream_records"}
	var known: Dictionary = {}
	for sector in world.sectors:
		known[sector.id] = true
	var staged: Dictionary = {}
	for row in data.sectors:
		if not row is Dictionary or not known.has(row.get("sector_id")) or staged.has(row.get("sector_id")):
			return {"ok": false, "reason": "duplicate_or_unavailable_stream_sector"}
		if not JSON_CONTRACT.is_number(row.get("simulated_until_s")) or float(row.simulated_until_s) < 0.0 or float(row.simulated_until_s) > float(data.clock_s) + EPS:
			return {"ok": false, "reason": "invalid_sector_clock"}
		if not JSON_CONTRACT.is_integer(row.get("generation")) or int(row.generation) < 0 or not row.get("state") is Dictionary:
			return {"ok": false, "reason": "invalid_cached_state"}
		staged[row.sector_id] = row.duplicate(true)
	if staged.size() != known.size() or not known.has(data.focus):
		return {"ok": false, "reason": "incomplete_stream_world"}
	var seen: Dictionary = {}
	for id in data.resident:
		if not known.has(id) or seen.has(id):
			return {"ok": false, "reason": "invalid_resident_set"}
		seen[id] = true
	if not seen.has(data.focus):
		return {"ok": false, "reason": "focus_not_resident"}
	if not JSON_CONTRACT.is_integer(data.get("next_plan", 1)) or int(data.get("next_plan", 1)) < 1:
		return {"ok": false, "reason": "invalid_plan_sequence"}
	var adjacency: Dictionary = {}
	for sector in world.sectors:
		adjacency[sector.id] = []
	for edge in world.traversal:
		if not bool(edge.get("blocked", false)):
			adjacency[edge.a].append(edge.b)
			adjacency[edge.b].append(edge.a)
	world_id = str(data.world_id)
	clock_s = float(data.clock_s)
	generation = int(data.generation)
	_focus = str(data.focus)
	_resident = data.resident.duplicate()
	_records = staged
	_adjacency = adjacency
	_next_plan = int(data.get("next_plan", 1))
	_plans.clear()
	return {"ok": true, "clock_s": clock_s, "pending_elapsed_s": total_pending_elapsed_s()}

static func coupled_groups(graph: Dictionary, other_couplings: Array = []) -> Dictionary:
	# Open gas links and explicit thermal/power/fluid couplings form inseparable
	# update groups. Vacuum is a boundary, never a resident sector.
	if not graph.get("compartments") is Array or not graph.get("connections") is Array:
		return {"ok": false, "reason": "invalid_graph"}
	var adjacency: Dictionary = {}
	for room in graph.compartments:
		if not room is Dictionary or not room.get("id") is String or str(room.get("id", "")).is_empty() or room.get("id") == "vacuum" or adjacency.has(room.id):
			return {"ok": false, "reason": "invalid_compartment"}
		adjacency[room.id] = []
	var pairs: Array = other_couplings.duplicate(true)
	for connection in graph.connections:
		if not connection is Dictionary or not adjacency.has(connection.get("a")):
			return {"ok": false, "reason": "invalid_connection"}
		if connection.get("b") != "vacuum" and not adjacency.has(connection.get("b")):
			return {"ok": false, "reason": "invalid_connection"}
		if not JSON_CONTRACT.is_number(connection.get("open_fraction")) or not JSON_CONTRACT.is_number(connection.get("area_m2")):
			return {"ok": false, "reason": "invalid_connection"}
		if float(connection.open_fraction) < 0.0 or float(connection.open_fraction) > 1.0 or float(connection.area_m2) < 0.0:
			return {"ok": false, "reason": "invalid_connection"}
		if float(connection.open_fraction) * float(connection.area_m2) > 0.0 and connection.b != "vacuum":
			pairs.append({"a": connection.a, "b": connection.b})
	for pair in pairs:
		if not pair is Dictionary or not adjacency.has(pair.get("a")) or not adjacency.has(pair.get("b")):
			return {"ok": false, "reason": "invalid_coupling"}
		adjacency[pair.a].append(pair.b)
		adjacency[pair.b].append(pair.a)
	var groups: Array = []
	var visited: Dictionary = {}
	var ids: Array = adjacency.keys()
	ids.sort()
	for id in ids:
		if visited.has(id):
			continue
		var group: Array = [id]
		visited[id] = true
		var cursor: int = 0
		while cursor < group.size():
			var current: String = str(group[cursor])
			cursor += 1
			for neighbor in adjacency[current]:
				if not visited.has(neighbor):
					visited[neighbor] = true
					group.append(neighbor)
		group.sort()
		groups.append(group)
	return {"ok": true, "groups": groups}
