extends RefCounted
## ES-EXPEDITION-004 cross-authority adapter. Physical bodies own location and
## mass. The habitat owns its complete connected graph. Gameplay owns one
## inventory. A resource operation is only adopted after physical confirmation.
const Generator = preload("res://core/world/orbital_generator.gd")
const Simulation = preload("res://simulation/habitat/habitat_simulation.gd")
const Scenarios = preload("res://simulation/habitat/habitat_scenarios.gd")
const Gameplay = preload("res://gameplay/expedition/physical_habitat_gameplay.gd")
const SaveStore = preload("res://core/persistence/habitat_save_store.gd")
const Streamer = preload("res://core/streaming/sector_streamer.gd")
const Values = preload("res://gameplay/habitat/habitat_values.gd")
const JsonContract = preload("res://core/persistence/json_contract.gd")
const PLAYER_ID: String = "player:explorer"
const SAVE_PATH: String = "user://es-expedition-004/expedition.json"
const STEP_S: float = 0.1
const FIXED_S: float = 1.0 / 60.0
const MAX_STEPS_PER_CALL: int = 30
const MAX_PENDING_S: float = 86400.0
const REACH_M: float = 2.4
const HATCH_REACH_M: float = 2.8
const MAX_EVENTS: int = 180
const MAX_RECEIPTS: int = 64
const SELF_ACTIONS: Array = ["inspect", "refill_oxygen", "replace_battery", "repair_suit", "treat_injury", "set_difficulty"]

var world: Dictionary = {}
var simulation = null
var gameplay = null
var streamer = null
var physical = null
var ready: bool = false
var paused: bool = false
var elapsed_s: float = 0.0
var pending_s: float = 0.0
var save_revision: int = 0
var command_sequence: int = 1000000
var transaction_sequence: int = 0
var fixed_ticks: int = 0
var events: Array = []
var physical_receipts: Array = []
var recent_pressure_requests: Array = []
var last_error: String = ""
var _location: Dictionary = {}
var _event_sequence: int = 0
var _last_advance_tick: int = -1
var _base_mass_kg: float = 0.0
var _transaction_busy: bool = false
var _rejected_effects: int = 0
var _interaction_points: Dictionary = {}
var _stream_update_s: float = 0.0
var _save_slot_revisions: Dictionary = {}

func start(seed: int = 31003, difficulty: String = "relaxed") -> Dictionary:
	var candidate_world: Dictionary = Generator.generate(seed)
	var checked: Dictionary = Generator.validate(candidate_world)
	if not checked.ok:
		return _fail("Generated district rejected", checked)
	var candidate_sim = Simulation.new()
	checked = candidate_sim.load_graph(candidate_world.graph)
	if not checked.ok:
		return _fail("Habitat graph rejected", checked)
	var config: Dictionary = Scenarios.demo_infrastructure(candidate_world.roles)
	candidate_world.infrastructure = config.duplicate(true)
	checked = candidate_sim.configure_infrastructure(config)
	if not checked.ok:
		return _fail("Habitat infrastructure rejected", checked)
	var candidate_game = Gameplay.new()
	checked = candidate_game.setup(candidate_world, str(candidate_world.start_sector_id), difficulty)
	if not checked.ok:
		return _fail("Habitat gameplay rejected", checked)
	candidate_game.set_infrastructure_bridge(Callable(candidate_sim, "command"))
	candidate_game.refresh_environment(candidate_sim.snapshot())
	var candidate_stream = Streamer.new()
	checked = candidate_stream.configure(candidate_world)
	if not checked.ok:
		return _fail("District residency rejected", checked)
	world = candidate_world
	simulation = candidate_sim
	gameplay = candidate_game
	streamer = candidate_stream
	physical = null
	_location.clear()
	events.clear()
	physical_receipts.clear()
	recent_pressure_requests.clear()
	elapsed_s = 0.0
	pending_s = 0.0
	save_revision = 0
	command_sequence = 1000000
	transaction_sequence = 0
	fixed_ticks = 0
	_event_sequence = 0
	_last_advance_tick = -1
	_base_mass_kg = 0.0
	_transaction_busy = false
	_rejected_effects = 0
	_stream_update_s = 0.0
	_save_slot_revisions.clear()
	paused = false
	ready = true
	last_error = ""
	_build_interaction_points()
	_sync_streaming()
	_collect_events()
	_log("arrival", "Approach the ancient anchorage, secure your ship, then board the maintenance district.")
	return {"ok": true, "world_id": world.world_id, "sector_id": world.start_sector_id, "physical_binding_required": true}

func bind_physical(owner: Object) -> Dictionary:
	if not ready or owner == null or not is_instance_valid(owner):
		return _fail("A running expedition and physical owner are required")
	for method: String in ["location_snapshot", "apply_habitat_transaction", "capture_state", "restore_state"]:
		if not owner.has_method(method):
			return _fail("Physical owner lacks " + method)
	var location: Variant = owner.call("location_snapshot")
	var checked: Dictionary = _validate_location(location)
	if not checked.ok:
		return _fail("Physical explorer cannot be bound", checked)
	var old_owner = physical
	var old_location: Dictionary = _location.duplicate(true)
	physical = owner
	_location = location.duplicate(true)
	_base_mass_kg = float(location.get("base_mass_kg", location.mass_kg))
	if _base_mass_kg <= 0.0 or not is_finite(_base_mass_kg):
		physical = old_owner
		_location = old_location
		return _fail("Physical explorer base mass is invalid")
	var previous_mass: float = float(location.get("inventory_mass_kg", 0.0))
	var request: Dictionary = {"schema_version": 1, "event_type": "inventory_mass_update_request", "entity_id": PLAYER_ID,
		"generation": int(gameplay.generation), "sequence": 0, "tick": 0,
		"payload": {"previous_inventory_mass_kg": previous_mass, "inventory_mass_kg": gameplay.inventory.mass_kg(), "requires_physics_owner": true, "action_id": "initial_provisioning"}}
	var confirmed: Dictionary = _physical_batch([request], "initial_provisioning", "", gameplay)
	if not confirmed.ok:
		physical = old_owner
		_location = old_location
		return _fail("Initial carried mass was not physically accepted", confirmed)
	checked = sync_physical_presence()
	if not checked.ok:
		return checked
	_sync_hatches()
	_log("physical_bound", "One physical explorer now owns movement and carried mass.")
	return {"ok": true, "entity_id": PLAYER_ID, "physical_receipt": confirmed}

