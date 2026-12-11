extends SceneTree
## Independent cumulative-boundary review. Uses the actual expedition/solvers.
## No physical or gameplay stubs: the only injected fault is the real gameplay
## reentrancy guard, proving rollback after an already-completed physical step.
var checks: int = 0
var failures: Array = []
var cases: Array = []
var expedition_script: Script
var values_script: Script
var store_script: Script

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
		push_error(label)
	return condition

func _fresh() -> RefCounted:
	var model: RefCounted = expedition_script.new()
	var result: Dictionary = model.start()
	_check(result.get("ok", false), "Actual cumulative expedition initializes")
	return model

func _reject_restore(label: String, payload: Dictionary) -> void:
	var model: RefCounted = _fresh()
	var before: Dictionary = model.snapshot()
	var result: Dictionary = model.restore(payload)
	var preserved: bool = values_script.equivalent(before, model.snapshot())
	_check(not result.get("ok", false), label + " rejected")
	_check(preserved, label + " leaves all live authorities unchanged")
	cases.append({"case": label, "accepted": result.get("ok", false), "preserved": preserved, "receipt": result})

func _restore_boundaries() -> void:
	var source: RefCounted = _fresh()
	var baseline: Dictionary = source.snapshot()
	var wrong: Dictionary = baseline.duplicate(true)
	wrong.simulation.graph_id = "another:individually_valid_graph"
	_reject_restore("Foreign valid physical graph identity", wrong)
	wrong = baseline.duplicate(true)
	var connection_id: String = str(source.exits()[0].connection_id)
	wrong.simulation.connections[connection_id].b = wrong.world.roles.archive
	_reject_restore("Individually valid graph rewired against authored traversal", wrong)
	wrong = baseline.duplicate(true)
	wrong.simulation.compartments[wrong.world.roles.dock].volume_m3 *= 2.0
	_reject_restore("Physical volume disagrees with authored compartment", wrong)
	wrong = baseline.duplicate(true)
	wrong.simulation.machines["anchorage:generator"].compartment_id = wrong.world.roles.dock
	_reject_restore("Machine ownership disagrees with its authored compartment", wrong)
	wrong = baseline.duplicate(true)
	wrong.simulation.structures["anchorage:scar_structure"].connection_id = "anchorage:hatch:main_0"
	_reject_restore("Structural repair points at another authored pressure boundary", wrong)
	wrong = baseline.duplicate(true)
	wrong.simulation.thermal_links["anchorage:refuge_hull_contact"].a = wrong.world.roles.dock
	_reject_restore("Thermal coupling disagrees with the authored infrastructure", wrong)
	wrong = baseline.duplicate(true)
	wrong.streaming.focus = wrong.world.roles.archive
	wrong.streaming.resident = [wrong.world.roles.archive]
	_reject_restore("Residency focus disagrees with the explorer", wrong)
	wrong = baseline.duplicate(true)
	wrong.streaming.clock_s = 1000.0
	_reject_restore("Residency clock advances beyond completed physical time", wrong)
	wrong = baseline.duplicate(true)
	wrong.integration.event_sequence = 0
	_reject_restore("Persisted event watermark precedes its actual log", wrong)
	wrong = baseline.duplicate(true)
	wrong.events = [17]
	_reject_restore("Non-event value inside persisted event log", wrong)
	wrong = baseline.duplicate(true)
	wrong.events.append(wrong.events[0].duplicate(true))
	_reject_restore("Duplicated persisted event sequence", wrong)
	_check(source.set_hatch(connection_id, true).get("ok", false), "Actual local UI command establishes replay watermark")
	wrong = source.snapshot()
	wrong.integration.command_sequence = 0
	_reject_restore("UI mutation sequence precedes physical replay fence", wrong)
	wrong = baseline.duplicate(true)
	wrong.simulation.last_sequences["player:explorer"] = 4
	wrong.gameplay.command_sequences["player:explorer"] = 2
	_reject_restore("Gameplay mutation sequence precedes physical replay fence", wrong)
	# Genuine dynamic changes must remain admissible: topology equality must not
	# compare initial pressure, gas inventories, hatch aperture or machine state.
	var retarget: Dictionary = source.simulation.command({"source_id": "boundary-audit", "sequence": 1, "expected_generation": int(source.simulation.snapshot().generation), "action": "set_ventilator_target", "target_id": "anchorage:ventilator", "target_compartment_id": source.world.roles.archive})
	_check(retarget.get("ok", false), "Actual infrastructure command retargets the ventilator")
	_check(source.advance(0.4).get("ok", false), "Real opened-boundary gas evolution succeeds")
	source.move_local(Vector2(1.0, 0.0), 0.25)
	var dynamic_payload: Dictionary = source.snapshot()
	var encoded: Dictionary = store_script.encode(dynamic_payload, 1)
	_check(encoded.get("ok", false), "Dynamic state encodes with unchanged topology")
	if encoded.get("ok", false):
		var decoded: Dictionary = store_script.decode(str(encoded.text))
		_check(decoded.get("ok", false), "Dynamic state decodes through actual JSON")
		if decoded.get("ok", false):
			var resumed: RefCounted = _fresh()
			_check(resumed.restore(decoded.payload).get("ok", false), "Dynamic state and legal residency lag are accepted")
			_check(absf(float(resumed.simulation.compartment(source.world.roles.dock).pressure_pa) - float(source.simulation.compartment(source.world.roles.dock).pressure_pa)) < 0.000001, "Restoration preserves evolved atmosphere rather than regenerating it")
			_check(values_script.equivalent(resumed.player_entity, source.player_entity), "Restoration preserves actual local pose and velocity")
			_check(resumed.simulation.snapshot().machines["anchorage:ventilator"].target_compartment_id == source.world.roles.archive, "Supported ventilator retargeting remains mutable and persistent")

