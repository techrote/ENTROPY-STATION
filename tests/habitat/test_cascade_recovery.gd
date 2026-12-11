extends SceneTree
## Full generated-world fault/recovery expedition. Every mutation is a player
## action, spatial traversal, elapsed time or genuine save/load operation.
const Expedition = preload("res://scenes/laboratories/habitat/habitat_expedition.gd")
const Values = preload("res://gameplay/habitat/habitat_values.gd")
var checks: int = 0
var failures: Array = []
var findings: Dictionary = {}
var witnessed_events: Array = []
var witnessed_sequence: int = 0
var physical_request_counts: Dictionary = {}
var witnessed_actions: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)
	return condition

func _ok(result: Dictionary, message: String) -> bool:
	return _check(bool(result.get("ok", false)), message + " :: " + JSON.stringify(result))

func _capture(expedition: RefCounted) -> void:
	for event in expedition.events:
		if int(event.sequence) <= witnessed_sequence:
			continue
		witnessed_sequence = int(event.sequence)
		if str(event.event_type) in ["thermal_trip", "breaker_trip", "robot_isolation", "robot_repair", "inhabitant_moved"]:
			witnessed_events.append(event.duplicate(true))
	for request in expedition.take_physics_requests():
		var kind: String = str(request.get("event_type", "unknown"))
		physical_request_counts[kind] = int(physical_request_counts.get(kind, 0)) + 1

func _wait(expedition: RefCounted, seconds: float, record_check: bool = true) -> bool:
	var result: Dictionary = expedition.queue_wait(seconds)
	if not result.ok:
		return _ok(result, "Queue real elapsed time")
	var calls: int = 0
	while float(expedition.pending_s) >= 0.1 - 1e-8 and calls < 4000:
		result = expedition.advance(0.0)
		if not result.ok:
			return _ok(result, "Advance real graph and gameplay")
		_capture(expedition)
		calls += 1
	if record_check:
		return _check(calls < 4000, "Recovery simulation drains retained time debt")
	return calls < 4000

func _go(expedition: RefCounted, alias: String) -> bool:
	var target: String = str(expedition.world.roles[alias])
	var edge: Dictionary = {}
	for candidate in expedition.exits():
		if candidate.target_id == target:
			edge = candidate
	if not _check(not edge.is_empty(), "Generated route exists to " + alias):
		return false
	if not _ok(expedition.set_hatch(str(edge.connection_id), true), "Open pressure boundary to " + alias):
		return false
	var steps: int = 0
	while expedition.distance_to_exit(target) > 1.3 and steps < 1000:
		var position: Array = expedition.player_entity.pose_m.position_xyz
		var direction: Vector2 = expedition.exit_anchor(target) - Vector2(float(position[0]), float(position[1]))
		expedition.move_local(direction.normalized(), 0.1)
		var result: Dictionary = expedition.advance(0.1)
		if not result.ok:
			return _ok(result, "Advance while walking to " + alias)
		_capture(expedition)
		steps += 1
	if not _check(steps < 1000, "Continuous physical-coordinate approach to " + alias):
		return false
	if not _ok(expedition.travel(target), "Cross local hatch into " + alias):
		return false
	return _ok(expedition.set_hatch(str(edge.connection_id), false), "Reseal pressure boundary behind explorer")

func _action(expedition: RefCounted, action: String, target: String = "") -> bool:
	# This is the same public action collection the playable scene turns into
	# buttons. Execute its exact public parameters, not a hidden backend action.
	var offered: Dictionary = {}
	for candidate in expedition.actions():
		if str(candidate.id) == action and str(candidate.get("target_id", "")) == target:
			offered = candidate
	if not _check(not offered.is_empty(), "Recovery interaction is offered in the current room: " + action):
		return false
	if not _check(bool(offered.get("enabled", false)), "Recovery interaction is enabled in the current room: " + action):
		return false
	witnessed_actions.append({"action_id": offered.id, "target_id": offered.target_id, "label": offered.label,
		"sector_id": expedition.current_sector_id(), "time_s": expedition.elapsed_s, "enabled": offered.enabled,
		"params": offered.get("params", {}).duplicate(true)})
	var result: Dictionary = expedition.perform(str(offered.id), str(offered.target_id), offered.get("params", {}))
	_capture(expedition)
	return _ok(result, "Local player recovery action " + action)

