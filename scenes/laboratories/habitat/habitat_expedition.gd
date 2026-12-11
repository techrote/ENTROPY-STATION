extends RefCounted
## ES-003 integration adapter: authoritative graph/gameplay, replaceable presentation.
## This survey controller owns no rigid body. Mission 001 consumes the event outbox.
const Generator = preload("res://core/world/orbital_generator.gd")
const Simulation = preload("res://simulation/habitat/habitat_simulation.gd")
const Scenarios = preload("res://simulation/habitat/habitat_scenarios.gd")
const Gameplay = preload("res://gameplay/habitat/expedition_gameplay.gd")
const SaveStore = preload("res://core/persistence/habitat_save_store.gd")
const Streamer = preload("res://core/streaming/sector_streamer.gd")

const SAVE_PATH: String = "user://es-habitat-003/expedition.json"
const STEP_S: float = 0.1
const MAX_STEPS_PER_FRAME: int = 30
const MAX_LOG_ROWS: int = 180
const MAX_PENDING_S: float = 86400.0
const EXPLORER_BASE_MASS_KG: float = 100.0

var world: Dictionary = {}
var simulation = null
var gameplay = null
var streamer = null
var player_entity: Dictionary = {}
var events: Array = []
var physics_outbox: Array = []
var elapsed_s: float = 0.0
var pending_s: float = 0.0
var paused: bool = false
var time_scale: float = 1.0
var save_revision: int = 0
var command_sequence: int = 0
var _event_sequence: int = 0
var _stream_update_s: float = 0.0
var ready: bool = false
var last_error: String = ""

func start(seed: int = 31003, difficulty: String = "relaxed") -> Dictionary:
	var candidate_world: Dictionary = Generator.generate(seed)
	var valid: Dictionary = Generator.validate(candidate_world)
	if not valid.get("ok", false):
		return _fail("Generated district validation failed", valid)
	var candidate_sim = Simulation.new()
	var result: Dictionary = candidate_sim.load_graph(candidate_world.graph)
	if not result.get("ok", false):
		return _fail("Habitat graph rejected", result)
	var config: Dictionary = candidate_world.get("infrastructure", {})
	if not config.has("machines"):
		config = Scenarios.demo_infrastructure(candidate_world.get("roles", {}))
	candidate_world["infrastructure"] = config.duplicate(true)
	result = candidate_sim.configure_infrastructure(config)
	if not result.get("ok", false):
		return _fail("Infrastructure configuration rejected", result)
	var candidate_game = Gameplay.new()
	var spawn: String = str(candidate_world.get("start_sector_id", candidate_world.roles.dock))
	result = candidate_game.setup(candidate_world, spawn, difficulty)
	if not result.get("ok", false):
		return _fail("Gameplay setup rejected", result)
	candidate_game.set_infrastructure_bridge(Callable(candidate_sim, "command"))
	candidate_game.refresh_environment(candidate_sim.snapshot())
	var candidate_stream = Streamer.new()
	result = candidate_stream.configure(candidate_world)
	if not result.get("ok", false):
		return _fail("Sector streaming setup rejected", result)
	candidate_stream.set_focus(spawn)
	world = candidate_world
	simulation = candidate_sim
	gameplay = candidate_game
	streamer = candidate_stream
	player_entity = _new_player(spawn)
	_sync_carried_mass()
	elapsed_s = 0.0
	pending_s = 0.0
	events = []
	physics_outbox = []
	command_sequence = 1000000
	_event_sequence = 0
	save_revision = 0
	_stream_update_s = 0.0
	paused = false
	ready = true
	last_error = ""
	_log("arrival", "Docked at the maintenance entrance. The pressure suit is sealed. Survey the district, recover components and restore a refuge.")
	_sync_streaming()
	return {"ok": true, "world_id": world.world_id, "sector_id": spawn}