func advance_fixed(delta_s: float = FIXED_S) -> Dictionary:
	if not ready or physical == null:
		return _fail("The expedition has no bound physical owner")
	if not is_finite(delta_s) or delta_s < 0.0 or delta_s > 0.25:
		return _fail("Invalid fixed elapsed interval")
	if paused:
		return {"ok": true, "paused": true, "steps": 0, "pending_s": pending_s}
	var tracked: Dictionary = sync_physical_presence()
	if not tracked.ok:
		paused = true
		return tracked
	var body_tick: int = int(_location.tick)
	if body_tick == _last_advance_tick:
		return {"ok": true, "steps": 0, "duplicate_tick_ignored": true}
	if body_tick < _last_advance_tick:
		return _fail("Physical time moved backwards without save adoption")
	if pending_s + delta_s > MAX_PENDING_S:
		return _fail("Unprocessed simulation debt exceeds the declared bound")
	_last_advance_tick = body_tick
	fixed_ticks += 1
	pending_s += delta_s
	var steps: int = 0
	while pending_s + 0.0000000001 >= STEP_S and steps < MAX_STEPS_PER_CALL:
		var before_sim: Dictionary = simulation.snapshot()
		var before_game: Dictionary = gameplay.snapshot()
		var advanced: Dictionary = simulation.advance(STEP_S)
		if advanced.get("ok", false):
			var env: Dictionary = simulation.snapshot()
			advanced = gameplay.advance_physical(STEP_S, env, _exposure(env), current_sector_id() if _inside() else "")
		if not bool(advanced.get("ok", false)):
			var sim_rollback: Dictionary = simulation.restore(before_sim)
			var game_rollback: Dictionary = gameplay.restore(before_game, world)
			gameplay.set_infrastructure_bridge(Callable(simulation, "command"))
			gameplay.refresh_environment(simulation.snapshot())
			paused = true
			if not sim_rollback.ok or not game_rollback.ok:
				ready = false
			return _fail("Coupled interval refused; elapsed debt retained", advanced)
		pending_s = maxf(0.0, pending_s - STEP_S)
		elapsed_s += STEP_S
		_stream_update_s += STEP_S
		steps += 1
		_collect_events()
		_process_effect_requests()
		if _stream_update_s + 0.000000001 >= 1.0:
			_sync_streaming()
			_stream_update_s = 0.0
	return {"ok": true, "steps": steps, "elapsed_s": elapsed_s, "pending_s": pending_s}

func advance(delta_s: float) -> Dictionary:
	return advance_fixed(delta_s)

func sync_physical_presence() -> Dictionary:
	if physical == null or not is_instance_valid(physical):
		return _fail("The physical owner is unavailable")
	var location: Variant = physical.call("location_snapshot")
	var checked: Dictionary = _validate_location(location)
	if not checked.ok:
		return _fail("Invalid completed physical snapshot", checked)
	if not _location.is_empty():
		if int(location.tick) < int(_location.tick):
			return _fail("Stale physical position snapshot")
		if int(location.generation) < int(_location.generation):
			return _fail("Retired body generation cannot change gameplay location")
	var is_interior: bool = bool(location.get("is_interior", location.physics_domain == "2d"))
	var room: String = str(location.get("sector_id", ""))
	if is_interior:
		var sector: Dictionary = sector_by_id(room)
		if sector.is_empty():
			return _fail("Physical explorer has no registered habitat compartment")
		if room != str(gameplay.player.sector_id):
			gameplay.refresh_environment(simulation.snapshot())
			var traversal: Dictionary = gameplay.enter_compartment(room)
			if not traversal.ok:
				return _fail("Physical crossing lacks habitat admission", traversal)
			streamer.set_focus(room)
			_collect_events()
			_log("physical_crossing", "Entered " + str(sector.label) + " through the connected physical route.", {"physical_generation": location.generation, "physical_tick": location.tick})
	_location = location.duplicate(true)
	return {"ok": true, "sector_id": room, "is_interior": is_interior}

func current_sector_id() -> String:
	if _inside():
		return str(_location.get("sector_id", world.get("start_sector_id", "")))
	return str(gameplay.player.sector_id) if gameplay != null else ""

func sector_by_id(id: String) -> Dictionary:
	return Generator.sector(world, id)

func environment() -> Dictionary:
	return _exposure(simulation.snapshot()) if ready else {}

func actions() -> Array:
	if not ready or physical == null:
		return []
	gameplay.refresh_environment(simulation.snapshot())
	gameplay.physical_resource_access = _resource_access()
	var result: Array = gameplay.available_actions(current_sector_id())
	for row: Dictionary in result:
		var action: String = str(row.id)
		var access: Dictionary = _check_access(action, str(row.target_id))
		row["distance_m"] = float(access.get("distance_m", 0.0))
		row["position_m"] = access.get("position_m", []).duplicate()
		if not access.ok:
			row.enabled = false
			row.reason = str(access.reason)
	return result

func available_actions() -> Array:
	return actions()

func perform(action_id: String, target_id: String = "", params: Dictionary = {}) -> Dictionary:
	if not ready or physical == null or _transaction_busy:
		return _fail("A physical expedition action cannot start now")
	var tracked: Dictionary = sync_physical_presence()
	if not tracked.ok:
		return tracked
	var access: Dictionary = _check_access(action_id, target_id)
	if not access.ok:
		_log("rejected", str(access.reason))
		return access
	if action_id == "inspect" and not _inside():
		return {"ok": true, "message": "Suit instruments read the actual exterior/cockpit exposure boundary.", "compartment": environment(), "warnings": gameplay.survival.warnings(environment())}
	_transaction_busy = true
	var staged: Dictionary = _stage_models(simulation.snapshot(), gameplay.snapshot(), world)
	if not staged.ok:
		_transaction_busy = false
		return _fail("Action staging failed", staged)
	var candidate_game = staged.gameplay
	var candidate_sim = staged.simulation
	candidate_game.physical_resource_access = _resource_access()
	var result: Dictionary = candidate_game.perform(action_id, target_id, params)
	if not bool(result.get("ok", false)):
		_transaction_busy = false
		_log("rejected", _reason(result), {"action_id": action_id, "target_id": target_id})
		return result
	var requests: Array = candidate_game.take_physical_requests()
	var physical_receipt: Dictionary = {"ok": true, "receipts": []}
	if not requests.is_empty():
		physical_receipt = _physical_batch(requests, action_id, target_id, candidate_game)
		if not physical_receipt.ok:
			_transaction_busy = false
			_log("rejected", "Physical action refused; inventory and infrastructure remain at their prior commit.", {"action_id": action_id, "reason": _reason(physical_receipt)})
			return _fail("Physical confirmation required before committing this operation", physical_receipt)
	# Only these fully staged authorities are adopted after the body owner commits.
	simulation = candidate_sim
	gameplay = candidate_game
	gameplay.set_infrastructure_bridge(Callable(simulation, "command"))
	gameplay.refresh_environment(simulation.snapshot())
	_transaction_busy = false
	_collect_events()
	_sync_hatches()
	var updated: Dictionary = sync_physical_presence()
	if not updated.ok:
		paused = true
		return _fail("Committed transaction needs physical reconciliation", updated)
	result["physical_receipt"] = physical_receipt
	_log("action", str(result.get("message", action_id.replace("_", " "))), {"action_id": action_id, "target_id": target_id, "transaction_id": physical_receipt.get("transaction_id", "")})
	return result

