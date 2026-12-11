extends SceneTree
## Behavioural headless qualification; rendering must be tested separately.

const FX = preload("res://presentation/fx/spatial_fx.gd")
const TELEMETRY = preload("res://presentation/telemetry/frame_telemetry.gd")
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
	telemetry.free()