func _new_player(sector_id: String) -> Dictionary:
	var sector: Dictionary = sector_by_id(sector_id)
	var extent: Array = sector.get("extent_m", [18.0, 8.0])
	return {
		"schema_version": 1, "entity_id": "player:explorer", "sector_id": sector_id,
		"kind": "astronaut", "physics_domain": "none", "generation": 0,
		"pose_m": {"position_xyz": [float(extent[0])*0.25, float(extent[1])*0.45, 0.0],
			"quaternion_xyzw": [0.0, 0.0, 0.0, 1.0]},
		"linear_velocity_m_s": [0.0, 0.0, 0.0],
		"angular_velocity_rad_s": [0.0, 0.0, 0.0], "mass_kg": EXPLORER_BASE_MASS_KG,
		"state": {"controller": "habitat_inspection", "physical_integration": "pending_001","base_mass_kg":EXPLORER_BASE_MASS_KG}
	}

func advance(real_delta_s: float) -> Dictionary:
	if not ready:
		return {"ok": false, "reason": "Expedition has not started"}
	if not is_finite(real_delta_s) or real_delta_s < 0.0:
		return _fail("Invalid elapsed time")
	if not is_finite(time_scale) or time_scale not in [1.0,2.0,5.0,20.0]:
		return _fail("Invalid simulation time scale")
	if paused:
		return {"ok": true, "steps": 0, "paused": true}
	var added_time: float = real_delta_s * time_scale
	if not is_finite(added_time) or not is_finite(pending_s+added_time) or pending_s+added_time > MAX_PENDING_S:
		return _fail("Queued simulation time exceeds the laboratory's one-day reconciliation bound")
	pending_s += added_time
	var steps: int = 0
	while pending_s + 1e-10 >= STEP_S and steps < MAX_STEPS_PER_FRAME:
		var previous_simulation: Dictionary = simulation.snapshot()
		var previous_gameplay: Dictionary = gameplay.snapshot()
		var result: Dictionary = simulation.advance(STEP_S)
		if not result.get("ok", false):
			_restore_failed_step(previous_simulation,previous_gameplay)
			paused = true
			return _fail("Simulation stopped after a rejected step", result)
		var env: Dictionary = simulation.snapshot()
		gameplay.refresh_environment(env)
		result = gameplay.advance(STEP_S, env)
		if not result.get("ok", false):
			_restore_failed_step(previous_simulation,previous_gameplay)
			paused = true
			return _fail("Gameplay stopped after a rejected step", result)
		pending_s = maxf(0.0, pending_s - STEP_S)
		elapsed_s += STEP_S
		_stream_update_s += STEP_S
		steps += 1
		_sync_carried_mass()
		_collect_events()
		if _stream_update_s + 1e-10 >= 1.0:
			_sync_streaming()
			_stream_update_s = 0.0
	return {"ok": true, "steps": steps, "elapsed_s": elapsed_s, "pending_s": pending_s}

func _restore_failed_step(previous_simulation: Dictionary, previous_gameplay: Dictionary) -> void:
	# Recovery uses the same authorities, never a hidden alternate solver.
	var physical: Dictionary = simulation.restore(previous_simulation)
	var play: Dictionary = gameplay.restore(previous_gameplay,world)
	gameplay.set_infrastructure_bridge(Callable(simulation,"command"))
	gameplay.refresh_environment(simulation.snapshot())
	if not physical.get("ok",false) or not play.get("ok",false):
		ready = false
		push_error("Failed to roll back a rejected expedition step")

func queue_wait(seconds: float) -> Dictionary:
	if not is_finite(seconds) or seconds < 0.0 or seconds > 3600.0:
		return _fail("Wait duration must be between 0 and 3600 seconds")
	if not is_finite(pending_s+seconds) or pending_s+seconds > MAX_PENDING_S:
		return _fail("Queued time must be processed before scheduling more than one day")
	pending_s += seconds
	return {"ok": true, "pending_s": pending_s}

func move_local(direction: Vector2, delta_s: float) -> void:
	if not ready or paused or delta_s <= 0.0 or not is_finite(delta_s):
		return
	if not direction.is_finite():
		return
	var sector: Dictionary = sector_by_id(current_sector_id())
	var extent: Array = sector.get("extent_m", [18.0, 8.0])
	var position: Array = player_entity.pose_m.position_xyz
	var velocity: Vector2 = direction.limit_length(1.0) * 1.8
	position[0] = clampf(float(position[0]) + velocity.x*delta_s, 0.6, float(extent[0])-0.6)
	position[1] = clampf(float(position[1]) + velocity.y*delta_s, 0.6, float(extent[1])-0.6)
	player_entity.linear_velocity_m_s = [velocity.x, velocity.y, 0.0]