func set_difficulty(mode: String) -> Dictionary:
	return perform("set_difficulty", "", {"difficulty": mode})

func set_hatch(connection_id: String, opened: bool) -> Dictionary:
	if not ready or not _inside() or physical == null:
		return _fail("Approach a physical interior hatch")
	var tracked: Dictionary = sync_physical_presence()
	if not tracked.ok:
		return tracked
	var selected: Dictionary = {}
	for row: Dictionary in exits():
		if row.connection_id == connection_id:
			selected = row
	if selected.is_empty():
		return _fail("The hatch is not adjacent to the explorer")
	if float(selected.distance_m) > HATCH_REACH_M:
		return _fail("Approach the hatch control within %.1f m" % HATCH_REACH_M)
	if opened and str(selected.target_id) == str(world.roles.machine_vault) and not gameplay.knowledge.has("vault_protocol"):
		return _fail("Interpret the archive service sequence before opening the vault")
	if opened and not str(selected.get("requires_knowledge", "")).is_empty() and not gameplay.knowledge.has(str(selected.requires_knowledge)):
		return _fail("The hatch interlock requires understood operating knowledge")
	var candidate = Simulation.new()
	var result: Dictionary = candidate.restore(simulation.snapshot())
	if not result.ok:
		return _fail("Hatch state staging failed", result)
	var next_sequence: int = command_sequence + 1
	result = candidate.command({"source_id": "habitat-ui", "sequence": next_sequence, "action": "set_connection", "target_id": connection_id,
		"open_fraction": 1.0 if opened else 0.0, "expected_generation": int(candidate.snapshot().generation)})
	if not result.ok:
		return result
	# Collider configuration is completed before accepting the matching aperture.
	if not physical.has_method("sync_hatches"):
		return _fail("Physical hatch geometry is unavailable")
	var body_result: Variant = physical.call("sync_hatches", candidate.snapshot())
	if body_result is Dictionary and not bool(body_result.get("ok", body_result.get("accepted", false))):
		return _fail("Physical hatch change rejected", body_result)
	simulation = candidate
	command_sequence = next_sequence
	gameplay.set_infrastructure_bridge(Callable(simulation, "command"))
	gameplay.refresh_environment(simulation.snapshot())
	_collect_events()
	_log("hatch", ("Opened " if opened else "Closed ") + str(selected.label) + ". Connected gas continues to evolve.")
	return {"ok": true, "connection_id": connection_id, "open": opened, "infrastructure_receipt": result}

func exits() -> Array:
	var result: Array = []
	if not ready or not _inside():
		return result
	var room: String = current_sector_id()
	var state: Dictionary = simulation.snapshot()
	for route: Dictionary in world.traversal:
		if room not in [str(route.a), str(route.b)]:
			continue
		var target: String = str(route.b) if room == str(route.a) else str(route.a)
		var row: Dictionary = route.duplicate(true)
		# The lower service route's original survey entry was an abstract room
		# anchor, ten metres from its real floor hatch. Bind only that route to
		# the native frame control. Other authored landing controls, including
		# the qualified upper bypass, retain their existing physical semantics.
		if str(route.connection_id) == "anchorage:hatch:scar_access" and physical != null and physical.has_method("layout_snapshot"):
			var layout: Dictionary = physical.call("layout_snapshot")
			for hatch: Dictionary in layout.get("hatches", []):
				if str(hatch.get("id", "")) != str(route.connection_id) or not JsonContract.vector(hatch.get("centre_m"), 3):
					continue
				var centre: Array = hatch.centre_m
				var origin_a: Array = sector_by_id(str(route.a)).origin_m
				var origin_b: Array = sector_by_id(str(route.b)).origin_m
				row.a_anchor_m = [float(centre[0]) - float(origin_a[0]), float(centre[1]) - float(origin_a[1]), float(centre[2]) - float(origin_a[2])]
				row.b_anchor_m = [float(centre[0]) - float(origin_b[0]), float(centre[1]) - float(origin_b[1]), float(centre[2]) - float(origin_b[2])]
				row.control_world_position_m = centre.duplicate()
				row.control_mount_source = "registered_physical_hatch_frame"
				break
		var point: Array = row.a_anchor_m if room == str(route.a) else row.b_anchor_m
		row.target_id = target
		row.label = str(sector_by_id(target).get("label", target))
		row.open_fraction = float(state.connections.get(str(route.connection_id), {}).get("open_fraction", 0.0))
		row.position_m = point.duplicate()
		row.distance_m = _distance(point)
		row.pressure_delta_pa = float(state.compartments[room].get("pressure_pa", 0.0)) - float(state.compartments[target].get("pressure_pa", 0.0))
		row.locked = target == str(world.roles.machine_vault) and not gameplay.knowledge.has("vault_protocol")
		result.append(row)
	return result

func status() -> Dictionary:
	if not ready:
		return {"ready": false, "error": last_error}
	var value: Dictionary = gameplay.status()
	value.ready = true
	value.physical_bound = physical != null
	value.current_sector_id = current_sector_id()
	value.room = sector_by_id(current_sector_id())
	value.environment = environment()
	value.warnings = gameplay.survival.warnings(value.environment)
	value.elapsed_s = elapsed_s
	value.pending_s = pending_s
	value.paused = paused
	value.time_scale = 1.0
	value.save_revision = save_revision
	value.physical_actor = _location.duplicate(true)
	value.inside_habitat = _inside()
	value.autonomous_locomotion = "compartment-level; no claim of physical NPC locomotion"
	value.unconfirmed_physical_effects = _rejected_effects
	value.completion = completion_state()
	return value