func _scheduler_and_rollback() -> void:
	var model: RefCounted = _fresh()
	_check(model.queue_wait(5.35).get("ok", false), "Fractional explicit wait accepted")
	_check(model.advance(0.0).get("ok", false), "Bounded first update accepts pending debt")
	_check(absf(model.elapsed_s - 3.0) < 0.000001 and absf(model.pending_s - 2.35) < 0.000001, "Per-call budget retains every unprocessed second")
	_check(model.advance(0.0).get("ok", false), "Second update processes remaining complete steps")
	_check(absf(model.elapsed_s - 5.3) < 0.000001 and absf(model.pending_s - 0.05) < 0.000001, "Sub-step remainder is preserved")
	model.paused = true
	var paused_before: Dictionary = model.snapshot()
	_check(model.advance(3.0).get("ok", false), "Explicit pause is accepted")
	_check(values_script.equivalent(paused_before, model.snapshot()), "Pause excludes wall-clock time without altering saved state")
	model.paused = false
	model.time_scale = 20.0
	_check(model.advance(0.1).get("ok", false), "Supported acceleration advances actual simulation")
	_check(absf(model.elapsed_s - 7.3) < 0.000001 and absf(model.pending_s - 0.05) < 0.000001, "Time scaling and leftover debt compose exactly")
	# Force the real reentrancy refusal after physics has advanced. The cumulative
	# adapter must roll both authorities back and preserve the newly queued time.
	var before: Dictionary = model.snapshot()
	var before_outbox: Array = model.physics_outbox.duplicate(true)
	model.gameplay._busy = true
	var failed: Dictionary = model.advance(0.005)
	_check(not failed.get("ok", false), "Real gameplay refusal interrupts the cumulative step")
	_check(model.ready and model.paused, "Rejected step leaves a recoverable paused expedition")
	_check(values_script.equivalent(before.simulation, model.simulation.snapshot()), "Rejected gameplay step rolls physical gas, energy and clocks back")
	_check(values_script.equivalent(before.gameplay, model.gameplay.snapshot()), "Rejected gameplay step preserves inventory, needs and inhabitants")
	_check(absf(model.elapsed_s - float(before.elapsed_s)) < 0.000001 and absf(model.pending_s - (float(before.integration.pending_s) + 0.1)) < 0.000001, "Failed work does not consume queued physical time")
	_check(values_script.equivalent(before_outbox, model.physics_outbox), "Rollback preserves already committed physical requests")
	var reference: RefCounted = _fresh()
	_check(reference.restore(before).get("ok", false), "Independent reference restores pre-fault state")
	_check(reference.advance(0.005).get("ok", false), "Reference completes the exact same queued step")
	model.paused = false
	_check(model.advance(0.0).get("ok", false), "Recovered expedition processes retained step exactly once")
	_check(values_script.equivalent(reference.simulation.snapshot(), model.simulation.snapshot()), "Recovery and uninterrupted physical evolution agree")
	_check(values_script.equivalent(reference.gameplay.snapshot(), model.gameplay.snapshot()), "Recovery and uninterrupted gameplay evolution agree")
	var overflow_model: RefCounted = _fresh()
	overflow_model.time_scale = 20.0
	var overflow_before: Dictionary = overflow_model.snapshot()
	var overflow: Dictionary = overflow_model.advance(1.0e308)
	_check(not overflow.get("ok", false), "Finite input whose scaled duration overflows is rejected")
	_check(is_finite(overflow_model.pending_s), "Scaled-time overflow cannot poison persistent debt")
	_check(values_script.equivalent(overflow_before, overflow_model.snapshot()), "Overflow rejection occurs before any physical or gameplay mutation")