func current_sector_id() -> String:
	return str(player_entity.get("sector_id", ""))

func sector_by_id(sector_id: String) -> Dictionary:
	for row in world.get("sectors", []):
		if str(row.id) == sector_id:
			return row.duplicate(true)
	return {}

func environment() -> Dictionary:
	return simulation.compartment(current_sector_id()) if ready else {}

func status() -> Dictionary:
	if not ready:
		return {"ready": false, "error": last_error}
	var value: Dictionary = gameplay.status()
	value["elapsed_s"] = elapsed_s
	value["pending_s"] = pending_s
	value["paused"] = paused
	value["time_scale"] = time_scale
	value["room"] = sector_by_id(current_sector_id())
	value["environment"] = environment()
	value["inspection_position_m"] = player_entity.pose_m.position_xyz.duplicate()
	value["save_revision"] = save_revision
	return value

func actions() -> Array:
	if not ready:
		return []
	gameplay.refresh_environment(simulation.snapshot())
	return gameplay.available_actions(current_sector_id())

func perform(action_id: String, target_id: String = "", params: Dictionary = {}) -> Dictionary:
	if not ready:
		return _fail("Expedition has not started")
	gameplay.refresh_environment(simulation.snapshot())
	var result: Dictionary = gameplay.perform(action_id, target_id, params)
	if result.get("ok", false):
		_log("action", str(result.get("message", action_id.replace("_", " ").capitalize())), {"action_id": action_id, "target_id": target_id, "receipt": result})
	else:
		_log("rejected", _receipt_reason(result), {"action_id": action_id, "target_id": target_id})
	gameplay.refresh_environment(simulation.snapshot())
	_sync_carried_mass()
	_collect_events()
	return result

func _sync_carried_mass() -> void:
	if gameplay != null and not player_entity.is_empty() and player_entity.get("physics_domain")=="none":
		player_entity.mass_kg = EXPLORER_BASE_MASS_KG + gameplay.inventory.mass_kg()

func exits() -> Array:
	var result: Array = []
	if not ready:
		return result
	var sim: Dictionary = simulation.snapshot()
	var connections: Dictionary = sim.get("connections", {})
	for edge in world.get("traversal", []):
		var a: String = str(edge.get("a", ""))
		var b: String = str(edge.get("b", ""))
		if current_sector_id() not in [a, b]:
			continue
		var target: String = b if a == current_sector_id() else a
		var connection_id: String = str(edge.get("connection_id", edge.get("id", "")))
		var connection: Dictionary = connections.get(connection_id, {})
		var target_room: Dictionary = sector_by_id(target)
		var target_env: Dictionary = simulation.compartment(target)
		var row: Dictionary = edge.duplicate(true)
		row["target_id"] = target
		row["connection_id"] = connection_id
		row["label"] = target_room.get("label", target)
		row["open_fraction"] = float(connection.get("open_fraction", 0.0))
		row["pressure_delta_pa"] = float(environment().get("pressure_pa", 0.0))-float(target_env.get("pressure_pa", 0.0))
		row["target_pressure_pa"] = float(target_env.get("pressure_pa", 0.0))
		result.append(row)
	return result

func set_hatch(connection_id: String, opened: bool) -> Dictionary:
	if not ready:
		return _fail("Expedition has not started")
	var allowed: bool = false
	for edge in exits():
		if edge.connection_id == connection_id:
			allowed = true
	if not allowed:
		return _fail("The hatch is not accessible from this compartment")
	command_sequence += 1
	var sim: Dictionary = simulation.snapshot()
	var command: Dictionary = {
		"source_id": "habitat-ui", "sequence": command_sequence, "action": "set_connection", "target_id": connection_id,
		"open_fraction": 1.0 if opened else 0.0,
		"expected_generation": int(sim.get("generation", 0))
	}
	var result: Dictionary = simulation.command(command)
	if result.get("ok", false):
		_log("hatch", ("Opened " if opened else "Closed ") + connection_id + ". Pressure exchange follows the actual gas state.")
	else:
		_log("rejected", _receipt_reason(result))
	gameplay.refresh_environment(simulation.snapshot())
	_collect_events()
	return result