func presentation_state() -> Dictionary:
	if not ready:
		return {"ready": false}
	return {"ready": true, "world": world.duplicate(true), "current_sector_id": current_sector_id(), "inside_habitat": _inside(),
		"simulation": simulation.snapshot(), "gameplay": gameplay.status(), "status": status(), "physical_actor": _location.duplicate(true),
		"construction": gameplay.construction.snapshot(), "discoveries": gameplay.discoveries.duplicate(true), "knowledge": gameplay.knowledge.duplicate(true),
		"autonomy": gameplay.autonomy.snapshot(), "interaction_points": interaction_points(), "exits": exits(),
		"pressure_requests": recent_pressure_requests.duplicate(true), "events": events.duplicate(true), "elapsed_s": elapsed_s}

func interaction_points() -> Array:
	var result: Array = []
	var current_actions: Array = actions()
	for id: String in _interaction_points:
		var point: Dictionary = _live_point(_interaction_points[id])
		if str(point.sector_id) != current_sector_id():
			continue
		var copy: Dictionary = point.duplicate(true)
		copy.recovered = gameplay.salvaged.has(id) if point.kind == "salvage" else false
		copy.interpreted = gameplay.discoveries.has(id) and bool(gameplay.discoveries[id].interpreted) if point.kind == "discovery" else false
		copy.distance_m = _distance(point.position_m) if _inside() else -1.0
		copy.available = false
		copy.actions = []
		for action: Dictionary in current_actions:
			var matches_point: bool = str(action.target_id) == id
			if point.kind == "service" and str(action.id) not in SELF_ACTIONS and not _interaction_points.has(str(action.target_id)):
				matches_point = true
			if matches_point:
				copy.actions.append({"id": action.id, "target_id": action.target_id, "enabled": action.enabled, "reason": action.reason})
				copy.available = bool(copy.available) or bool(action.enabled)
		result.append(copy)
	return result

func completion_state() -> Dictionary:
	if not ready:
		return {}
	var physics_state: Dictionary = {}
	if physical != null and physical.has_method("capture_state"):
		var captured: Variant = physical.call("capture_state")
		if captured is Dictionary:
			physics_state = captured
	var physical_ledger: Dictionary = physics_state.get("ledger", {})
	var recovered: bool = gameplay.salvaged.has("anchorage:vault_salvage")
	var foothold: bool = false
	for record: Dictionary in gameplay.safe_compartments.values():
		foothold = foothold or bool(record.get("currently_safe", false))
	var return_to_ship: bool = recovered and bool(_location.get("aboard", not str(_location.get("vehicle_id", "")).is_empty()))
	return {"approach": bool(physical_ledger.get("flight", false)), "secured_ship": bool(physical_ledger.get("dock", false)),
		"boarded_station": gameplay.visited.size() > 1, "coolant_knowledge": gameplay.knowledge.has("coolant_route"),
		"ancient_knowledge": gameplay.knowledge.has("vault_protocol"), "valuable_equipment_recovered": recovered,
		"persistent_foothold": foothold, "returned_to_ship": return_to_ship,
		"expedition_complete": recovered and (foothold or return_to_ship), "physical_owner_acceptance": false}

func snapshot() -> Dictionary:
	if not ready or physical == null:
		return {}
	_sync_streaming()
	var bodies: Variant = physical.call("capture_state")
	if not bodies is Dictionary:
		return {}
	return {"schema_version": 1, "world": world.duplicate(true), "simulation": simulation.snapshot(), "gameplay": gameplay.snapshot(),
		"streaming": streamer.snapshot(), "elapsed_s": elapsed_s, "events": events.duplicate(true),
		"integration": {"pending_s": pending_s, "paused": paused, "time_scale": 1.0, "command_sequence": command_sequence,
			"event_sequence": _event_sequence, "transaction_sequence": transaction_sequence, "fixed_ticks": fixed_ticks},
		"convergence": {"schema_version": 1, "physical": bodies.duplicate(true), "location": _location.duplicate(true),
			"base_mass_kg": _base_mass_kg, "unconfirmed_effect_count": _rejected_effects,
			"physical_receipts": physical_receipts.duplicate(true)}}

func save_to(path: String = SAVE_PATH) -> Dictionary:
	if not ready or physical == null or _transaction_busy:
		return _fail("Cannot save an incomplete cross-authority transaction")
	var tracked: Dictionary = sync_physical_presence()
	if not tracked.ok:
		return tracked
	var payload: Dictionary = snapshot()
	var validation: Dictionary = _stage_save(payload)
	if not validation.ok:
		return _fail("Save authorities do not reconcile", validation)
	# Each slot has an independent optimistic lease. A new session explicitly
	# saving over a compatible existing slot first acquires its current verified
	# revision. Once acquired, an intervening writer must still be rejected.
	if not _save_slot_revisions.has(path):
		var existing: Dictionary = SaveStore.load_save(path)
		if existing.ok:
			_save_slot_revisions[path] = int(existing.revision)
		elif str(existing.get("reason", "")) == "missing_save":
			_save_slot_revisions[path] = 0
		else:
			return _fail("Existing save slot must be recovered or migrated before replacement", existing)
	var result: Dictionary = SaveStore.save(path, payload, int(_save_slot_revisions[path]))
	if result.ok:
		save_revision = int(result.revision)
		_save_slot_revisions[path] = save_revision
		_log("save", "Committed expedition revision %d, including physical ownership and finite resources." % save_revision)
	else:
		_log("rejected", "Save was not published: " + _reason(result))
	return result

func load_from(path: String = SAVE_PATH) -> Dictionary:
	if physical == null or _transaction_busy:
		return _fail("A physical owner is required to restore the expedition")
	var loaded: Dictionary = SaveStore.load_save(path)
	if not loaded.ok:
		return _fail("Saved expedition could not be read", loaded)
	var restored: Dictionary = restore(loaded.payload)
	if not restored.ok:
		return restored
	save_revision = int(loaded.revision)
	_save_slot_revisions[path] = save_revision
	_log("load", ("Recovered previous committed expedition" if bool(loaded.get("recovered", false)) else "Resumed expedition") + " revision %d." % save_revision)
	return {"ok": true, "revision": save_revision, "recovered": loaded.get("recovered", false), "pending_ignored": loaded.get("pending_ignored", false), "physical_receipt": restored.get("physical_receipt", {})}

