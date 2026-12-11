extends SceneTree
## Isolated actual ES-003 runtime boundary. Donor files exist only in temporary CI staging.

const FX = preload("res://presentation/fx/spatial_fx.gd")
const ADAPTER = preload("res://presentation/fx/sibling_event_adapter.gd")
var _checks: Array[String] = []
var _failures: Array[String] = []
var _observations: Dictionary = {}
var _output: String = ""
var _fx: Node3D

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> bool:
	_checks.append(label)
	if not condition:
		_failures.append(label)
		push_error(label)
	return condition

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	if _output.is_empty():
		push_error("Provide --output to the isolated sibling-boundary probe.")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_output)
	var identity: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://STAGING_IDENTITY.json"))
	if not _check(identity is Dictionary, "temporary project identity is available"):
		await _finish()
		return
	_observations["staging_identity"] = identity
	for entry: Dictionary in identity["files"]:
		_check(FileAccess.get_sha256("res://" + str(entry["path"])) == entry["sha256"],
			"staged exact bytes authenticated: " + str(entry["path"]))
	var donor_path: String = "res://simulation/habitat/habitat_simulation.gd"
	if not _check(FileAccess.file_exists(donor_path), "exact donor exists only in this staged project"):
		await _finish()
		return
	var donor: Script = load(donor_path)
	var sim: RefCounted = donor.new()
	var graph: Dictionary = {
		"schema_version": 1, "graph_id": "qualification:actual_habitat",
		"compartments": [
			{"id": "room:upstream", "volume_m3": 100.0, "temperature_k": 293.15, "gas_mol": {"O2": 900.0, "N2": 3600.0}},
			{"id": "room:downstream", "volume_m3": 100.0, "temperature_k": 293.15, "gas_mol": {"O2": 90.0, "N2": 360.0}}
		],
		"connections": [{"id": "port:transfer", "a": "room:upstream", "b": "room:downstream",
			"area_m2": 0.002, "open_fraction": 1.0}]
	}
	var original_graph: Dictionary = graph.duplicate(true)
	var loaded: Dictionary = sim.load_graph(graph)
	if not _check(loaded.get("ok", false), "real donor accepts the authored two-compartment graph"):
		_observations["graph_failure"] = loaded
		await _finish()
		return
	_check(graph == original_graph, "donor graph intake preserves caller data")
	var infrastructure: Dictionary = {
		"schema_version": 1, "circuits": [{"id": "bus:one", "capacity_w": 1000.0, "voltage_v": 48.0}],
		"machines": [
			{"id": "generator:one", "kind": "generator", "compartment_id": "room:upstream",
				"circuit_id": "bus:one", "generation_w": 200.0},
			{"id": "machine:lamp", "kind": "load", "compartment_id": "room:upstream",
				"circuit_id": "bus:one", "demand_w": 40.0}
		]
	}
	var original_infrastructure: Dictionary = infrastructure.duplicate(true)
	var configured: Dictionary = sim.configure_infrastructure(infrastructure)
	if not _check(configured.get("ok", false), "real donor configures a finite powered machine"):
		_observations["configuration_failure"] = configured
		await _finish()
		return
	_check(infrastructure == original_infrastructure, "infrastructure intake preserves caller data")
	var before: Dictionary = sim.snapshot()
	var advanced: Dictionary = sim.advance(0.3)
	_check(advanced.get("ok", false) and advanced.get("steps") == 3, "real simulation advances exactly three 0.1s steps")
	var after: Dictionary = sim.snapshot()
	_check(after.compartments["room:upstream"].pressure_pa < before.compartments["room:upstream"].pressure_pa,
		"actual gas transfer lowers upstream pressure")
	_check(after.compartments["room:downstream"].pressure_pa > before.compartments["room:downstream"].pressure_pa,
		"actual gas transfer raises downstream pressure")
	var requests: Array = sim.take_force_requests()
	if not _check(requests.size() == 3, "real donor emits three canonical nested pressure requests"):
		_observations["unexpected_requests"] = requests
		await _finish()
		return
	_check(sim.take_force_requests().is_empty(), "donor request drain does not replay prior requests")
	_observations["initial_authoritative_state"] = before
	_observations["after_actual_steps"] = after
	_observations["actual_pressure_requests"] = requests.duplicate(true)
	_fx = FX.new()
	root.add_child(_fx)
	_fx.set_process(false)
	_fx.set_quality("balanced")
	var environment: Dictionary = {"environment_id": "qualification:habitat_boundary",
		"fx_regions": [{"id": "machine_indicator", "kind": "light_pulse",
			"position_m": [2.0, 1.0, -1.0], "intensity": 0.0}]}
	_check(_fx.set_environment(environment).get("accepted", false), "presentation intake accepts separately authored visual anchors")
	var binding: Dictionary = {"position_m": [0.0, 0.0, -2.0], "direction_xyz": [1.0, 0.0, 0.0],
		"extent_m": [0.4, 0.2, 0.2], "duration_s": 0.2, "environment_id": environment.environment_id}
	var binding_before: Dictionary = binding.duplicate(true)
	var normalized_events: Array[Dictionary] = []
	var initial_last_event: Dictionary = {}
	for request: Dictionary in requests:
		var untouched: Dictionary = request.duplicate(true)
		var mapped: Dictionary = ADAPTER.pressure_flow(request, binding)
		if not _check(mapped.get("accepted", false), "actual nested pressure request normalizes"):
			_observations["normalization_failure"] = mapped
			await _finish()
			return
		_check(mapped.source_envelope_shape == "payload", "runtime event was consumed through its actual nested payload")
		_check(mapped.event.tick == request.tick and mapped.event.sequence == request.sequence and
			mapped.event.generation == request.generation, "authoritative ordering and generation remain exact")
		_check(mapped.event.payload.pressure_delta_pa == request.payload.pressure_delta_pa,
			"actual pressure remains an unchanged SI display input")
		_check(not mapped.physical_force_applied and not mapped.event.payload.has("pressure_force_bound_n"),
			"presentation does not claim or apply the requested physical force")
		normalized_events.append(mapped.event.duplicate(true))
		initial_last_event = mapped.event.duplicate(true)
		_check(_fx.apply_event(mapped.event).get("accepted", false), "spatial effect accepts actual runtime pressure data")
		_check(not _fx.apply_event(mapped.event).get("accepted", false), "duplicate runtime event is fenced")
		mapped.event.payload.position_m[0] = 99.0
		_check(request == untouched and binding == binding_before, "adapter output mutation cannot alter source envelope or authored binding")
	_check(sim.snapshot() == after, "presentation routing leaves the authoritative simulation snapshot unchanged")
	_check(_fx.get_statistics().active_transients == 3, "one bounded transient exists per accepted pressure event")
	_check(_fx.get_children()[1].position == Vector3(0, 0, -2), "bound visual position remains independent of later event mutation")
	_observations["normalized_pressure_events"] = normalized_events
	_observations["fx_before_retirement"] = _fx.get_statistics()

	var powered: Dictionary = sim.machine("machine:lamp")
	_check(powered.power_fraction == 1.0, "real donor dispatch powers the machine")
	var machine_binding: Dictionary = {"region_id": "machine_indicator", "power_fraction": 0.8}
	var machine_on: Dictionary = ADAPTER.machine_state(powered, machine_binding, int(after.tick) * 6, 1)
	_check(machine_on.get("accepted", false) and _fx.apply_event(machine_on.event).get("accepted", false),
		"actual powered machine state reaches presentation with explicit transport ordering")
	_check(_fx.get_region_nodes()["machine_indicator"].intensity == 1.0, "actual machine power illuminates the bound region")
	var stopped: Dictionary = sim.command({"source_id": "qualification:operator", "sequence": 1,
		"expected_generation": after.generation, "action": "set_machine", "target_id": "machine:lamp", "enabled": false})
	_check(stopped.get("ok", false), "real donor accepts machine shutdown command")
	var unpowered: Dictionary = sim.machine("machine:lamp")
	var machine_off: Dictionary = ADAPTER.machine_state(unpowered, machine_binding, int(stopped.tick), 2)
	_check(unpowered.power_fraction == 0.0 and machine_off.get("accepted", false),
		"actual unpowered state overrides stale visual binding power")
	_check(_fx.apply_event(machine_off.event).get("accepted", false) and
		_fx.get_region_nodes()["machine_indicator"].intensity == 0.0, "actual machine shutdown extinguishes its visual region")
	_check(not _fx.apply_event(machine_on.event).get("accepted", false), "retired machine generation cannot relight the region")
	_observations["actual_machine_states"] = {"powered": powered, "unpowered": unpowered,
		"command_receipt": stopped, "on_event": machine_on.event, "off_event": machine_off.event,
		"ordering_scope": "Completed donor tick; probe-local monotonic transport sequences 1 and 2 for state snapshots."}
	sim.advance(0.1)
	var newer_requests: Array = sim.take_force_requests()
	_check(newer_requests.size() == 1, "next actual pressure step emits one newer-generation request")
	var newer: Dictionary = ADAPTER.pressure_flow(newer_requests[0], binding)
	_check(_fx.apply_event(newer.event).get("accepted", false), "newer actual source generation advances the visual fence")
	_check(not _fx.apply_event(initial_last_event).get("accepted", false), "retired pressure generation cannot replay")
	var closed: Dictionary = sim.command({"source_id": "qualification:operator", "sequence": 2,
		"expected_generation": sim.snapshot().generation, "action": "set_connection",
		"target_id": "port:transfer", "open_fraction": 0.0})
	_check(closed.get("ok", false), "real donor closes the physical graph connection")
	sim.advance(0.2)
	_check(sim.take_force_requests().is_empty(), "closed actual graph produces no new pressure request")
	var frozen_authority: Dictionary = sim.snapshot()
	_fx.advance_presentation(1.0)
	_check(_fx.get_statistics().active_transients == 0 and _fx.get_statistics().retired_effects >= 4,
		"presentation clock retires all pressure transients")
	_check(sim.snapshot() == frozen_authority, "visual retirement does not advance habitat time or modify physical state")
	var retained_slots: int = int(_fx.get_statistics().retained_pool_slots)
	var reopened: Dictionary = sim.command({"source_id": "qualification:operator", "sequence": 3,
		"expected_generation": frozen_authority.generation, "action": "set_connection",
		"target_id": "port:transfer", "open_fraction": 1.0})
	_check(reopened.get("ok", false), "real donor reopens the same stable connection")
	sim.advance(0.1)
	var restarted_requests: Array = sim.take_force_requests()
	_check(restarted_requests.size() == 1, "reopened actual connection emits fresh flow")
	var restarted: Dictionary = ADAPTER.pressure_flow(restarted_requests[0], binding)
	_check(_fx.apply_event(restarted.event).get("accepted", false), "fresh flow reuses an available transient slot")
	_check(_fx.get_statistics().retained_pool_slots == retained_slots, "retired transient pool does not grow on reuse")
	_fx.clear_effects(true)
	await process_frame
	_check(_fx.get_statistics().retained_pool_slots == 0 and _fx.get_child_count() == 0, "visual unload releases effect nodes")
	_check(_fx.set_environment(environment).get("accepted", false), "visual environment can be reloaded")
	_check(not _fx.apply_event(restarted.event).get("accepted", false), "visual unload/reload preserves authoritative replay fences")
	_observations["final_authoritative_state"] = sim.snapshot()
	_observations["fx_after_retirement_and_reload"] = _fx.get_statistics()
	await _finish()