func _campaign() -> void:
	var expedition = Expedition.new()
	if not _ok(expedition.start(31003, "standard"), "Start actual generated world with standard survival"):
		return
	_check(expedition.world.sectors.size() == 10, "Real ten-sector district is the test environment")
	_check(expedition.gameplay.survival.difficulty == "standard", "Recovery does not reduce survival complexity")
	if not _go(expedition, "vestibule") or not _go(expedition, "workshop"):
		return
	_action(expedition, "observe", "anchorage:coolant_observation")
	_action(expedition, "decipher", "anchorage:coolant_observation")
	_action(expedition, "salvage", "anchorage:workshop_salvage")
	if not _go(expedition, "service_bypass"):
		return
	_action(expedition, "salvage", "anchorage:bypass_salvage")
	if not _go(expedition, "workshop") or not _go(expedition, "switchroom"):
		return
	_action(expedition, "diagnose", "anchorage:generator")
	_action(expedition, "replace_fuse", "anchorage:generator")
	_action(expedition, "reset_breaker", "anchorage:service_bus")
	_action(expedition, "restore_ventilation", "anchorage:ventilator")
	_check(expedition.gameplay.inventory.count("fuse") == 0, "Initial energisation consumes the recovered fuse")
	_check(expedition.simulation.snapshot().pipes["anchorage:coolant_return"].damaged, "The causal coolant fault remains genuinely unrepaired")
	_check(expedition.gameplay.inventory.count("coolant_patch") == 1 and expedition.gameplay.inventory.count("coolant_canister") == 1, "Recovery supplies are finite carried items, not injected state")
	var energized_s: float = expedition.elapsed_s
	var observation_calls: int = 0
	while observation_calls < 300:
		if not _wait(expedition, 3.0, false):
			return
		var machine: Dictionary = expedition.simulation.machine("anchorage:generator")
		if bool(machine.tripped) or not bool(machine.enabled):
			break
		observation_calls += 1
	# Let the slower protective controller finish its own causal step.
	_wait(expedition, 1.0)
	var failed: Dictionary = expedition.simulation.snapshot()
	findings.fault = {"elapsed_s": expedition.elapsed_s, "since_energised_s": expedition.elapsed_s - energized_s,
		"generator": failed.machines["anchorage:generator"], "coolant_kg": failed.reservoirs["anchorage:coolant_reservoir"].mass_kg,
		"breaker": failed.circuits["anchorage:service_bus"], "robot": expedition.gameplay.autonomy.snapshot().actors["anchorage:maintenance_robot"]}
	_check(observation_calls < 300, "Unrepaired loop develops an actual protective response")
	_check(float(failed.reservoirs["anchorage:coolant_reservoir"].mass_kg) < 0.01, "Real coolant depletion causes the fault")
	if not _check(bool(failed.machines["anchorage:generator"].tripped), "Generator thermal protection latches from actual heat"):
		return
	_check(not failed.circuits["anchorage:service_bus"].breaker_closed, "Thermal trip isolates the shared electrical bus")
	_check(float(failed.machines["anchorage:ventilator"].delivered_w) == 0.0, "Cascading trip stops the real atmosphere plant")
	var before_rejection: Dictionary = expedition.gameplay.inventory.snapshot()
	_check(not expedition.perform("reset_thermal_trip", "anchorage:generator").ok, "A hot generator cannot be reset by an arbitrary flag")
	_check(Values.equivalent(before_rejection, expedition.gameplay.inventory.snapshot()), "Rejected hot reset leaves inventory unchanged")
	# Persistence must retain failure, protection and carried recovery resources.
	var checkpoint: String = "user://habitat-tests/cascade-%s.json" % str(Time.get_ticks_usec())
	if not _ok(expedition.save_to(checkpoint), "Save genuinely failed infrastructure and resource state"):
		return
	if not _ok(expedition.load_from(checkpoint), "Reload failure without healing/refilling the district"):
		return
	_check(expedition.simulation.machine("anchorage:generator").tripped and float(expedition.simulation.snapshot().reservoirs["anchorage:coolant_reservoir"].mass_kg) < 0.01, "Thermal latch and exhausted coolant persist")
	_action(expedition, "isolate_generator", "anchorage:generator")
	if not _go(expedition, "coolant_gallery"):
		return
	_action(expedition, "repair_coolant", "anchorage:coolant_return")
	_action(expedition, "refill_coolant", "anchorage:coolant_reservoir")
	_check(expedition.gameplay.inventory.count("coolant_patch") == 0 and expedition.gameplay.inventory.count("coolant_canister") == 0, "Repair and refill consume one sleeve and one sealed canister")
	_check(absf(float(expedition.simulation.snapshot().reservoirs["anchorage:coolant_reservoir"].mass_kg) - 20.0) < 1e-8, "Exactly 20 kg enters the repaired loop")
	_check(absf(float(expedition.gameplay.consumable_ledger.coolant_supplied_kg) - 20.0) < 1e-8, "Gameplay supply ledger agrees with physical refill")
	before_rejection = expedition.gameplay.inventory.snapshot()
	_check(not expedition.perform("refill_coolant", "anchorage:coolant_reservoir").ok, "Used canister cannot produce a second refill")
	_check(Values.equivalent(before_rejection, expedition.gameplay.inventory.snapshot()), "Rejected repeated refill preserves inventory")
	if not _go(expedition, "switchroom"):
		return
	_action(expedition, "reroute_power", "anchorage:bus_tie")
	_action(expedition, "reset_breaker", "anchorage:service_bus")
	var reserve_before: float = float(expedition.simulation.snapshot().batteries["anchorage:reserve_cell"].energy_j)
	_check(float(expedition.simulation.machine("anchorage:generator").output_w) == 0.0, "Isolated hot generator supplies no recovery power")
	_check(float(expedition.simulation.machine("anchorage:coolant_pump").power_fraction) > 0.99, "Finite reserve powers the actual priority coolant pump")
	var cooling_calls: int = 0
	while float(expedition.simulation.machine("anchorage:generator").temperature_k) >= 335.0 and cooling_calls < 30:
		if not _wait(expedition, 3.0, false):
			return
		cooling_calls += 1
	_check(cooling_calls < 30, "Finite coolant and reserve power physically cool the generator")
	var reserve_after: float = float(expedition.simulation.snapshot().batteries["anchorage:reserve_cell"].energy_j)
	_check(reserve_after < reserve_before, "Recovery consumes measurable stored electrical energy")
	findings.cooling = {"duration_s": cooling_calls * 3.0, "battery_before_j": reserve_before, "battery_after_j": reserve_after,
		"cooled_generator_k": expedition.simulation.machine("anchorage:generator").temperature_k}
	_action(expedition, "reset_thermal_trip", "anchorage:generator")
	_action(expedition, "restart_generator", "anchorage:generator")
	_action(expedition, "supply_refuge", "anchorage:ventilator")
	_wait(expedition, 15.0)
	_check(not expedition.simulation.machine("anchorage:generator").tripped and float(expedition.simulation.machine("anchorage:generator").output_w) > 0.0, "Restored source resumes genuine electrical generation")
	_check(float(expedition.simulation.machine("anchorage:ventilator").power_fraction) > 0.99, "Recovered power restores full atmosphere operation")
	if not _go(expedition, "coolant_gallery") or not _go(expedition, "archive"):
		return
	_action(expedition, "observe", "anchorage:service_record")
	_action(expedition, "decipher", "anchorage:service_record")
	if not _go(expedition, "machine_vault"):
		return
	_action(expedition, "authenticate_security")
	_action(expedition, "salvage", "anchorage:vault_salvage")
	if not _go(expedition, "refuge"):
		return
	_wait(expedition, 120.0)
	var refuge: Dictionary = expedition.environment()
	_check(float(refuge.pressure_pa) >= 50000.0 and float(refuge.oxygen_partial_pa) >= 16000.0, "Recovered refuge is actually breathable")
	_check(float(refuge.temperature_k) >= 275.0 and float(refuge.temperature_k) <= 310.0, "Finite hull heat exchange makes recovered refuge thermally habitable")
	_check(float(expedition.gameplay.status().safe_dwell_s) >= 30.0, "Recovered safe conditions remain continuous")
	_action(expedition, "establish_refuge", "anchorage:refuge_slot")
	_check(expedition.gameplay.snapshot().safe_compartments.has(expedition.world.roles.refuge), "Complete failure recovery supports a persistent foothold")
	var balance: Dictionary = expedition.simulation.balance()
	_check(absf(float(balance.mass_residual_kg)) < 1e-6, "Recovery mass ledger closes with real canister input")
	_check(absf(float(balance.energy_residual_j)) < 0.05, "Recovery gas, heat, battery and external energy ledger closes")
	var final: Dictionary = expedition.simulation.snapshot()
	_check(final.last_sequences.has("habitat-ui") and final.last_sequences.has("player:explorer"), "Player and hatch command issuers retain independent sequence history")
	_check(float(expedition.gameplay.survival.state.health) > 0.0, "Recovery remains survivable under the standard profile")
	_check(int(physical_request_counts.get("inventory_mass_update_request", 0)) > 0, "Resource changes emit physical mass requests for mission 001")
	_check(int(physical_request_counts.get("pressure_flow_request", 0)) > 0, "Opened real hatches emit shared physical pressure requests")
	var evacuated: bool = false
	var robot_isolated: bool = false
	for event in witnessed_events:
		if event.event_type == "inhabitant_moved" and event.payload.get("entity_id", "") == "anchorage:survivor":
			evacuated = true
		if event.event_type == "robot_isolation":
			robot_isolated = true
	_check(evacuated, "Real survivor responds to observed open-route hazards")
	_check(robot_isolated, "Maintenance robot independently isolates the observed hot source")
	_check(final.last_sequences.has("anchorage:maintenance_robot"), "Autonomous command uses its own persistent sequence authority")
	var robot: Dictionary = expedition.gameplay.autonomy.snapshot().actors["anchorage:maintenance_robot"]
	_check(int(robot.repair_parts) == 1 and int(robot.repairs) == 0, "Robot isolation invents no replacement component")
	_check(absf(float(robot.energy_j) + expedition.elapsed_s * 8.0 - 360000.0) < 0.0001, "Robot operation spends its declared finite energy reserve")
	findings.recovered = {"elapsed_s": expedition.elapsed_s, "refuge": refuge, "balance": balance,
		"inventory": expedition.gameplay.inventory.snapshot(), "survival": expedition.gameplay.survival.snapshot(),
		"inhabitants": expedition.gameplay.autonomy.snapshot(), "robot_isolated": robot_isolated}
	for suffix in ["", ".previous", ".pending", ".previous.pending"]:
		if FileAccess.file_exists(checkpoint + suffix):
			DirAccess.remove_absolute(checkpoint + suffix)

func _run() -> void:
	_campaign()
	findings.witnessed_events = witnessed_events
	findings.physical_request_counts = physical_request_counts
	findings.witnessed_actions = witnessed_actions
	print(JSON.stringify({"suite": "habitat_actual_world_cascade_recovery", "checks": checks, "failures": failures,
		"findings": findings, "evidence": "Actual generated world, graph, player resource actions, autonomous responses and filesystem; headless only"}))
	quit(0 if failures.is_empty() else 1)