func restore(payload: Dictionary) -> Dictionary:
	if physical == null or _transaction_busy:
		return _fail("A physical owner is required before adopting a save")
	var staged: Dictionary = _stage_save(payload)
	if not staged.ok:
		return _fail("Saved authorities failed validation", staged)
	# The owner stages all body/ship/constraint changes and refuses atomically.
	var confirmed: Variant = physical.call("restore_state", payload.convergence.physical, payload.world)
	if not confirmed is Dictionary or not bool(confirmed.get("ok", confirmed.get("accepted", false))):
		return _fail("Physical save restoration was not confirmed", confirmed if confirmed is Dictionary else {})
	world = payload.world.duplicate(true)
	simulation = staged.simulation
	gameplay = staged.gameplay
	streamer = staged.streamer
	elapsed_s = float(payload.elapsed_s)
	pending_s = float(payload.integration.pending_s)
	paused = bool(payload.integration.paused)
	command_sequence = int(payload.integration.command_sequence)
	transaction_sequence = int(payload.integration.transaction_sequence)
	fixed_ticks = int(payload.integration.fixed_ticks)
	_event_sequence = int(payload.integration.event_sequence)
	events = payload.events.duplicate(true)
	physical_receipts = payload.convergence.physical_receipts.duplicate(true)
	_base_mass_kg = float(payload.convergence.base_mass_kg)
	_rejected_effects = int(payload.convergence.unconfirmed_effect_count)
	_location = physical.call("location_snapshot").duplicate(true)
	_last_advance_tick = int(_location.tick) - 1
	_stream_update_s = 0.0
	recent_pressure_requests.clear()
	gameplay.set_infrastructure_bridge(Callable(simulation, "command"))
	gameplay.refresh_environment(simulation.snapshot())
	_build_interaction_points()
	_sync_hatches()
	ready = true
	last_error = ""
	return {"ok": true, "physical_receipt": confirmed}

func apply_confirmed_impact(event: Dictionary) -> Dictionary:
	if not ready or physical == null:
		return _fail("No physical explorer for impact reconciliation")
	var tracked: Dictionary = sync_physical_presence()
	if not tracked.ok:
		return tracked
	if not event.get("payload") is Dictionary or not Values.integer_count(event.get("tick")):
		return _fail("Incomplete confirmed impact")
	var physical_age: int = int(_location.tick) - int(event.tick)
	if physical_age < 0 or physical_age > 120:
		return _fail("Confirmed impact is outside its physical tick lifetime")
	var normalized: Dictionary = event.duplicate(true)
	# The selected gameplay journal and persistence contract use completed
	# floor(time_s * 60) ticks. Rounding can create a future injury at a binary
	# floating-point boundary and invalidate an otherwise coherent immediate save.
	var gameplay_tick: int = int(floor(gameplay.time_s * 60.0))
	normalized.tick = maxi(0, gameplay_tick - physical_age)
	var result: Dictionary = gameplay.damage_adapter.apply_impact(normalized, gameplay.survival, gameplay_tick, int(_location.generation))
	if result.get("ok", false):
		_log("physical_impact", "Suit injury follows a confirmed physical impact.", {"physical_tick": event.tick, "impact": normalized, "receipt": result})
	return result

func _physical_batch(requests: Array, action_id: String, target_id: String, planned_game: RefCounted) -> Dictionary:
	transaction_sequence += 1
	var transaction_id: String = "expedition:%s:%d" % [str(world.world_id), transaction_sequence]
	var normalized: Array = []
	var current_tick: int = int(_location.get("tick", 0))
	for original: Dictionary in requests:
		var request: Dictionary = original.duplicate(true)
		if not request.get("payload") is Dictionary:
			return {"ok": false, "reason": "Physical request lacks its payload"}
		var simulation_tick: int = int(request.get("tick", 0))
		request.payload["simulation_tick"] = simulation_tick
		request.payload["expected_physics_generation"] = int(_location.generation)
		request.payload["producer_generation"] = int(request.get("generation", 0))
		if action_id != "environment_step":
			request.payload["action_id"] = action_id
			request.payload["source_entity_id"] = target_id
		if action_id == "salvage":
			for source: Dictionary in world.resources:
				if str(source.id) == target_id:
					request.payload["source_items"] = source.items.duplicate(true)
		if request.event_type == "physical_attack_request":
			var remaining_ticks: int = int(request.payload.get("expires_tick", -1)) - int(floor(planned_game.time_s * 60.0))
			if remaining_ticks < 0:
				continue
			request.payload.expires_tick = current_tick + remaining_ticks
		request.tick = current_tick
		normalized.append(request)
	if normalized.is_empty():
		return {"ok": true, "transaction_id": transaction_id, "receipts": []}
	var context: Dictionary = {"transaction_id": transaction_id, "tick": current_tick, "expected_actor_generation": int(_location.generation),
		"expected_damage_generation": int(planned_game.damage_adapter.generation),
		"previous_inventory_mass_kg": float(_location.get("inventory_mass_kg", gameplay.inventory.mass_kg())),
		"inventory_mass_kg": planned_game.inventory.mass_kg(), "base_mass_kg": _base_mass_kg,
		"action_id": action_id, "target_id": target_id, "placements": planned_game.construction.placements.duplicate(true)}
	var receipt: Variant = physical.call("apply_habitat_transaction", normalized, context)
	if not receipt is Dictionary:
		return {"ok": false, "reason": "Physical owner returned no receipt"}
	if not bool(receipt.get("ok", false)):
		return receipt
	if str(receipt.get("transaction_id", "")) != transaction_id or not receipt.get("receipts") is Array or receipt.receipts.size() != normalized.size():
		return {"ok": false, "reason": "Physical batch acknowledgement does not cover its exact transaction", "receipt": receipt}
	for index in range(receipt.receipts.size()):
		var row: Variant = receipt.receipts[index]
		var submitted: Dictionary = normalized[index]
		if not row is Dictionary or not bool(row.get("accepted", row.get("ok", false))) or not bool(row.get("completed", true)) or str(row.get("status", "completed")) in ["queued", "pending"]:
			return {"ok": false, "reason": "Physical intent has not completed", "receipt": receipt}
		if row.get("event_type") != submitted.event_type or int(row.get("sequence", -1)) != int(submitted.sequence):
			return {"ok": false, "reason": "Physical receipt does not identify the submitted request", "receipt": receipt}
		if submitted.has("entity_id") and row.get("entity_id") != submitted.entity_id:
			return {"ok": false, "reason": "Physical receipt identifies another entity", "receipt": receipt}
		if submitted.has("graph_id") and row.get("graph_id") != submitted.graph_id:
			return {"ok": false, "reason": "Physical receipt identifies another infrastructure graph", "receipt": receipt}
	physical_receipts.append({"transaction_id": transaction_id, "action_id": action_id, "time_s": elapsed_s, "receipt": receipt.duplicate(true)})
	while physical_receipts.size() > MAX_RECEIPTS:
		physical_receipts.pop_front()
	return receipt