func travel(target_id: String) -> Dictionary:
	if not ready:
		return _fail("Expedition has not started")
	var selected: Dictionary = {}
	for edge in exits():
		if edge.target_id == target_id:
			selected = edge
	if selected.is_empty():
		return _fail("Only an adjacent connected compartment can be entered")
	if distance_to_exit(target_id) > 1.8:
		return _fail("Approach the hatch before crossing")
	if float(selected.open_fraction) < 0.99:
		return _fail("Open the pressure hatch before crossing")
	gameplay.refresh_environment(simulation.snapshot())
	var result: Dictionary = gameplay.enter_compartment(target_id)
	if not result.get("ok", false):
		_log("rejected", _receipt_reason(result))
		return result
	var previous: String = current_sector_id()
	player_entity.sector_id = target_id
	player_entity.generation = int(player_entity.generation) + 1
	var target: Dictionary = sector_by_id(target_id)
	var extent: Array = target.get("extent_m", [18.0, 8.0])
	var anchor: Array = selected.a_anchor_m if str(selected.a) == target_id else selected.b_anchor_m
	player_entity.pose_m.position_xyz = [clampf(float(anchor[0]), 0.6, float(extent[0])-0.6), clampf(float(anchor[1]), 0.6, float(extent[1])-0.6), 0.0]
	player_entity.linear_velocity_m_s = [0.0, 0.0, 0.0]
	streamer.set_focus(target_id)
	_log("travel", "Entered " + str(target.get("label", target_id)), {"from_sector": previous, "to_sector": target_id})
	_sync_streaming()
	return {"ok": true, "sector_id": target_id}

func exit_anchor(target_id: String) -> Vector2:
	for edge in exits():
		if str(edge.target_id) == target_id:
			var anchor: Array = edge.a_anchor_m if str(edge.a) == current_sector_id() else edge.b_anchor_m
			return Vector2(float(anchor[0]), float(anchor[1]))
	return Vector2(INF, INF)

func distance_to_exit(target_id: String) -> float:
	var anchor: Vector2 = exit_anchor(target_id)
	if not anchor.is_finite():
		return INF
	var position: Array = player_entity.pose_m.position_xyz
	return Vector2(float(position[0]),float(position[1])).distance_to(anchor)

func set_difficulty(mode: String) -> Dictionary:
	if mode not in ["relaxed", "standard", "demanding"]:
		return _fail("Unknown survival profile")
	var result: Dictionary = gameplay.perform("set_difficulty", "", {"difficulty": mode})
	if result.get("ok", false):
		_log("settings", "Survival profile: " + mode)
	return result

func snapshot() -> Dictionary:
	return {
		"schema_version": 1, "world": world.duplicate(true),
		"simulation": simulation.snapshot(), "gameplay": gameplay.snapshot(),
		"player_entity": player_entity.duplicate(true),
		"streaming": streamer.snapshot(), "elapsed_s": elapsed_s,
		"events": events.duplicate(true),
		"integration": {"pending_s": pending_s, "paused": paused, "time_scale": time_scale,
			"command_sequence": command_sequence, "event_sequence": _event_sequence}
	}

func save_to(path: String = SAVE_PATH) -> Dictionary:
	if not ready:
		return _fail("Expedition has not started")
	_sync_streaming()
	var result: Dictionary = SaveStore.save(path, snapshot(), save_revision)
	if result.get("ok", false):
		save_revision = int(result.get("revision", save_revision + 1))
		_log("save", "Expedition saved atomically (revision %d)." % save_revision)
	else:
		_log("rejected", "Save was not published: " + _receipt_reason(result))
	return result

func load_from(path: String = SAVE_PATH) -> Dictionary:
	var content_ids: Array = []
	if ready:
		for item in world.get("content_catalog", []):
			content_ids.append(str(item.get("content_id", "")) if item is Dictionary else str(item))
	var result: Dictionary = SaveStore.load_save(path, content_ids)
	if not result.get("ok", false):
		return _fail("Saved expedition could not be loaded", result)
	var restored: Dictionary = restore(result.payload)
	if not restored.get("ok", false):
		return restored
	save_revision = int(result.get("revision", 0))
	_log("load", ("Recovered the previous committed save" if result.get("recovered", false) else "Resumed the saved expedition") + " (revision %d)." % save_revision)
	return {"ok": true, "revision": save_revision, "recovered": result.get("recovered", false)}

