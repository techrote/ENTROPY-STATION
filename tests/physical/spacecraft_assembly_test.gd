extends SceneTree
## Reconstructed adverse assembly tests. New source must be qualified afresh.
const SHIP = preload("res://gameplay/spacecraft/spacecraft_body_3d.gd")
const LINKS = preload("res://gameplay/spacecraft/mechanical_links.gd")
var checks: int = 0
var failures: int = 0
var retained_failures: Array[String] = []
var metrics: Dictionary = {}

class NativePublicationProbe extends Node:
    var ship: Variant
    var observed: bool = false
    var linear_error: float = INF
    var angular_error: float = INF
    var principal_frame_error: float = INF
    var physics_frame: int = -1

    func _physics_process(_delta: float) -> void:
        if observed or not is_instance_valid(ship) or ship.construction_receipts.is_empty():
            return
        observed = true
        physics_frame = Engine.get_physics_frames()
        # This callback follows the vessel's commit callback in the same tick,
        # before the next native solve. Read actual native velocities, not cache.
        var rid: RID = ship.get_rid()
        var before_v: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
        var before_w: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
        var native_transform: Transform3D = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM)
        principal_frame_error = maxf(native_transform.basis.x.distance_to(ship.global_basis.x),
            maxf(native_transform.basis.y.distance_to(ship.global_basis.y), native_transform.basis.z.distance_to(ship.global_basis.z)))
        var axis: Vector3 = ship.global_basis.x
        ship.apply_central_impulse(Vector3(float(ship.mass), 0, 0))
        ship.apply_torque_impulse(axis * float(ship.inertia.x) * 0.01)
        var after_v: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
        var after_w: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
        linear_error = (after_v - before_v).distance_to(Vector3.RIGHT)
        angular_error = (after_w - before_w).distance_to(axis * 0.01)
        ship.linear_velocity = before_v
        ship.angular_velocity = before_w
        set_physics_process(false)

func _initialize() -> void:
    call_deferred("_run")