func _process_effect_requests() -> void:
	var requests: Array = simulation.take_force_requests()
	requests.append_array(gameplay.take_physical_requests())
	recent_pressure_requests.clear()
	for request: Dictionary in requests:
		if request.get("event_type") == "pressure_flow_request":
			recent_pressure_requests.append(request.duplicate(true))
	if requests.is_empty():
		return
	var result: Dictionary = _physical_batch(requests, "environment_step", "", gameplay)
	if not result.ok:
		_rejected_effects += requests.size()
		if _rejected_effects <= requests.size() or _rejected_effects % 60 == 0:
			_log("unconfirmed_physical_effect", "Habitat evolved, but a physical effect was refused. No delayed impulse or invented hit will be replayed.", {"reason": _reason(result), "request_count": requests.size()})
	if physical.has_method("take_habitat_impacts"):
		var impacts: Variant = physical.call("take_habitat_impacts")
		if impacts is Array:
			for impact: Dictionary in impacts:
				apply_confirmed_impact(impact)

func _stage_models(sim_state: Dictionary, game_state: Dictionary, source_world: Dictionary) -> Dictionary:
	var candidate_sim = Simulation.new()
	var result: Dictionary = candidate_sim.restore(sim_state)
	if not result.ok:
		return result
	var candidate_game = Gameplay.new()
	result = candidate_game.restore(game_state, source_world)
	if not result.ok:
		return result
	candidate_game.set_infrastructure_bridge(Callable(candidate_sim, "command"))
	candidate_game.refresh_environment(candidate_sim.snapshot())
	return {"ok": true, "simulation": candidate_sim, "gameplay": candidate_game}

func _stage_save(payload: Dictionary) -> Dictionary:
	var checked: Dictionary = SaveStore.validate_payload(payload)
	if not checked.ok:
		return checked
	for key: String in ["streaming", "events", "integration", "convergence"]:
		if not payload.has(key):
			return {"ok": false, "reason": "Incomplete convergence save: " + key}
	if not payload.convergence is Dictionary or payload.convergence.get("schema_version") != 1 or not payload.convergence.get("physical") is Dictionary:
		return {"ok": false, "reason": "Unsupported or incomplete physical save boundary"}
	checked = _validate_location(payload.convergence.get("location"))
	if not checked.ok:
		return checked
	for key: String in ["transaction_sequence", "fixed_ticks"]:
		if not Values.integer_count(payload.integration.get(key)):
			return {"ok": false, "reason": "Invalid integration counter: " + key}
	if float(payload.integration.time_scale) != 1.0 or float(payload.integration.pending_s) > MAX_PENDING_S:
		return {"ok": false, "reason": "Physical gameplay requires its unscaled shared clock"}
	if not Values.finite_number(payload.convergence.get("base_mass_kg")) or float(payload.convergence.base_mass_kg) <= 0.0 or not Values.integer_count(payload.convergence.get("unconfirmed_effect_count")):
		return {"ok": false, "reason": "Invalid physical mass or receipt count"}
	if not payload.convergence.get("physical_receipts") is Array or payload.convergence.physical_receipts.size() > MAX_RECEIPTS:
		return {"ok": false, "reason": "Invalid physical receipt history"}
	var staged: Dictionary = _stage_models(payload.simulation, payload.gameplay, payload.world)
	if not staged.ok:
		return staged
	var candidate_stream = Streamer.new()
	checked = candidate_stream.restore(payload.streaming, payload.world)
	if not checked.ok:
		return checked
	checked = _validate_authorities(payload, staged.simulation.snapshot(), staged.gameplay.snapshot(), candidate_stream.snapshot())
	if not checked.ok:
		return checked
	if physical != null and physical.has_method("validate_state"):
		var body_check: Variant = physical.call("validate_state", payload.convergence.physical, payload.world)
		if not body_check is Dictionary or not bool(body_check.get("ok", body_check.get("accepted", false))):
			return {"ok": false, "reason": "Physical owner rejected saved identities or geometry", "detail": body_check if body_check is Dictionary else {}}
	staged.streamer = candidate_stream
	return staged