func _finish() -> void:
	if is_instance_valid(_fx):
		_fx.queue_free()
		await process_frame
		await process_frame
	var receipt: Dictionary = {
		"schema_version": 1, "status": "PASS" if _failures.is_empty() else "FAIL",
		"evidence_kind": "actual_sibling_runtime_data_boundary_headless",
		"engine_version": Engine.get_version_info(), "display_server": DisplayServer.get_name(),
		"checks": _checks, "check_count": _checks.size(), "failures": _failures,
		"observations": _observations, "hardware_performance_acceptance": "NOT_CLAIMED",
		"cumulative_gameplay_integration_qualified": false, "physical_body_integration_qualified": false,
		"donor_solver_imported_into_product": false,
		"scope": "Authenticated ES-003 simulation emits real runtime data inside isolated temporary staging; presentation consumes it without physical authority."
	}
	var file := FileAccess.open(_output.path_join("actual_habitat_boundary.json"), FileAccess.WRITE)
	if file == null:
		push_error("Cannot save runtime boundary receipt.")
		quit(2)
		return
	file.store_string(JSON.stringify(receipt, "\t") + "\n")
	file.close()
	print("ES_ACTUAL_HABITAT_BOUNDARY=" + JSON.stringify({"status": receipt.status,
		"check_count": _checks.size(), "failures": _failures, "scope": receipt.scope}))
	quit(0 if _failures.is_empty() else 1)