func restore(payload: Dictionary) -> Dictionary:
	# Stage every authority; a rejected save never mutates the running expedition.
	var payload_check: Dictionary = SaveStore.validate_payload(payload)
	if not payload_check.get("ok", false):
		return _fail("Saved expedition failed validation", payload_check)
	for required in ["world", "simulation", "gameplay", "player_entity", "streaming", "elapsed_s"]:
		if not payload.has(required):
			return _fail("Incomplete expedition snapshot: " + required)
	if not payload.world is Dictionary or not payload.player_entity is Dictionary:
		return _fail("Invalid snapshot shapes")
	var validation: Dictionary = Generator.validate(payload.world)
	if not validation.get("ok", false):
		return _fail("Saved world is invalid", validation)
	var candidate_sim = Simulation.new()
	var result: Dictionary = candidate_sim.restore(payload.simulation)
	if not result.get("ok", false):
		return _fail("Saved simulation is invalid", result)
	var candidate_game = Gameplay.new()
	var room_id: String = str(payload.player_entity.get("sector_id", ""))
	if payload.player_entity.get("entity_id") != "player:explorer" or payload.player_entity.get("physics_domain") != "none":
		return _fail("The habitat laboratory cannot adopt another physical authority")
	result = candidate_game.setup(payload.world, room_id, "relaxed")
	if not result.get("ok", false):
		return _fail("Saved gameplay setup is invalid", result)
	result = candidate_game.restore(payload.gameplay)
	if not result.get("ok", false):
		return _fail("Saved gameplay is invalid", result)
	if str(candidate_game.snapshot().get("player", {}).get("sector_id", "")) != room_id:
		return _fail("Saved player authorities disagree on compartment")
	if int(candidate_game.snapshot().player.generation) != int(payload.player_entity.generation):
		return _fail("Saved player generation fences disagree")
	var player_position: Array = payload.player_entity.pose_m.position_xyz
	var saved_room: Dictionary = Generator.sector(payload.world,room_id)
	if float(player_position[0]) < 0.0 or float(player_position[0]) > float(saved_room.extent_m[0]) or float(player_position[1]) < 0.0 or float(player_position[1]) > float(saved_room.extent_m[1]) or absf(float(player_position[2])) > 0.000001:
		return _fail("Saved survey position is outside its compartment")
	candidate_game.set_infrastructure_bridge(Callable(candidate_sim, "command"))
	candidate_game.refresh_environment(candidate_sim.snapshot())
	var candidate_stream = Streamer.new()
	result = candidate_stream.restore(payload.streaming, payload.world)
	if not result.get("ok", false):
		return _fail("Saved streaming state is invalid", result)
	var authority_check: Dictionary = _validate_authority_links(payload,candidate_sim.snapshot(),candidate_game.snapshot(),candidate_stream.snapshot())
	if not authority_check.get("ok",false):
		return _fail("Saved authorities are inconsistent",authority_check)
	var saved_elapsed: float = float(payload.elapsed_s)
	var integration: Dictionary = payload.get("integration", {})
	var saved_pending: float = float(integration.get("pending_s", 0.0))
	var saved_scale: float = float(integration.get("time_scale", 1.0))
	if not is_finite(saved_elapsed) or saved_elapsed < 0.0 or not is_finite(saved_pending) or saved_pending < 0.0 or saved_pending>MAX_PENDING_S or saved_scale not in [1.0, 2.0, 5.0, 20.0]:
		return _fail("Invalid saved simulation clock")
	world = payload.world.duplicate(true)
	simulation = candidate_sim
	gameplay = candidate_game
	streamer = candidate_stream
	player_entity = payload.player_entity.duplicate(true)
	elapsed_s = saved_elapsed
	pending_s = saved_pending
	time_scale = saved_scale
	paused = bool(integration.get("paused", false))
	command_sequence = int(integration.get("command_sequence", 1000000))
	_event_sequence = int(integration.get("event_sequence", 0))
	events = payload.get("events", []).duplicate(true)
	physics_outbox = []
	ready = true
	last_error = ""
	return {"ok": true}

