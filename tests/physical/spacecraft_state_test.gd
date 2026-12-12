extends SceneTree
## Persistent JSON boundary plus actual spacecraft ownership transfer.
## Requires the cumulative coordinator cohort; no substitute backend is admitted.
const SHIP3 = preload("res://gameplay/spacecraft/spacecraft_body_3d.gd")
const SHIP2 = preload("res://gameplay/spacecraft/spacecraft_body_2d.gd")
const MODEL = preload("res://gameplay/spacecraft/spacecraft_model.gd")
const CODEC = preload("res://gameplay/spacecraft/spacecraft_state_codec.gd")
const U = preload("res://core/physics_domains/physical_units.gd")
const COORDINATOR = preload("res://core/physics_domains/domain_coordinator.gd")
const ADAPTER = preload("res://core/physics_domains/body_adapter.gd")
var checks: int = 0
var failures: int = 0
var retained_failures: Array[String] = []
var metrics: Dictionary = {}

func _initialize() -> void:
    call_deferred("_run")

func check(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failures += 1
        retained_failures.append(label)
        push_error("SPACECRAFT_STATE: " + label)

func ticks(count: int = 2) -> void:
    for i in range(count):
        await physics_frame
        await process_frame

func make3(record: Dictionary) -> Node:
    var ship = SHIP3.new()
    ship.configure(str(record.state.adapter.vessel_id), str(record.entity_id), int(record.generation))
    ship.sector_id = str(record.sector_id)
    ship.collision_layer = 0
    ship.collision_mask = 0
    return ship

func make2(record: Dictionary) -> Node:
    var ship = SHIP2.new()
    ship.configure(str(record.state.adapter.vessel_id), str(record.entity_id), int(record.generation))
    ship.sector_id = str(record.sector_id)
    ship.collision_layer = 0
    ship.collision_mask = 0
    return ship

func stable_json(value: Variant) -> String:
    return JSON.stringify(value, "", true)

func codec_body_tests(dimensions: int) -> void:
    var label: String = str(dimensions) + "d:"
    var body: Variant = SHIP3.new() if dimensions == 3 else SHIP2.new()
    body.configure("utility_shuttle", "state:ship:" + str(dimensions), 4)
    body.collision_layer = 0
    body.collision_mask = 0
    body.model.command.assist = false
    root.add_child(body)
    body.model.definition.modules.append({"id": "cargo:persisted", "kind": "cargo", "mass_kg": 600.0,
        "position_m": Vector3(3, 2, 0), "size_m": Vector3.ONE,
        "inertia_tensor_kg_m2": Basis.from_scale(Vector3(200, 300, 400))})
    body.model.mass_properties = MODEL.calculate_mass_properties(body.model.definition.modules)
    body._apply_mass_properties()
    body.set_component_enabled("thruster:0", false)
    body.model.energy_j = 123456.0
    body.model.last_sequence = 73
    body.model.last_tick = 91
    body._applied_transactions["state:approved:1"] = true
    check(bool(body.board("state:crew", 4).accepted), label + "crew_capture_for_persistence")
    var packed: Variant = body.export_physical_state()
    check(packed is Dictionary and U.json_safe(packed), label + "payload_is_json_only")
    var decoded: Variant = JSON.parse_string(JSON.stringify(packed))
    check(decoded is Dictionary, label + "real_json_roundtrip")
    var clone: Variant = SHIP3.new() if dimensions == 3 else SHIP2.new()
    clone.configure("eva_rig", "state:clone:" + str(dimensions), 9)
    clone.collision_layer = 0
    clone.collision_mask = 0
    root.add_child(clone)
    check(clone.import_physical_state(decoded), label + "validated_restore")
    check(absf(clone.mass - 3100.0) < 0.001 and clone.occupant_id == "state:crew", label + "crew_and_cargo_mass_restored")
    check(clone.model.definition.modules.size() == 3 and clone.crew_payload.mass_kg == 100.0, label + "crew_module_consistency")
    check(not bool(clone.model.definition.thrusters[0].enabled), label + "disabled_component_restored")
    check(absf(clone.model.energy_j - 123456.0) < 0.0001 and not bool(clone.model.command.assist), label + "energy_and_assistance_restored")
    check(clone.model.last_sequence == 73 and clone.model.last_tick == 91 and clone._applied_transactions.has("state:approved:1"), label + "command_and_transaction_cursors_restored")
    var tensor: Basis = clone.model.definition.modules[1].inertia_tensor_kg_m2
    check(tensor.is_equal_approx(Basis.from_scale(Vector3(200, 300, 400))), label + "custom_tensor_roundtrip")
    check(stable_json(clone.export_physical_state()) == stable_json(packed), label + "full_payload_roundtrip_equal")
    var canonical: Dictionary = clone.entity_record()
    check(U.record_error(canonical).is_empty() and U.json_safe(canonical), label + "canonical_record_has_no_engine_variants")
    check(canonical.state.linear_velocity_reference == "center_of_mass", label + "velocity_reference_is_explicit")

    check(clone.validate_physical_record(canonical), label + "canonical_module_mass_model_is_self_consistent")
    var rounded: Dictionary = canonical.duplicate(true)
    rounded.mass_kg = float(rounded.mass_kg) * (1.0 + 2.0 * 1.1920928955078125e-7)
    rounded.state.physical_inertia.diagonal_kg_m2[2] *= 1.0 + 2.0 * 1.1920928955078125e-7
    check(clone.validate_physical_record(rounded), label + "float32_relative_rounding_is_admitted")
    var mismatch: Dictionary = canonical.duplicate(true)
    mismatch.mass_kg = float(mismatch.mass_kg) + 100.0
    check(not clone.validate_physical_record(mismatch), label + "positive_but_inconsistent_native_mass_rejected")
    var before_mass: float = clone.mass
    var before_native_inertia: Variant = clone.inertia
    var before_native_center: Variant = clone.center_of_mass
    var before_adapter_state: String = stable_json(clone.export_physical_state())
    var adapter = ADAPTER.new(clone, "2d" if dimensions == 2 else "3d")
    check(not adapter.apply_record(mismatch), label + "wrapper_rejects_mass_mismatch_before_mutation")
    check(clone.mass == before_mass and clone.inertia == before_native_inertia and clone.center_of_mass == before_native_center and stable_json(clone.export_physical_state()) == before_adapter_state, label + "rejected_record_preserves_native_and_model_state")
    mismatch = canonical.duplicate(true)
    mismatch.state.physical_inertia.diagonal_kg_m2[2] *= 1.1
    check(not clone.validate_physical_record(mismatch) and not adapter.apply_record(mismatch), label + "positive_but_inconsistent_native_inertia_rejected")
    check(clone.inertia == before_native_inertia and stable_json(clone.export_physical_state()) == before_adapter_state, label + "inertia_rejection_is_transactional")
    var carried: Dictionary = canonical.duplicate(true)
    if dimensions == 3:
        carried.state.physical_inertia.diagonal_kg_m2[0] = 0.0
        carried.state.physical_inertia.diagonal_kg_m2[1] = 0.0
        check(clone.validate_physical_record(carried), label + "planar_source_allows_factory_to_fill_missing_xy_inertia")
        carried.state.physical_inertia.diagonal_kg_m2[0] = float(canonical.state.physical_inertia.diagonal_kg_m2[0]) * 1.1
        check(not clone.validate_physical_record(carried), label + "supplied_volumetric_moment_must_match_module_model")
    else:
        carried.state.physical_inertia.diagonal_kg_m2[0] = 123.0
        carried.state.physical_inertia.diagonal_kg_m2[1] = 456.0
        check(clone.validate_physical_record(carried), label + "planar_dynamics_preserve_carried_volumetric_metadata")

    check(not clone.can_transfer_domain("3d" if dimensions == 2 else "2d"), label + "occupied_or_offaxis_transfer_refused")

    var before: String = stable_json(clone.export_physical_state())
    var invalid_energy: Dictionary = decoded.duplicate(true)
    invalid_energy.energy_j = -1.0
    check(not clone.import_physical_state(invalid_energy) and stable_json(clone.export_physical_state()) == before, label + "negative_energy_restore_is_atomic")
    var invalid_nozzle: Dictionary = decoded.duplicate(true)
    invalid_nozzle.disabled_thruster_ids.append("nonexistent:thruster")
    check(not clone.import_physical_state(invalid_nozzle) and stable_json(clone.export_physical_state()) == before, label + "unknown_nozzle_restore_is_atomic")
    var invalid_tensor: Dictionary = decoded.duplicate(true)
    invalid_tensor.modules[1].inertia_tensor_kg_m2 = [1, 4, 0, 0, 1, 0, 0, 0, 1]
    check(not clone.import_physical_state(invalid_tensor) and stable_json(clone.export_physical_state()) == before, label + "asymmetric_tensor_rejected_without_mutation")
    var invalid_crew: Dictionary = decoded.duplicate(true)
    invalid_crew.crew_payload.mass_kg = 101.0
    check(not clone.import_physical_state(invalid_crew) and stable_json(clone.export_physical_state()) == before, label + "inconsistent_crew_mass_rejected_without_mutation")
    var handle := Node.new()
    body.model.definition.modules[0]["runtime_handle"] = handle
    check(body.export_physical_state() == null, label + "runtime_handle_blocks_export")
    body.model.definition.modules[0].erase("runtime_handle")
    handle.free()
    metrics[label + "json_payload_bytes"] = JSON.stringify(packed).length()
    body.queue_free()
    clone.queue_free()
    await process_frame

func transfer_tests() -> void:
    var coordinator = COORDINATOR.new()
    root.add_child(coordinator)
    var host2 := Node2D.new()
    var host3 := Node3D.new()
    root.add_child(host2)
    root.add_child(host3)
    coordinator.register_frame("state:planar", Transform3D.IDENTITY)
    coordinator.register_frame("state:volume", Transform3D.IDENTITY)
    coordinator.register_domain("2d", host2, make2)
    coordinator.register_domain("3d", host3, make3)
    var body = SHIP3.new()
    body.configure("utility_shuttle", "state:transfer", 0)
    body.sector_id = "state:volume"
    body.model.command.assist = false
    body.model.energy_j = 987654.0
    body.set_component_enabled("thruster:5", false)
    body.collision_layer = 0
    body.collision_mask = 0
    host3.add_child(body)
    body.position = Vector3(4, 2, 0)
    body.linear_velocity = Vector3(0.2, -0.1, 0)
    body.angular_velocity = Vector3(0, 0, 0.15)
    var record: Dictionary = body.entity_record()
    record.state["equipment_ids"] = ["state:suit", "state:tether"]
    record.state["inventory_ids"] = ["state:sample"]
    record.state["damage_id"] = "state:damage"
    record = JSON.parse_string(JSON.stringify(record))
    var registration: Dictionary = coordinator.register_entity(record, body)
    check(bool(registration.accepted), "actual_vessel_canonical_registration")
    if not bool(registration.accepted):
        body.queue_free()
        host2.queue_free()
        host3.queue_free()
        coordinator.queue_free()
        await process_frame
        return
    var request_tick: int = Engine.get_physics_frames() + 1
    var request: Dictionary = {"request_id": "state:to2d", "entity_id": "state:transfer", "expected_generation": 0,
        "source_domain": "3d", "destination_domain": "2d", "target_sector_id": "state:planar",
        "requested_tick": request_tick, "capture_policy": "reject"}
    check(bool(coordinator.request_transfer(request).accepted), "real_vessel_transfer_staged")
    await physics_frame
    var receipts: Array = coordinator.advance_fixed_tick(Engine.get_physics_frames())
    var planar = coordinator.current_body("state:transfer")
    check(planar is RigidBody2D and planar != body and coordinator.active_authorities("state:transfer") == 1, "real_planar_body_is_sole_owner")
    if not planar is RigidBody2D:
        host2.queue_free()
        host3.queue_free()
        coordinator.queue_free()
        await process_frame
        return
    var planar_record: Dictionary = coordinator.snapshot("state:transfer")
    check(int(planar_record.generation) == 1 and planar_record.physics_domain == "2d", "transfer_advances_generation")
    check(planar.model.energy_j == 987654.0 and not bool(planar.model.definition.thrusters[5].enabled), "physical_adapter_state_survives_transfer")
    check(planar_record.state.equipment_ids == ["state:suit", "state:tether"] and planar_record.state.inventory_ids == ["state:sample"] and planar_record.state.damage_id == "state:damage", "persistent_references_survive_transfer")
    check(not bool(planar.submit_command({"generation": 0, "sequence": 8, "tick": 8}).accepted), "stale_pretransfer_command_rejected")
    check(not bool(coordinator.request_transfer(request).accepted), "duplicate_transfer_id_rejected")
    var to_volume: Dictionary = {"request_id": "state:to3d", "entity_id": "state:transfer", "expected_generation": 1,
        "source_domain": "2d", "destination_domain": "3d", "target_sector_id": "state:volume",
        "requested_tick": Engine.get_physics_frames() + 1, "capture_policy": "reject"}
    check(bool(coordinator.request_transfer(to_volume).accepted), "return_transfer_staged")
    await physics_frame
    receipts.append_array(coordinator.advance_fixed_tick(Engine.get_physics_frames()))
    var returned = coordinator.current_body("state:transfer")
    check(returned is RigidBody3D and coordinator.active_authorities("state:transfer") == 1 and returned.generation == 2, "real_volumetric_body_reacquires_sole_authority")
    check(returned.model.energy_j == 987654.0 and absf(returned.mass - 2400.0) < 0.001, "roundtrip_preserves_energy_and_mass")
    metrics["actual_transfer_receipt_count"] = receipts.size()
    metrics["final_owner_generation"] = returned.generation
    coordinator.retire_entity("state:transfer", 2)
    host2.queue_free()
    host3.queue_free()
    coordinator.queue_free()
    await process_frame

func command_boundary_tests(dimensions: int) -> void:
    var label: String = str(dimensions) + "d:command:"
    var body: Variant = SHIP3.new() if dimensions == 3 else SHIP2.new()
    body.configure("utility_shuttle", "command:ship:" + str(dimensions), 3)
    body.freeze = true
    body.collision_layer = 0
    body.collision_mask = 0
    root.add_child(body)
    var base: Dictionary = {"entity_id": body.entity_id, "generation": 3, "sequence": 0, "tick": 1,
        "translation": Vector3(0.2, 0, 0), "rotation": Vector3.ZERO, "assist": false, "brake": false}
    check(bool(body.submit_command(base).accepted), label + "valid_envelope_accepted")
    var original_command: Dictionary = body.model.command.duplicate(true)
    var original_payload: String = stable_json(body.export_physical_state())
    var original_throttles: PackedFloat64Array = body.model.throttles.duplicate()
    # Every rejection is tried with a fresh future cursor. A malformed command
    # must not consume it or alter the preceding authoritative command.
    var rejected: Array[Dictionary] = [
        {"name": "fractional_generation", "patch": {"generation": 3.9}},
        {"name": "float_generation", "patch": {"generation": 3.0}},
        {"name": "string_generation", "patch": {"generation": "3"}},
        {"name": "boolean_generation", "patch": {"generation": true}},
        {"name": "fractional_sequence", "patch": {"sequence": 1.9}},
        {"name": "float_sequence", "patch": {"sequence": 1.0}},
        {"name": "string_sequence", "patch": {"sequence": "1"}},
        {"name": "fractional_tick", "patch": {"tick": 2.9}},
        {"name": "float_tick", "patch": {"tick": 2.0}},
        {"name": "boolean_tick", "patch": {"tick": true}},
        {"name": "vector_array", "patch": {"translation": [1, 0, 0]}},
        {"name": "vector_string", "patch": {"translation": "right"}},
        {"name": "wrong_dimensional_vector", "patch": {"rotation": Vector2.ONE}},
        {"name": "null_vector", "patch": {"rotation": null}},
        {"name": "nonfinite_translation", "patch": {"translation": Vector3(NAN, 0, 0)}},
        {"name": "nonfinite_rotation", "patch": {"rotation": Vector3(INF, 0, 0)}},
        {"name": "integer_assist", "patch": {"assist": 1}},
        {"name": "string_brake", "patch": {"brake": "false"}},
        {"name": "wrong_entity", "patch": {"entity_id": "command:other"}},
        {"name": "nonstring_entity", "patch": {"entity_id": 123}},
        {"name": "stale_generation", "patch": {"generation": 2}},
        {"name": "duplicate_sequence", "patch": {"sequence": 0}},
        {"name": "stale_tick", "patch": {"tick": 0}},
        {"name": "future_cursor_invalid_payload", "patch": {"sequence": 1000000, "translation": 42}}
    ]
    for malformed in rejected:
        var candidate: Dictionary = base.duplicate(true)
        candidate.sequence = 1
        candidate.tick = 2
        candidate.merge(malformed.patch, true)
        var receipt: Dictionary = body.submit_command(candidate)
        check(not bool(receipt.accepted), label + str(malformed.name) + "_rejected")
        check(body.model.command == original_command and body.model.throttles == original_throttles
            and stable_json(body.export_physical_state()) == original_payload,
            label + str(malformed.name) + "_atomic")
    for missing in ["generation", "sequence", "tick"]:
        var candidate: Dictionary = base.duplicate(true)
        candidate.sequence = 1
        candidate.tick = 2
        candidate.erase(missing)
        check(not bool(body.submit_command(candidate).accepted), label + "missing_" + missing + "_rejected")
    var next_command: Dictionary = {"generation": 3, "sequence": 1, "tick": 2,
        "translation": Vector3(5, 0, 0), "rotation": Vector3.ZERO}
    check(bool(body.submit_command(next_command).accepted), label + "valid_command_after_rejections")
    check(body.model.last_sequence == 1 and body.model.last_tick == 2 and
        (body.model.command.translation as Vector3).is_equal_approx(Vector3.RIGHT),
        label + "only_valid_command_advances_cursor_and_clamps_magnitude")
    metrics[label + "malformed_payloads_rejected"] = rejected.size() + 3
    body.queue_free()
    await process_frame

func _run() -> void:
    await command_boundary_tests(2)
    await command_boundary_tests(3)
    await codec_body_tests(2)
    await codec_body_tests(3)
    await transfer_tests()
    print("ES_PHYSICAL_RESULT " + JSON.stringify({"suite": "spacecraft_state", "checks": checks, "failures": failures,
        "backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(),
        "metrics": metrics, "retained_failures": retained_failures,
        "evidence_class": "reconstructed_source_runtime_qualification_required"}))
    quit(0 if failures == 0 else 1)