func _anchors_and_residency() -> void:
	var model: RefCounted = _fresh()
	var target: String = str(model.world.roles.vestibule)
	var edge: Dictionary = model.exits()[0]
	_check(model.set_hatch(str(edge.connection_id), true).get("ok", false), "Open actual pressure hatch for authored traversal")
	_check(not model.travel(target).get("ok", false), "An open hatch does not teleport a distant explorer")
	var iterations: int = 0
	while model.distance_to_exit(target) > 1.0 and iterations < 400:
		var p: Array = model.player_entity.pose_m.position_xyz
		var direction: Vector2 = model.exit_anchor(target) - Vector2(float(p[0]), float(p[1]))
		model.move_local(direction.normalized(), 0.1)
		iterations += 1
	_check(iterations < 400, "Continuous movement reaches a separately authored exit")
	var prior_generation: int = int(model.player_entity.generation)
	_check(model.travel(target).get("ok", false), "Local explorer traverses actual open connection")
	var arrival: Array = edge.a_anchor_m if str(edge.a) == target else edge.b_anchor_m
	var actual: Array = model.player_entity.pose_m.position_xyz
	_check(absf(float(actual[0]) - float(arrival[0])) < 0.000001 and absf(float(actual[1]) - float(arrival[1])) < 0.000001, "Arrival uses the target doorway anchor")
	_check(int(model.player_entity.generation) == prior_generation + 1 and int(model.gameplay.player.generation) == int(model.player_entity.generation), "Traversal increments both identity fences exactly once")
	_check(model.streamer.snapshot().focus == target and target in model.streamer.resident_sectors(), "Traversal updates coherent presentation residency")
	_check(model.world.roles.dock in model.simulation.snapshot().compartments, "Retiring presentation never deletes the physical previous compartment")
	var mutated: Dictionary = model.snapshot()
	mutated.player_entity.generation += 1
	_reject_restore("Explorer identity generation disagrees across authorities", mutated)

func _run() -> void:
	if not ResourceLoader.exists("res://scenes/laboratories/habitat/habitat_expedition.gd"):
		print(JSON.stringify({"suite": "world_integration_edges", "skipped": true, "reason": "Cumulative expedition adapter is not present in this specialist-only checkout"}))
		quit(0)
		return
	expedition_script = load("res://scenes/laboratories/habitat/habitat_expedition.gd")
	values_script = load("res://gameplay/habitat/habitat_values.gd")
	store_script = load("res://core/persistence/habitat_save_store.gd")
	_restore_boundaries()
	_scheduler_and_rollback()
	_anchors_and_residency()
	print(JSON.stringify({"suite": "world_integration_edges", "checks": checks, "failures": failures, "restore_cases": cases, "evidence": "Independent cumulative boundary review using actual graph, gameplay, save and residency models"}))
	quit(0 if failures.is_empty() else 1)