func _validate_authority_links(payload: Dictionary, physical: Dictionary, play: Dictionary, streaming: Dictionary) -> Dictionary:
	var authored: Dictionary = payload.world.graph
	if physical.graph_id != authored.graph_id:
		return {"ok":false,"reason":"Physical graph identity does not match the authored world"}
	if not _matching_ids(authored.compartments,physical.compartments) or not _matching_ids(authored.connections,physical.connections):
		return {"ok":false,"reason":"Physical graph membership does not match the authored topology"}
	for compartment in authored.compartments:
		var actual: Dictionary = physical.compartments[compartment.id]
		if not is_equal_approx(float(actual.volume_m3),float(compartment.volume_m3)):
			return {"ok":false,"reason":"Compartment volume differs from authored geometry"}
	for connection in authored.connections:
		var actual: Dictionary = physical.connections[connection.id]
		if actual.a != connection.a or actual.b != connection.b:
			return {"ok":false,"reason":"Physical pressure boundary has different endpoints"}
	var configuration: Variant = payload.world.get("infrastructure")
	if not configuration is Dictionary:
		return {"ok":false,"reason":"Authored infrastructure configuration is missing"}
	for group in Simulation.GROUPS:
		if not configuration.get(group,[]) is Array or not _matching_ids(configuration.get(group,[]),physical.get(group,{})):
			return {"ok":false,"reason":"Physical infrastructure membership differs from world content: "+str(group)}
		for authored_row in configuration.get(group,[]):
			var actual: Dictionary = physical[group][authored_row.id]
			for field in ["compartment_id","circuit_id","a","b","connection_id","pump_id","coolant_reservoir_id","coolant_pump_id","gas_source_id","kind"]:
				if authored_row.has(field) and actual.get(field)!=authored_row[field]:
					return {"ok":false,"reason":"Physical infrastructure topology differs from authored content: "+str(authored_row.id)+"."+str(field)}
	if not is_equal_approx(float(payload.player_entity.mass_kg),EXPLORER_BASE_MASS_KG+gameplay_mass(play.inventory.items)):
		return {"ok":false,"reason":"Persistent explorer mass does not include the carried inventory"}
	if absf(float(physical.pending_s))>0.000001:
		return {"ok":false,"reason":"The integrated clock owns queued time; a second simulation debt cannot be adopted"}
	if streaming.focus != payload.player_entity.sector_id or float(streaming.clock_s)>float(payload.elapsed_s)+0.000001:
		return {"ok":false,"reason":"Streaming focus or time is ahead of the authoritative expedition"}
	var integration: Dictionary = payload.get("integration",{})
	var ui_sequence: int = int(integration.get("command_sequence",1000000))
	if ui_sequence < int(physical.last_sequences.get("habitat-ui",0)):
		return {"ok":false,"reason":"Hatch command replay fence predates acknowledged commands"}
	for source in play.command_sequences:
		if int(play.command_sequences[source])<int(physical.last_sequences.get(source,0)):
			return {"ok":false,"reason":"Gameplay replay fence predates acknowledged infrastructure work"}
	for source in ["player:explorer"]+play.autonomy.actors.keys():
		if int(physical.last_sequences.get(source,0))>int(play.command_sequences.get(source,0)):
			return {"ok":false,"reason":"Acknowledged infrastructure issuer is missing from gameplay custody"}
	for clock in [play.survival.state.elapsed_s,play.autonomy.elapsed_s]:
		if absf(float(clock)-float(payload.elapsed_s))>0.000001:
			return {"ok":false,"reason":"Survival or inhabitant clock disagrees with completed time"}
	var rows: Array = payload.get("events",[])
	if rows.size()>MAX_LOG_ROWS:
		return {"ok":false,"reason":"Saved event journal exceeds its bounded history"}
	var previous_sequence: int = 0
	for row in rows:
		if not row is Dictionary or not row.get("message") is String or not row.get("event_type") is String or not row.get("payload") is Dictionary:
			return {"ok":false,"reason":"Saved event journal contains an invalid envelope"}
		if not _counter(row.get("sequence")) or not _counter(row.get("tick")) or not _counter(row.get("generation")):
			return {"ok":false,"reason":"Saved event journal contains an invalid replay counter"}
		if not (row.get("time_s") is float or row.get("time_s") is int) or not is_finite(float(row.time_s)) or float(row.time_s)<0.0 or float(row.time_s)>float(payload.elapsed_s)+0.000001:
			return {"ok":false,"reason":"Saved event journal time is outside completed history"}
		if int(row.sequence)<=previous_sequence:
			return {"ok":false,"reason":"Saved event sequence is duplicated or unordered"}
		previous_sequence=int(row.sequence)
	if int(integration.get("event_sequence",0))<previous_sequence:
		return {"ok":false,"reason":"Saved event producer fence predates its own journal"}
	return {"ok":true}

