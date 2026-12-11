extends SceneTree
## Behavioural headless qualification; rendering must be tested separately.

const FX = preload("res://presentation/fx/spatial_fx.gd")
const TELEMETRY = preload("res://presentation/telemetry/frame_telemetry.gd")
const SIBLING_ADAPTER = preload("res://presentation/fx/sibling_event_adapter.gd")
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		push_error(label)

func _event(sequence: int, kind: String = "sparks", source: String = "test:generator") -> Dictionary:
	return {
		"schema_version": 1, "tick": sequence, "sequence": sequence,
		"entity_id": source, "generation": 1, "event_type": "fx.trigger",
		"payload": {"kind": kind, "position_m": [0, 0, -1], "intensity": 0.7, "duration_s": 0.5}
	}

func _run() -> void:
	for shader_path: String in [
		"res://presentation/fx/shaders/plume.gdshader",
		"res://presentation/fx/shaders/glow_particle.gdshader",
		"res://presentation/fx/shaders/hologram.gdshader",
		"res://presentation/fx/shaders/distortion.gdshader"]:
		var shader: Shader = load(shader_path)
		_check(shader != null and shader.get_shader_uniform_list().size() >= 2, "shader compiles/reflection available: " + shader_path)
	var fx = FX.new()
	root.add_child(fx)
	fx.set_process(false)
	var regions: Array = []
	for index: int in FX.KINDS.size():
		regions.append({
			"id": "region_%02d" % index, "kind": FX.KINDS[index],
			"position_m": [float(index), 1.0, -float(index) * 0.1],
			"extent_m": [1.5, 1.5, 1.0], "direction_xyz": [0.2, 1.0, 0.1],
			"colour": [0.6, 0.5, 0.4], "intensity": 0.8,
			"source_entity_id": "test:actor" if index == 4 else ""
		})
	var manifest: Dictionary = {"environment_id": "fixture:fx", "fx_regions": regions}
	_check(fx.set_environment(manifest)["accepted"], "all advertised kinds construct")
	_check(fx.get_statistics()["region_count"] == FX.KINDS.size(), "all region nodes retained")
	var stable_node = fx.get_region_nodes()["region_00"]
	var stable_instance: int = stable_node.get_instance_id()
	_check(stable_node.position == Vector3(0, 1, 0), "canonical metre position preserved")
	_check(fx.get_region_nodes()["region_06"].position.z < 0.0, "negative Z remains behind gameplay")
	var invalid: Dictionary = manifest.duplicate(true)
	invalid["fx_regions"][0]["position_m"] = [NAN, 0, 0]
	_check(not fx.set_environment(invalid)["accepted"], "nonfinite manifest rejected")
	_check(fx.get_region_nodes()["region_00"].get_instance_id() == stable_instance, "invalid intake leaves live resources intact")
	invalid = manifest.duplicate(true)
	invalid["fx_regions"].append(invalid["fx_regions"][0].duplicate())
	_check(not fx.set_environment(invalid)["accepted"], "duplicate region rejected atomically")
	invalid = manifest.duplicate(true)
	invalid["fx_regions"][0]["extent_m"] = [-1, 1, 1]
	_check(not fx.set_environment(invalid)["accepted"], "negative extent rejected")
	invalid = manifest.duplicate(true)
	invalid["fx_regions"][0]["direction_xyz"] = [0, 0, 0]
	_check(not fx.set_environment(invalid)["accepted"], "zero emission direction rejected")
	invalid = manifest.duplicate(true)
	invalid["fx_regions"][0]["count"] = {}
	_check(not fx.set_environment(invalid)["accepted"], "invalid debris count rejected before allocation")
	_check(not fx.set_quality("imaginary")["accepted"], "unknown quality rejected")
	_check(not fx.set_region_intensity("missing", 0.2)["accepted"], "unknown region intensity rejected")
	_check(not fx.set_region_intensity("region_00", INF)["accepted"], "nonfinite intensity rejected")
	_check(fx.set_kind_enabled("steam", false)["accepted"], "kind visibility toggle accepted")
	_check(not fx.get_region_nodes()["region_02"].visible, "steam toggle hides actual region")
	fx.set_kind_enabled("steam", true)
	_check(fx.get_region_nodes()["region_02"].visible, "steam toggle restores actual region")

	var first: Dictionary = _event(1)
	_check(fx.apply_event(first)["accepted"], "valid event accepted")
	_check(not fx.apply_event(first)["accepted"], "duplicate sequence rejected")
	var stale: Dictionary = _event(2)
	stale["generation"] = 0
	_check(not fx.apply_event(stale)["accepted"], "stale generation rejected")
	stale = _event(2)
	stale["tick"] = 0
	_check(not fx.apply_event(stale)["accepted"], "stale tick rejected")
	var malformed: Dictionary = _event(2)
	malformed["payload"]["intensity"] = {}
	_check(not fx.apply_event(malformed)["accepted"], "non-numeric intensity rejected without cast")
	malformed = _event(2)
	malformed["payload"]["position_m"] = [0, INF, 0]
	_check(not fx.apply_event(malformed)["accepted"], "nonfinite event pose rejected")
	_check(fx.apply_event(_event(2))["accepted"], "rejected events do not consume sequence")
	var new_generation: Dictionary = _event(1)
	new_generation["generation"] = 2
	_check(fx.apply_event(new_generation)["accepted"], "new generation allows a reset sequence")
	_check(not fx.apply_event(_event(3))["accepted"], "older generation still rejected after reset")

	var machine: Dictionary = {
		"schema_version": 1, "tick": 10, "sequence": 1,
		"graph_id": "graph:power", "event_type": "machinery.activation",
		"payload": {"region_id": "region_10", "power_fraction": 0.25}
	}
	_check(fx.apply_event(machine)["accepted"], "graph event permits implicit generation zero")
	_check(is_equal_approx(fx.get_region_nodes()["region_10"].intensity, 0.25), "machinery state drives linked light")
	_check(not fx.apply_event(machine)["accepted"], "graph event duplicate fenced")
	var mismatch: Dictionary = _event(10, "steam", "test:mismatch")
	mismatch["payload"]["region_id"] = "region_00"
	_check(not fx.apply_event(mismatch)["accepted"], "region kind mismatch rejected")
	var elsewhere: Dictionary = _event(10, "sparks", "test:elsewhere")
	elsewhere["payload"]["environment_id"] = "another:sector"
	_check(not fx.apply_event(elsewhere)["accepted"], "late event for another environment rejected")

	var snapshot: Dictionary = {
		"schema_version": 1, "tick": 1, "sequence": 1, "entity_id": "test:actor", "generation": 1,
		"pose_m": {"position_xyz": [1, 2, -1], "quaternion_xyzw": [0, 0, 0, 1]}
	}
	var snapshot_receipt: Dictionary = fx.update_snapshot(snapshot)
	_check(snapshot_receipt["accepted"] and snapshot_receipt["matched_effects"] == 1, "snapshot routes only matching source")
	var bound_region = fx.get_region_nodes()["region_04"]
	_check(bound_region.position == Vector3(1, 2, -1), "first snapshot initializes pose")
	snapshot["tick"] = 2
	snapshot["sequence"] = 2
	snapshot["pose_m"]["position_xyz"] = [3, 2, -1]
	_check(fx.update_snapshot(snapshot)["accepted"], "second snapshot accepted")
	fx.advance_presentation(1.0 / 120.0)
	_check(is_equal_approx(bound_region.position.x, 2.0), "half-tick interpolation is continuous")
	fx.advance_presentation(1.0 / 120.0)
	_check(is_equal_approx(bound_region.position.x, 3.0), "interpolation reaches completed pose")
	_check(not fx.update_snapshot(snapshot)["accepted"], "snapshot duplicate independently fenced")
	var bad_snapshot: Dictionary = snapshot.duplicate(true)
	bad_snapshot["sequence"] = 3
	bad_snapshot["pose_m"]["quaternion_xyzw"] = [0, 0, 0, 2]
	_check(not fx.update_snapshot(bad_snapshot)["accepted"], "non-normalized snapshot rotation rejected")
	var next_generation: Dictionary = snapshot.duplicate(true)
	next_generation["generation"] = 2
	next_generation["sequence"] = 0
	next_generation["tick"] = 3
	next_generation["pose_m"]["position_xyz"] = [9, 2, -1]
	_check(fx.update_snapshot(next_generation)["accepted"], "new ownership generation snapshot accepted")
	_check(bound_region.position == Vector3(9, 2, -1), "new generation never interpolates across an ownership discontinuity")
	var other_environment: Dictionary = next_generation.duplicate(true)
	other_environment["sequence"] = 1
	other_environment["environment_id"] = "unloaded:sector"
	_check(not fx.update_snapshot(other_environment)["accepted"], "explicit wrong-environment snapshot rejected")

	for profile: String in ["low", "balanced", "high"]:
		_check(fx.set_quality(profile)["accepted"], "quality switch " + profile)
		for index: int in 96:
			var burst: Dictionary = _event(index + 1, "sparks", "burst:" + profile)
			_check(fx.apply_event(burst)["accepted"], "bounded burst accepted %s/%d" % [profile, index])
			fx.advance_presentation(0.001)
		var stats: Dictionary = fx.get_statistics()
		_check(stats["particle_capacity"] <= stats["particle_budget"], "particle residency bound " + profile)
		_check(stats["light_capacity"] <= stats["light_budget"], "light residency bound " + profile)
		_check(stats["active_transients"] <= FX.PROFILES[profile]["transient_capacity"], "active pool bound " + profile)
		_check(stats["retained_pool_slots"] <= FX.PROFILES[profile]["transient_capacity"], "retained pool bound " + profile)
		fx.advance_presentation(31.0)
		_check(fx.get_statistics()["active_transients"] == 0, "transient retirement " + profile)
		_check(fx.get_statistics()["region_count"] == FX.KINDS.size(), "persistent regions survive retirement " + profile)
	var before_clear_sources: int = fx.get_statistics()["tracked_event_sources"]
	fx.clear_effects(true)
	_check(fx.get_child_count() == 0, "stream unload retires every visual node")
	_check(fx.get_statistics()["particle_capacity"] == 0, "stream unload releases particle capacity")
	_check(fx.get_statistics()["tracked_event_sources"] == before_clear_sources, "stream unload preserves replay fences")
	fx.reset_session()
	var shard_receipt: Dictionary = fx.set_environment({
		"environment_id": "test:physical_shard",
		"fx_regions": [{
			"id": "physical_shard", "kind": "debris", "position_m": [0, 0, 0],
			"motion_mode": "snapshot", "source_entity_id": "shard:one", "debris_size_m": [0.2, 0.1, 0.05]
		}]
	})
	_check(shard_receipt["accepted"], "physical shard presentation accepts snapshot mode")
	var shard_snapshot: Dictionary = {
		"schema_version": 1, "tick": 1, "sequence": 1, "entity_id": "shard:one", "generation": 1,
		"position_m": [4, 3, -2]
	}
	_check(fx.update_snapshot(shard_snapshot)["accepted"], "physical shard consumes authoritative pose")
	fx.advance_presentation(12.0)
	var shard = fx.get_region_nodes()["physical_shard"]
	_check(shard.position == Vector3(4, 3, -2), "physical shard never drifts beyond supplied pose")
	_check(shard.get_statistics()["debris_capacity"] == 1, "physical shard has exactly one visual instance")
	var mesh: MultiMeshInstance3D = shard.get_node("DecorativeDebris")
	_check(mesh.multimesh.get_instance_transform(0).origin == Vector3.ZERO, "physical shard has no decorative pose offset")
	fx.reset_session()
	_check(fx.get_statistics()["tracked_event_sources"] == 0, "explicit session reset clears replay fences")
	_check(fx.get_statistics()["simulation_authority"] == false, "presentation declares no simulation authority")
	fx.free()

	_test_telemetry()
	_test_sibling_adapters()
	var report: Dictionary = {
		"schema_version": 1, "mission": "ES-LAYERED-VISUAL-RENAISSANCE-002",
		"test": "fx_smoke", "classification": "headless_functional",
		"checks": checks, "failures": failures,
		"rendered_correctness": "NOT_TESTED_BY_THIS_SUITE",
		"hardware_performance": "NOT_TESTED_BY_THIS_SUITE"
	}
	print("ES_FX_TEST_REPORT=" + JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func _test_telemetry() -> void:
	var telemetry = TELEMETRY.new()
	telemetry.start_capture(0, 4)
	telemetry.set_context({"evidence_kind": "synthetic_unit_test"})
	for value: float in [1.0, 2.0, 3.0, 4.0, 100.0]:
		_check(telemetry.record_sample(value), "finite synthetic frame accepted")
	_check(not telemetry.record_sample(NAN), "invalid frame rejected")
	_check(not telemetry.record_sample(-1), "negative frame rejected")
	var summary: Dictionary = telemetry.get_summary()
	_check(summary["retained_frames"] == 4, "telemetry ring bounds memory")
	_check(summary["wall_frame_ms"]["p50"] == 3.0, "nearest-rank median across wrapped ring")
	_check(summary["wall_frame_ms"]["p95"] == 100.0, "tail hitch retained")
	_check(summary["wall_frame_ms"]["p99"] == 100.0, "worst small-sample tail retained")
	_check(summary["gpu_timestamp_samples"] == 0, "missing GPU times are not zero-cost samples")
	_check(summary["viewport_gpu_ms"]["available"] == false, "missing GPU distribution explicit")
	_check(telemetry.get_raw_samples()[0]["wall_frame_ms"] == 2.0, "wrapped raw samples remain chronological")
	_check(telemetry.get_raw_samples()[-1]["wall_frame_ms"] == 100.0, "last raw sample preserved")
	_check(TELEMETRY.classify_renderer("headless", "NVIDIA") == "headless_functional", "headless overrides adapter name")
	_check(TELEMETRY.classify_renderer("x11", "llvmpipe") == "software_rendered", "software renderer identified")
	_check(TELEMETRY.classify_renderer("windows", "NVIDIA TITAN RTX") == "hardware_adapter_reported", "adapter reporting is not hardware acceptance")
	_check(not telemetry.write_capture("user://../escape.json")["ok"], "capture traversal blocked")
	_check(not telemetry.write_capture("res://overwrite.json")["ok"], "capture cannot overwrite source")
	telemetry.start_capture(0, 8)
	telemetry.set_context({"environment_id": "a", "quality": "high", "evidence_kind": "synthetic_unit_test"})
	for value: float in [10.0, 11.0, 12.0, 13.0]:
		telemetry.record_sample(value)
	telemetry.set_context({"environment_id": "b", "quality": "balanced", "evidence_kind": "synthetic_unit_test"})
	telemetry.record_sample(35.0)
	telemetry.record_sample(15.0)
	var segments: Array[Dictionary] = telemetry.get_context_segments()
	_check(segments.size() == 2, "scene/quality transitions retain separate context metadata")
	_check(segments[0]["retained_frames"] == 4 and segments[1]["retained_frames"] == 2, "context counts match captured frames")
	_check(telemetry.get_raw_samples()[0]["context_segment"] == segments[0]["id"], "old frames retain original scene label")
	_check(telemetry.get_raw_samples()[-1]["context_segment"] == segments[1]["id"], "new frames receive new scene label")
	_check(telemetry.get_summary()["wall_frame_ms"]["max"] == 35.0, "transition hitch remains in trace")
	var export_path: String = "user://visual_benchmarks/test_context_%d.json" % OS.get_process_id()
	_check(telemetry.write_capture(export_path)["ok"], "real evidence export succeeds")
	var exported: Variant = JSON.parse_string(FileAccess.get_file_as_string(export_path))
	_check(exported is Dictionary and exported["samples"].size() == 6 and exported["context_segments"].size() == 2, "export retains raw trace and context segments")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(export_path))
	telemetry.start_capture(0, 1024)
	for index: int in 300:
		telemetry.set_context({"segment": index})
		telemetry.record_sample(12.0)
	segments = telemetry.get_context_segments()
	_check(segments.size() <= TELEMETRY.MAX_CONTEXT_SEGMENTS, "context metadata remains bounded")
	_check(telemetry.get_summary()["context_evicted_samples"] > 0, "context limit reports discarded oldest frames")
	var present: Dictionary = {}
	for segment: Dictionary in segments:
		present[segment["id"]] = true
	var complete: bool = true
	for sample: Dictionary in telemetry.get_raw_samples():
		complete = complete and present.has(sample["context_segment"])
	_check(complete, "no retained frame loses its context metadata under saturation")
	telemetry.free()