func _validate_authorities(payload: Dictionary, sim: Dictionary, play: Dictionary, stream: Dictionary) -> Dictionary:
	var authored: Dictionary = payload.world.graph
	if sim.graph_id != authored.graph_id or not _matching_ids(authored.compartments, sim.compartments) or not _matching_ids(authored.connections, sim.connections):
		return {"ok": false, "reason": "Saved habitat graph membership changed"}
	for room: Dictionary in authored.compartments:
		if not is_equal_approx(float(room.volume_m3), float(sim.compartments[room.id].volume_m3)):
			return {"ok": false, "reason": "Saved compartment volume differs from authored geometry"}
	for edge: Dictionary in authored.connections:
		if sim.connections[edge.id].a != edge.a or sim.connections[edge.id].b != edge.b:
			return {"ok": false, "reason": "Saved pressure endpoints changed"}
	for group: String in Simulation.GROUPS:
		var definitions: Variant = payload.world.infrastructure.get(group, [])
		if not definitions is Array or not _matching_ids(definitions, sim.get(group, {})):
			return {"ok": false, "reason": "Saved infrastructure membership changed: " + group}
		for source: Dictionary in definitions:
			for field: String in ["compartment_id", "circuit_id", "a", "b", "connection_id", "pump_id", "coolant_reservoir_id", "coolant_pump_id", "gas_source_id", "kind"]:
				if source.has(field) and sim[group][source.id].get(field) != source[field]:
					return {"ok": false, "reason": "Saved infrastructure topology changed: " + str(source.id)}
	var location: Dictionary = payload.convergence.location
	if str(play.player.entity_id) != PLAYER_ID or str(location.entity_id) != PLAYER_ID:
		return {"ok": false, "reason": "Physical and gameplay identities disagree"}
	if bool(location.get("is_interior", location.physics_domain == "2d")) and str(location.sector_id) != str(play.player.sector_id):
		return {"ok": false, "reason": "Physical and gameplay compartments disagree"}
	var expected_mass: float = float(payload.convergence.base_mass_kg) + _inventory_mass(play.inventory.items)
	if absf(float(location.mass_kg) - expected_mass) > 0.00001:
		return {"ok": false, "reason": "Saved body mass differs from its single carried inventory"}
	var bodies: Dictionary = payload.convergence.physical
	if bodies.has("actor"):
		# The native owner validates individual bodies; this adapter validates
		# their relation to inventory, sources, construction and gas boundaries.
		if not bodies.actor is Dictionary or str(bodies.actor.get("entity_id", "")) != PLAYER_ID or absf(float(bodies.actor.get("mass_kg", -1)) - expected_mass) > 0.00001:
			return {"ok": false, "reason": "Saved actor body contradicts its gameplay mass"}
		if int(bodies.actor.get("generation", -1)) != int(location.generation) or bodies.actor.get("physics_domain") != location.physics_domain:
			return {"ok": false, "reason": "Saved completed pose references another body generation"}
		if not Values.equivalent(bodies.get("location"), location):
			return {"ok": false, "reason": "Saved physical location and presentation copy disagree"}
		if absf(float(bodies.get("inventory_mass_kg", -1)) - _inventory_mass(play.inventory.items)) > 0.00001 or absf(float(bodies.get("base_mass_kg", -1)) - float(payload.convergence.base_mass_kg)) > 0.00001:
			return {"ok": false, "reason": "Physical and gameplay inventory ownership disagree"}
		var claims: Variant = bodies.get("source_claims")
		if not claims is Dictionary or claims.size() != play.salvaged.size():
			return {"ok": false, "reason": "Physical salvage claims differ from the resource journal"}
		for id: String in play.salvaged:
			if not claims.has(id) or not Values.equivalent(claims[id].get("items"), play.salvaged[id].items):
				return {"ok": false, "reason": "Recovered resource source has no matching physical contents receipt"}
		var placed: Variant = bodies.get("placed_records")
		if not placed is Dictionary or placed.size() != play.construction.placements.size():
			return {"ok": false, "reason": "Construction ledger differs from actual physical attachment owners"}
		for slot_id: String in play.construction.placements:
			var spec: Dictionary = play.construction.placements[slot_id]
			var body: Dictionary = placed.get(str(spec.entity_id), {})
			if body.is_empty() or body.get("kind") != spec.kind or absf(float(body.get("mass_kg", -1)) - float(spec.mass_kg)) > 0.00001 or str(body.get("state", {}).get("slot_id", "")) != slot_id:
				return {"ok": false, "reason": "A physical installation disagrees with its paid recipe or stored mass"}
			if str(body.state.get("habitat_sector_id", "")) != str(spec.sector_id):
				return {"ok": false, "reason": "Physical installation has moved away from its declared attachment sector"}
		var doors: Variant = bodies.get("doors")
		if not doors is Dictionary:
			return {"ok": false, "reason": "Saved physical pressure hatches are missing"}
		for route: Dictionary in payload.world.traversal:
			var id: String = str(route.connection_id)
			if not doors.get(id) is bool or bool(doors[id]) != (float(sim.connections[id].open_fraction) >= 0.5):
				return {"ok": false, "reason": "Saved physical hatch aperture disagrees with atmosphere topology"}
	if absf(float(sim.pending_s)) > 0.000001 or absf(float(sim.time_s) - float(payload.elapsed_s)) > 0.000001 or absf(float(play.time_s) - float(payload.elapsed_s)) > 0.000001:
		return {"ok": false, "reason": "Completed habitat clocks or queued debt disagree"}
	if str(stream.focus) != str(play.player.sector_id) or absf(float(stream.clock_s) - float(payload.elapsed_s)) > 0.000001:
		return {"ok": false, "reason": "Residency clock or focus differs from its completed authority"}
	if int(payload.integration.command_sequence) < int(sim.last_sequences.get("habitat-ui", 0)):
		return {"ok": false, "reason": "Hatch command replay fence regressed"}
	for source in [PLAYER_ID] + play.autonomy.actors.keys():
		if int(sim.last_sequences.get(source, 0)) > int(play.command_sequences.get(source, 0)):
			return {"ok": false, "reason": "Infrastructure acknowledgement lacks its issuer replay fence"}
	for source in play.command_sequences:
		if int(play.command_sequences[source]) < int(sim.last_sequences.get(source, 0)):
			return {"ok": false, "reason": "Gameplay replay fence regressed"}
	if payload.events.size() > MAX_EVENTS:
		return {"ok": false, "reason": "Saved event history exceeds its bound"}
	var previous: int = 0
	for event: Variant in payload.events:
		if not event is Dictionary or not event.get("message") is String or not event.get("payload") is Dictionary or not Values.integer_count(event.get("sequence")) or not Values.nonnegative(event.get("time_s")):
			return {"ok": false, "reason": "Saved event history contains an invalid record"}
		if int(event.sequence) <= previous or float(event.time_s) > float(payload.elapsed_s) + 0.000001:
			return {"ok": false, "reason": "Saved event order disagrees with completed time"}
		previous = int(event.sequence)
	if int(payload.integration.event_sequence) < previous:
		return {"ok": false, "reason": "Saved event producer fence regressed"}
	return {"ok": true}

func _build_interaction_points() -> void:
	_interaction_points.clear()
	for source: Dictionary in world.get("resources", []):
		_add_point(str(source.id), str(source.sector_id), "salvage", str(source.get("label", source.id)), _floor_position(str(source.sector_id), 0.30))
	for source: Dictionary in world.get("discoveries", []):
		_add_point(str(source.id), str(source.sector_id), "discovery", str(source.get("label", source.id)), _floor_position(str(source.sector_id), 0.60))
	for slot: Dictionary in world.get("construction_slots", []):
		_add_point(str(slot.id), str(slot.sector_id), "construction", str(slot.get("label", slot.id)), slot.position_m)
	for sector: Dictionary in world.sectors:
		_add_point(str(sector.id) + ":service_panel", str(sector.id), "service", "Local service interface", _floor_position(str(sector.id), 0.50))
	world["expedition_interactions"] = _interaction_points.values().duplicate(true)
	# These points are authored gameplay mounts, independent of image pixels.
	# Their canonical positions are also provided to physical geometry and view.

func _floor_position(sector_id: String, fraction: float) -> Array:
	var room: Dictionary = sector_by_id(sector_id)
	return [float(room.get("extent_m", [14.0, 8.0])[0]) * fraction, 1.15, 0.0]

func _add_point(id: String, room_id: String, kind: String, label: String, position: Array) -> void:
	var room: Dictionary = sector_by_id(room_id)
	var origin: Array = room.get("origin_m", [0.0, 0.0, 0.0])
	_interaction_points[id] = {"id": id, "sector_id": room_id, "kind": kind, "label": label, "position_m": position.duplicate(),
		"world_position_m": [float(origin[0]) + float(position[0]), float(origin[1]) + float(position[1]), float(origin[2]) + float(position[2])]}