static func _matching_ids(authored: Array, actual: Dictionary) -> bool:
	if authored.size()!=actual.size():
		return false
	var seen: Dictionary = {}
	for row in authored:
		if not row is Dictionary or not row.has("id") or not actual.has(row.id) or seen.has(row.id):
			return false
		seen[row.id]=true
	return true

static func _counter(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)>=0.0 and float(value)==floorf(float(value))

static func gameplay_mass(items: Dictionary) -> float:
	var account = preload("res://gameplay/construction/resource_account.gd").new()
	var configured: Dictionary = account.setup(items)
	return account.mass_kg() if configured.get("ok",false) else -1.0

func _sync_streaming() -> void:
	if streamer == null:
		return
	# All pressure-connected compartments remain on one solver authority.
	# Residency changes presentation cost; it cannot erase coupled physical evolution.
	var snapshot_now: Dictionary = simulation.snapshot()
	var clock: Dictionary = streamer.snapshot()
	var clock_s: float = float(clock.get("time_s", clock.get("clock_s", 0.0)))
	if elapsed_s > clock_s:
		streamer.advance_clock(elapsed_s - clock_s)
	for sector in world.get("sectors", []):
		streamer.cache_sector_state(str(sector.id), simulation.compartment(str(sector.id)), elapsed_s)

func _collect_events() -> void:
	for event in simulation.take_events():
		var event_type: String = str(event.get("event_type", event.get("type", "infrastructure")))
		_log(event_type, str(event.get("message", event_type.replace("_", " "))), event)
	for request in simulation.take_force_requests():
		physics_outbox.append(request.duplicate(true))
	for request in gameplay.take_physical_requests():
		physics_outbox.append(request.duplicate(true))
	if physics_outbox.size() > 512:
		physics_outbox = physics_outbox.slice(physics_outbox.size()-512)
	if gameplay.has_method("take_events"):
		for event in gameplay.take_events():
			_log(str(event.get("event_type", "gameplay")), str(event.get("message", event.get("event_type", "Game state changed"))), event)

func take_physics_requests() -> Array:
	var result: Array = []
	var current_tick: int = int(floor(elapsed_s*60.0))
	for request in physics_outbox:
		if request.get("event_type")=="physical_attack_request" and current_tick>int(request.get("payload",{}).get("expires_tick",-1)):
			continue
		result.append(request.duplicate(true))
	physics_outbox.clear()
	return result

func _log(kind: String, message: String, payload: Dictionary = {}) -> void:
	_event_sequence += 1
	events.append({"schema_version": 1, "tick": int(round(elapsed_s*60.0)),
		"sequence": _event_sequence, "entity_id": "player:explorer",
		"generation": int(player_entity.get("generation", 0)),
		"event_type": kind, "time_s": elapsed_s, "message": message,
		"payload": payload.duplicate(true)})
	if events.size() > MAX_LOG_ROWS:
		events.pop_front()

func _fail(reason: String, detail: Dictionary = {}) -> Dictionary:
	last_error = reason
	var result: Dictionary = {"ok": false, "reason": reason}
	if not detail.is_empty():
		result["detail"] = detail.duplicate(true)
	return result

static func _receipt_reason(receipt: Dictionary) -> String:
	if receipt.has("reason"):
		return str(receipt.reason)
	if receipt.has("message"):
		return str(receipt.message)
	if receipt.has("errors"):
		return "; ".join(PackedStringArray(receipt.errors))
	return "Operation was rejected"