func check(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failures += 1
        retained_failures.append(label)
        push_error("SPACECRAFT_ASSEMBLY: " + label)

func ticks(count: int = 2) -> void:
    for i in range(count):
        await physics_frame
        await process_frame

func ship_at(id: String, point: Vector3) -> Variant:
    var ship = SHIP.new()
    ship.configure("utility_shuttle", id)
    ship.model.command.assist = false
    ship.collision_layer = 0
    ship.collision_mask = 0
    root.add_child(ship)
    ship.global_position = point
    return ship

func transaction(ship: Node, id: String, module_id: String = "cargo") -> Dictionary:
    return {"approved": true, "transaction_id": id, "entity_id": ship.entity_id,
        "expected_generation": ship.generation, "operation": "attach_module",
        "module": {"id": module_id, "kind": "cargo", "mass_kg": 600.0,
        "position_m": Vector3(3, 2, 1), "size_m": Vector3.ONE,
        "inertia_tensor_kg_m2": Basis.from_scale(Vector3(1100, 1300, 1700))},
        "incoming_linear_velocity_m_s": Vector3.ZERO,
        "incoming_angular_velocity_rad_s": Vector3(0.4, 0.2, -0.3)}

func receipt_boundary_tests() -> void:
    var ship = ship_at("assembly:boundary", Vector3(80, 0, 100))
    ship.generation = 3
    var valid: Dictionary = transaction(ship, "assembly:boundary:valid")
    var before_payload: String = JSON.stringify(ship.export_physical_state())
    var before_mass: float = ship.mass
    var cases: Array[Dictionary] = [
        {"field": "approved", "value": "true", "label": "text_approval"},
        {"field": "approved", "value": 1, "label": "integer_approval"},
        {"field": "approved", "value": null, "label": "null_approval"},
        {"field": "expected_generation", "value": 3.9, "label": "fractional_generation"},
        {"field": "expected_generation", "value": 3.0, "label": "decoder_float_runtime_generation"},
        {"field": "expected_generation", "value": "3", "label": "text_generation"},
        {"field": "expected_generation", "value": true, "label": "bool_generation"},
        {"field": "expected_generation", "value": -1, "label": "stale_generation"},
        {"field": "transaction_id", "value": 4, "label": "integer_transaction_id"},
        {"field": "transaction_id", "value": [], "label": "array_transaction_id"},
        {"field": "entity_id", "value": 4, "label": "integer_entity_id"},
        {"field": "operation", "value": true, "label": "bool_operation"},
        {"field": "module.id", "value": 7, "label": "integer_module_id"},
        {"field": "module.kind", "value": true, "label": "bool_module_kind"},
        {"field": "module.mass_kg", "value": true, "label": "bool_mass"},
        {"field": "module.mass_kg", "value": NAN, "label": "nonfinite_mass"},
        {"field": "module.position_m", "value": [3.0, 2.0, 1.0], "label": "undecoded_module_position"},
        {"field": "incoming_linear_velocity_m_s", "value": [0.0, 0.0, 0.0], "label": "undecoded_velocity"},
        {"field": "incoming_angular_velocity_rad_s", "value": Vector3(INF, 0, 0), "label": "nonfinite_spin"}]
    for adverse in cases:
        var request: Dictionary = valid.duplicate(true)
        var field: String = adverse.field
        if field.begins_with("module."):
            request.module[field.trim_prefix("module.")] = adverse.value
        else:
            request[field] = adverse.value
        check(not bool(ship.queue_construction(request).accepted), "receipt_rejected:" + str(adverse.label))
        check(ship._pending_construction.is_empty() and ship.mass == before_mass and JSON.stringify(ship.export_physical_state()) == before_payload,
            "receipt_rejection_is_atomic:" + str(adverse.label))
    for field in ["approved", "transaction_id", "entity_id", "expected_generation", "operation", "module"]:
        var request: Dictionary = valid.duplicate(true)
        request.erase(field)
        check(not bool(ship.queue_construction(request).accepted) and ship._pending_construction.is_empty(), "missing_receipt_field:" + field)
    check(bool(ship.queue_construction(valid).accepted), "valid_receipt_after_rejected_claims")
    await ticks(3)
    check(absf(ship.mass - before_mass - 600.0) < 0.001 and ship.construction_receipts.size() == 1 and bool(ship.construction_receipts[0].accepted),
        "rejected_claims_do_not_consume_transaction")
    ship.queue_free()
    await process_frame

func _run() -> void:
    await receipt_boundary_tests()
    var ship = ship_at("assembly:custom", Vector3(0, 0, 100))
    await ticks()
    var native_probe := NativePublicationProbe.new()
    native_probe.ship = ship
    native_probe.process_physics_priority = 100
    root.add_child(native_probe)
    var request: Dictionary = transaction(ship, "assembly:custom:1")
    check(bool(ship.queue_construction(request).accepted), "custom_tensor_attachment_staged")
    check(not bool(ship.queue_construction(request).accepted), "duplicate_pending_transaction_rejected")
    var duplicate: Dictionary = request.duplicate(true)
    duplicate.transaction_id = "assembly:custom:2"
    check(not bool(ship.queue_construction(duplicate).accepted), "duplicate_pending_module_id_rejected")
    await ticks(3)
    check(absf(ship.mass - 3000.0) < 0.001, "custom_module_mass_committed")
    metrics["same_tick_construction_linear_error_m_s"] = native_probe.linear_error
    metrics["same_tick_construction_angular_error_rad_s"] = native_probe.angular_error
    metrics["same_tick_construction_physics_frame"] = native_probe.physics_frame
    metrics["same_tick_construction_principal_frame_error"] = native_probe.principal_frame_error
    check(native_probe.observed and native_probe.principal_frame_error < 0.000001, "same_tick_construction_publishes_principal_frame")
    check(native_probe.observed and native_probe.linear_error < 0.005, "same_tick_construction_publishes_native_mass")
    check(native_probe.observed and native_probe.angular_error < 0.00001, "same_tick_construction_publishes_native_inertia")
    native_probe.queue_free()
    check(ship.construction_receipts.size() == 1 and bool(ship.construction_receipts[0].accepted), "single_assembly_receipt")
    var expected_h: Vector3 = Basis.from_scale(Vector3(1100, 1300, 1700)) * Vector3(0.4, 0.2, -0.3)
    var recorded_h: Vector3 = ship.construction_receipts[0].angular_momentum_kg_m2_s
    var error: float = expected_h.distance_to(recorded_h)
    metrics["custom_inertia_capture_angular_momentum_error_kg_m2_s"] = error
    metrics["retained_pre_fix_error_kg_m2_s"] = 669.328063964844
    check(error < 0.001, "custom_incoming_inertia_contributes_momentum")
    check(not bool(ship.queue_construction(request).accepted), "applied_transaction_idempotent")
    ship.linear_velocity = Vector3.ZERO
    ship.angular_velocity = Vector3.ZERO
    ship.apply_central_impulse(Vector3(1500, 0, 0))
    await ticks(3)
    metrics["assembled_impulse_velocity_m_s"] = ship.linear_velocity.x
    check(ship.linear_velocity.distance_to(Vector3(0.5, 0, 0)) < 0.005, "native_backend_uses_assembled_mass")
    ship.queue_free()
    await process_frame

    var links = LINKS.new()
    root.add_child(links)
    var race = ship_at("assembly:race", Vector3(20, 0, 100))
    var anchor := StaticBody3D.new()
    root.add_child(anchor)
    anchor.global_position = race.global_position
    await ticks()
    var race_request: Dictionary = transaction(race, "assembly:race:1")
    race_request.incoming_angular_velocity_rad_s = Vector3.ZERO
    check(bool(race.queue_construction(race_request).accepted), "race_attachment_staged")
    check(bool(links.request_dock(race, anchor).accepted), "dock_after_stage")
    await ticks(3)
    check(absf(race.mass - 2400.0) < 0.001 and race.docked, "constraint_change_prevents_partial_mass_commit")
    check(race.construction_receipts.size() == 1 and not bool(race.construction_receipts[0].accepted) and race.construction_receipts[0].reason == "constraint_or_authority_changed_at_commit", "constraint_race_records_rejection")
    links.release_dock(race)
    await ticks()
    check(bool(race.queue_construction(race_request).accepted), "rejected_transaction_can_retry_when_constraint_released")
    await ticks(3)
    check(absf(race.mass - 3000.0) < 0.001, "retry_commits_once")
    race.set_physics_authority(false)
    check(not bool(race.queue_construction(transaction(race, "assembly:inactive", "cargo:inactive")).accepted), "inactive_authority_rejects_construction")
    race.queue_free()
    anchor.queue_free()
    links.queue_free()
    await process_frame

    var restored = ship_at("assembly:restore", Vector3(40, 0, 100))
    await ticks()
    var saved: Dictionary = restored.export_physical_state()
    check(bool(restored.queue_construction(transaction(restored, "assembly:uncommitted")).accepted) and restored.import_physical_state(saved), "restore_after_staging")
    await ticks(3)
    check(absf(restored.mass - 2400.0) < 0.001 and restored.construction_receipts.is_empty(), "restore_cancels_uncommitted_construction")
    restored.queue_free()
    await process_frame
    print("ES_PHYSICAL_RESULT " + JSON.stringify({"suite": "spacecraft_assembly", "checks": checks, "failures": failures,
        "backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(),
        "metrics": metrics, "retained_failures": retained_failures,
        "evidence_class": "reconstructed_source_runtime_qualification_required"}))
    quit(0 if failures == 0 else 1)