func _check_access(action_id: String, target_id: String) -> Dictionary:
	if action_id in SELF_ACTIONS:
		return {"ok": true, "distance_m": 0.0}
	if not _inside():
		return {"ok": false, "reason": "Board the maintenance district and approach the local equipment"}
	var point: Dictionary = _live_point(_interaction_points.get(target_id, {}))
	if not point.is_empty() and str(point.get("sector_id", "")) != current_sector_id():
		return {"ok": false, "reason": "The physical source or mounting point is in another compartment"}
	if point.is_empty():
		point = _interaction_points.get(current_sector_id() + ":service_panel", {})
	if point.is_empty():
		return {"ok": false, "reason": "No registered physical interaction mount"}
	var distance: float = _distance(point.position_m)
	if distance > REACH_M:
		return {"ok": false, "reason": "Approach %s (%.1f m away; reach %.1f m)" % [str(point.label), distance, REACH_M], "distance_m": distance, "position_m": point.position_m}
	return {"ok": true, "distance_m": distance, "position_m": point.position_m}

func _resource_access() -> Dictionary:
	var result: Dictionary = {}
	if physical == null or not physical.has_method("resource_location"):
		return result
	for source: Dictionary in world.get("resources", []):
		var actual: Variant = physical.call("resource_location", str(source.id))
		if actual is Dictionary and not actual.is_empty() and str(actual.get("entity_id", "")) == str(source.id):
			result[str(source.id)] = actual.duplicate(true)
	return result

func _live_point(authored: Dictionary) -> Dictionary:
	var point: Dictionary = authored.duplicate(true)
	if point.is_empty() or point.kind != "salvage" or physical == null or not physical.has_method("resource_location"):
		return point
	var actual: Variant = physical.call("resource_location", str(point.id))
	if actual is Dictionary and not actual.is_empty() and str(actual.get("entity_id", "")) == str(point.id):
		for key: String in ["sector_id", "position_m", "world_position_m"]:
			if actual.has(key):
				point[key] = actual[key]
	return point

func _distance(point: Array) -> float:
	var position: Array = _location.get("position_m", [0.0, 0.0, 0.0])
	return Vector3(float(position[0]), float(position[1]), float(position[2])).distance_to(Vector3(float(point[0]), float(point[1]), float(point[2])))

func _inside() -> bool:
	return not _location.is_empty() and bool(_location.get("is_interior", _location.get("physics_domain") == "2d"))

func _exposure(snapshot_now: Dictionary) -> Dictionary:
	if _inside():
		return snapshot_now.get("compartments", {}).get(current_sector_id(), {}).duplicate(true)
	if bool(_location.get("aboard", not str(_location.get("vehicle_id", "")).is_empty())):
		# Closed cockpit boundary; ship life-support modelling is an explicit
		# future extension. It does not borrow gas from an unseen habitat room.
		return {"pressure_pa": 99000.0, "oxygen_partial_pa": 20790.0, "temperature_k": 291.0, "radiation_sv_s": 0.0, "fire_w": 0.0, "boundary": "sealed_spacecraft_cockpit"}
	return {"pressure_pa": 0.0, "oxygen_partial_pa": 0.0, "temperature_k": 250.0, "radiation_sv_s": 0.0000002, "fire_w": 0.0, "boundary": "external_vacuum"}

func _validate_location(value: Variant) -> Dictionary:
	if not value is Dictionary or not bool(JsonContract.validate(value).get("ok", false)):
		return {"ok": false, "reason": "Physical snapshot must contain finite portable data"}
	if str(value.get("entity_id", "")) != PLAYER_ID or value.get("physics_domain") not in ["2d", "3d"]:
		return {"ok": false, "reason": "A single active physical explorer identity is required"}
	for field: String in ["generation", "tick"]:
		if not Values.integer_count(value.get(field)):
			return {"ok": false, "reason": "Physical snapshot lacks " + field}
	if not JsonContract.vector(value.get("position_m"), 3) or not Values.finite_number(value.get("mass_kg")) or float(value.mass_kg) <= 0.0:
		return {"ok": false, "reason": "Invalid physical position or carried mass"}
	return {"ok": true}

func _sync_hatches() -> void:
	if physical != null and physical.has_method("sync_hatches"):
		physical.call("sync_hatches", simulation.snapshot())

func _sync_streaming() -> void:
	if streamer == null or simulation == null:
		return
	var difference: float = elapsed_s - float(streamer.clock_s)
	if difference > 0.0:
		streamer.advance_clock(difference)
	for sector: Dictionary in world.sectors:
		streamer.cache_sector_state(str(sector.id), simulation.compartment(str(sector.id)), elapsed_s)

func _collect_events() -> void:
	for event: Dictionary in simulation.take_events():
		var kind: String = str(event.get("event_type", "infrastructure"))
		_log(kind, str(event.get("message", kind.replace("_", " "))), event)
	for event: Dictionary in gameplay.take_events():
		_log(str(event.get("event_type", "gameplay")), str(event.get("message", "World state changed")), event)

func _log(kind: String, message: String, payload: Dictionary = {}) -> void:
	_event_sequence += 1
	events.append({"schema_version": 1, "tick": int(round(elapsed_s * 60.0)), "sequence": _event_sequence,
		"entity_id": PLAYER_ID, "generation": int(_location.get("generation", 0)), "event_type": kind, "time_s": elapsed_s,
		"message": message, "payload": payload.duplicate(true)})
	while events.size() > MAX_EVENTS:
		events.pop_front()

func _fail(reason: String, details: Dictionary = {}) -> Dictionary:
	last_error = reason
	var result: Dictionary = {"ok": false, "reason": reason}
	if not details.is_empty():
		result.detail = details
	return result

static func _reason(result: Dictionary) -> String:
	if result.has("reason") and not str(result.reason).is_empty():
		return str(result.reason)
	if result.has("message"):
		return str(result.message)
	if result.has("errors"):
		return "; ".join(PackedStringArray(result.errors))
	return "Operation was rejected"

static func _matching_ids(authored: Array, actual: Dictionary) -> bool:
	if authored.size() != actual.size():
		return false
	var found: Dictionary = {}
	for row: Variant in authored:
		if not row is Dictionary or not row.has("id") or not actual.has(row.id) or found.has(row.id):
			return false
		found[row.id] = true
	return true

static func _inventory_mass(items: Dictionary) -> float:
	var account = preload("res://gameplay/construction/resource_account.gd").new()
	var result: Dictionary = account.setup(items)
	return account.mass_kg() if result.ok else -1.0