func _test_sibling_adapters() -> void:
	var actor: Dictionary = {
		"schema_version": 1, "entity_id": "actor:one", "generation": 2, "physics_domain": "2d",
		"pose_m": {"position_xyz": [1, 2, 0], "quaternion_xyzw": [0, 0, 0, 1]}
	}
	var adapted: Dictionary = SIBLING_ADAPTER.physical_snapshot(actor, 30, 7)
	_check(adapted["accepted"], "actual astronaut snapshot shape normalizes")
	_check(adapted["snapshot"]["tick"] == 30 and adapted["snapshot"]["sequence"] == 7, "snapshot requires explicit completed ordering")
	_check(not actor.has("tick"), "adapter never mutates authoritative actor record")
	var craft: Dictionary = {
		"entity_id": "ship:one", "generation": 3, "physics_domain": "2d",
		"position_m": Vector3(10, 5, 0), "orientation": Quaternion(Vector3.BACK, PI * 0.5),
		"thrusters": {"actuations": [{"id": "main", "force_n": Vector3(100, 0, 0), "position_m": Vector3(2, 0, 0), "fraction": 0.65}]}
	}
	adapted = SIBLING_ADAPTER.physical_snapshot(craft, 31, 8)
	_check(adapted["accepted"], "actual Vector3/Quaternion craft snapshot normalizes")
	_check(adapted["snapshot"]["pose_m"]["position_xyz"] == [10.0, 5.0, 0.0], "planar spacecraft SI coordinates are not scaled twice")
	var bindings: Array = [
		{"thruster_id": "main", "region_id": "main_exhaust", "local_position_m": [2, 0, 0], "local_exhaust_direction": [-1, 0, 0]},
		{"thruster_id": "side", "region_id": "side_exhaust", "local_position_m": [0, 1, 0], "local_exhaust_direction": [0, -1, 0]}
	]
	var exhaust: Dictionary = SIBLING_ADAPTER.spacecraft_exhaust(craft, bindings, 31, 8)
	_check(exhaust["accepted"], "actual actuation records bind exhaust")
	_check(exhaust["events"].size() == 2, "all mounted nozzles receive explicit state")
	_check(is_equal_approx(exhaust["events"][0]["payload"]["throttle"], 0.65), "actual supplied throttle preserved")
	_check(exhaust["events"][1]["payload"]["throttle"] == 0.0, "absent actual actuation explicitly stops exhaust")
	var nozzle_pose: Dictionary = exhaust["snapshots"][0]["pose_m"]
	_check(is_equal_approx(float(nozzle_pose["position_xyz"][0]), 10.0) and is_equal_approx(float(nozzle_pose["position_xyz"][1]), 7.0), "nozzle mount transforms into sector space")
	var q: Array = nozzle_pose["quaternion_xyzw"]
	var direction: Vector3 = Quaternion(float(q[0]), float(q[1]), float(q[2]), float(q[3])) * Vector3.UP
	_check(direction.is_equal_approx(Vector3.DOWN), "exhaust opposes rotated applied force")
	_check(SIBLING_ADAPTER.nozzle_source_id("a:b", "c") != SIBLING_ADAPTER.nozzle_source_id("a", "b:c"), "composite source ids cannot collide through delimiter insertion")
	var broken: Dictionary = craft.duplicate(true)
	broken["thrusters"]["actuations"][0]["fraction"] = NAN
	_check(not SIBLING_ADAPTER.spacecraft_exhaust(broken, bindings, 31, 8)["accepted"], "malformed sibling actuation rejected atomically")
	var graph_event: Dictionary = {
		"schema_version": 1, "graph_id": "graph:one", "entity_id": "breaker:one", "generation": 4,
		"tick": 60, "sequence": 3, "event_type": "breaker_trip", "payload": {"cause": "overload"}
	}
	var trip: Dictionary = SIBLING_ADAPTER.habitat_event(graph_event, {"region_id": "breaker_arc"})
	_check(trip["accepted"], "actual dual-identity habitat envelope normalizes")
	_check(not trip["event"].has("graph_id"), "graph context becomes unambiguous composite visual source")
	_check(trip["event"]["event_type"] == "electrical.failure", "breaker trip maps to local discharge")
	_check(trip["event"]["tick"] == 60, "already-canonical habitat event tick is not rescaled")
	_check(graph_event.has("graph_id") and graph_event.has("entity_id"), "habitat authority record stays immutable")
	var thermal_event: Dictionary = graph_event.duplicate(true)
	thermal_event.event_type = "thermal_trip"
	var thermal_visual: Dictionary = SIBLING_ADAPTER.habitat_event(thermal_event, {"region_id": "lamp", "power_fraction": 0.8})
	_check(thermal_visual.accepted and thermal_visual.event.payload.power_fraction == 0.0, "actual thermal trip overrides stale binding power")
	var extinguished: Dictionary = graph_event.duplicate(true)
	extinguished.event_type = "fire_extinguished"
	var smoke_off: Dictionary = SIBLING_ADAPTER.habitat_event(extinguished, {"region_id": "smoke", "smoke_density": 0.8})
	_check(smoke_off.accepted and smoke_off.event.payload.smoke_density == 0.0, "actual extinguish event overrides stale binding smoke")
	var flow: Dictionary = {
		"schema_version": 1, "graph_id": "graph:one", "connection_id": "leak:one", "generation": 4,
		"tick": 66, "event_type": "pressure_flow_request", "pressure_delta_pa": 85000.0
	}
	var gas: Dictionary = SIBLING_ADAPTER.pressure_flow(flow, {"position_m": [1, 2, -1], "direction_xyz": [0, 1, 0]}, 9)
	_check(gas["accepted"] and gas["event"]["sequence"] == 9, "unsequenced flow requires explicit visual ordering")
	_check(gas["event"]["payload"]["pressure_delta_pa"] == 85000.0, "supplied pressure remains an SI presentation input")
	_check(not SIBLING_ADAPTER.pressure_flow(flow, {}, 10)["accepted"], "flow cannot invent an aperture position")

	# Exact current ES-003 envelope shape, reconstructed from the pinned emitter;
	# synthetic values exercise the boundary and are not a running habitat solver.
	var current_flow: Dictionary = {
		"schema_version": 1, "graph_id": "graph:one", "generation": 4,
		"tick": 72, "sequence": 10, "event_type": "pressure_flow_request",
		"payload": {"connection_id": "leak:one", "from_compartment_id": "room:a",
			"to_compartment_id": "vacuum", "pressure_delta_pa": 85000.0,
			"mass_flow_kg_s": 0.12, "pressure_force_bound_n": 170.0,
			"duration_s": 0.1, "physics_authority": "mission_001"}
	}
	var untouched: Dictionary = current_flow.duplicate(true)
	var current_binding: Dictionary = {"position_m": [1, 2, -1], "direction_xyz": [0, 1, 0]}
	var current_gas: Dictionary = SIBLING_ADAPTER.pressure_flow(current_flow, current_binding)
	_check(current_gas.get("accepted", false), "current nested habitat flow envelope normalizes")
	if current_gas.get("accepted", false):
		_check(current_gas.event.tick == 72 and current_gas.event.sequence == 10, "current envelope ordering survives without rescaling")
		_check(current_gas.source_envelope_shape == "payload" and not current_gas.physical_force_applied, "flow normalization records shape and never claims applied force")
		_check(current_gas.event.entity_id == SIBLING_ADAPTER.habitat_source_id("graph:one", "flow:leak:one"), "connection identity remains stable across nested envelope")
		_check(current_gas.event.payload.pressure_delta_pa == 85000.0, "nested upstream pressure remains a scalar SI display input")
		_check(not current_gas.event.payload.has("pressure_force_bound_n"), "visual event does not forward a force as an applied physical result")
	_check(current_flow == untouched and current_binding == {"position_m": [1, 2, -1], "direction_xyz": [0, 1, 0]}, "current source envelope and geometry binding remain immutable")
	_check(SIBLING_ADAPTER.pressure_flow(current_flow, current_binding, 10).accepted, "matching explicit ordering remains accepted")
	_check(not SIBLING_ADAPTER.pressure_flow(current_flow, current_binding, 11).accepted, "caller cannot silently resequence authoritative flow")
	_check(not SIBLING_ADAPTER.pressure_flow(current_flow, {}).accepted, "current flow still requires separately authored aperture geometry")
	for bad_value: Variant in [NAN, INF, -1.0, "high"]:
		var malformed: Dictionary = current_flow.duplicate(true)
		malformed.payload.pressure_delta_pa = bad_value
		_check(not SIBLING_ADAPTER.pressure_flow(malformed, current_binding).accepted, "invalid nested pressure rejected")
	for bad_payload: Variant in ["flat string", [], null]:
		var malformed: Dictionary = current_flow.duplicate(true)
		malformed.payload = bad_payload
		_check(not SIBLING_ADAPTER.pressure_flow(malformed, current_binding).accepted, "non-object flow payload rejected")
	var ambiguous: Dictionary = current_flow.duplicate(true)
	ambiguous.connection_id = "different:leak"
	_check(not SIBLING_ADAPTER.pressure_flow(ambiguous, current_binding).accepted, "mixed flat and payload identity rejected")
	var missing_order: Dictionary = current_flow.duplicate(true)
	missing_order.erase("sequence")
	_check(not SIBLING_ADAPTER.pressure_flow(missing_order, current_binding).accepted, "current flow cannot invent ordering")
	_check(SIBLING_ADAPTER.pressure_flow(missing_order, current_binding, 12).accepted, "explicit sequencing supports a labelled unsequenced caller")
	var principal: Dictionary = actor.duplicate(true)
	principal.kind = "spacecraft"
	principal.state = {"pose_frame": "physical_principal_axes"}
	_check(not SIBLING_ADAPTER.physical_snapshot(principal, 30, 7).accepted, "persistent spacecraft principal frame cannot masquerade as the hull frame")
	_check(not SIBLING_ADAPTER.spacecraft_exhaust(principal, bindings, 30, 7).accepted, "principal frame cannot misplace hull-mounted nozzle effects")
	actor.state = {"pose_frame": "sector_local_canonical", "adapter": {}}
	_check(SIBLING_ADAPTER.physical_snapshot(actor, 30, 7).accepted, "current astronaut canonical sector frame remains accepted")
	var machine: Dictionary = {"id": "fan:one", "generation": 4, "power_fraction": 0.4}
	var light: Dictionary = SIBLING_ADAPTER.machine_state(machine, {"region_id": "fan_light"}, 66, 3)
	_check(light["accepted"] and light["event"]["payload"]["power_fraction"] == 0.4, "completed machine power drives illumination input")
