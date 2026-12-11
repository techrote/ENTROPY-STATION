extends SceneTree
## Crew mass, native impulses, complete P/L balance, preview and rollback.
## Reconstructed after executor loss; exact-tree runtime results are required.
const SHIP3 = preload("res://gameplay/spacecraft/spacecraft_body_3d.gd")
const SHIP2 = preload("res://gameplay/spacecraft/spacecraft_body_2d.gd")
const MODEL = preload("res://gameplay/spacecraft/spacecraft_model.gd")
const CREW = preload("res://gameplay/spacecraft/crew_payload.gd")
const CODEC = preload("res://gameplay/spacecraft/spacecraft_state_codec.gd")
const LINKS = preload("res://gameplay/spacecraft/mechanical_links.gd")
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
        push_error("SPACECRAFT_CREW: " + label)

func ticks(count: int = 2) -> void:
    for i in range(count):
        await physics_frame
        await process_frame

func pose(body, dimensions: int) -> Dictionary:
    return {"position_m": body.global_position if dimensions == 3 else SHIP2.to_si(body.global_position),
        "orientation": body.hull_basis().get_rotation_quaternion(),
        "velocity_m_s": body.linear_velocity if dimensions == 3 else SHIP2.to_si(body.linear_velocity),
        "spin_rad_s": body.angular_velocity if dimensions == 3 else Vector3(0, 0, -body.angular_velocity)}

func momentum(body, dimensions: int) -> Dictionary:
    var values: Dictionary = pose(body, dimensions)
    var frame: Basis = body.hull_basis()
    var properties: Dictionary = body.model.mass_properties
    var center: Vector3 = values.position_m + frame * (properties.center_of_mass_m as Vector3)
    var p: Vector3 = (values.velocity_m_s as Vector3) * body.mass
    return {"p": p, "h": CREW.world_tensor(properties, frame) * (values.spin_rad_s as Vector3) + center.cross(p)}

func actor_record(actor_id: String, dimensions: int, position_m: Vector3, velocity_m_s: Vector3, spin: Vector3, q: Quaternion) -> Dictionary:
    return {"entity_id": actor_id, "mass_kg": 100.0,
        "sector_id": "physical:exterior" if dimensions == 3 else "physical:planar",
        "physics_domain": "3d" if dimensions == 3 else "2d",
        "pose_m": {"position_xyz": CODEC.array3(position_m), "quaternion_xyzw": CODEC.array4(q)},
        "linear_velocity_m_s": CODEC.array3(velocity_m_s), "angular_velocity_rad_s": CODEC.array3(spin),
        "state": {"physical_inertia_kg_m2": [29.56, 5.12, 29.56] if dimensions == 3 else [0, 0, 30.4133333333]}}

func actor_momentum(actor: Dictionary) -> Dictionary:
    var position_m: Vector3 = CREW.vector(actor.pose_m.position_xyz)
    var v: Vector3 = CREW.vector(actor.linear_velocity_m_s)
    var w: Vector3 = CREW.vector(actor.angular_velocity_rad_s)
    var q: Quaternion = CREW.orientation(actor.pose_m.quaternion_xyzw)
    var i: Vector3 = CREW.vector(actor.state.physical_inertia_kg_m2)
    var p: Vector3 = v * float(actor.mass_kg)
    var frame := Basis(q)
    return {"p": p, "h": frame * Basis.from_scale(i) * frame.transposed() * w + position_m.cross(p)}

func collider_count(body) -> int:
    var count: int = 0
    for child in body.get_children():
        if child is CollisionShape3D or child is CollisionShape2D:
            count += 1
    return count

func native_velocities(body: Variant, dimensions: int) -> Dictionary:
    if dimensions == 3:
        return {
            "linear_velocity": PhysicsServer3D.body_get_state(body.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY),
            "angular_velocity": PhysicsServer3D.body_get_state(body.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)}
    return {
        "linear_velocity": SHIP2.to_si(PhysicsServer2D.body_get_state(body.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY)),
        "angular_velocity": Vector3(0, 0, -float(PhysicsServer2D.body_get_state(body.get_rid(), PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY)))}

func native_impulse_probe(body: Variant, dimensions: int, mass_kg: float) -> Dictionary:
    # Read native velocities immediately: wrapper inverse_mass is only a cache
    # and reported the new mass even during the retained 2400/2500kg failure.
    var native_v := Vector3.ZERO
    var native_w := Vector3.ZERO
    var expected_w := Vector3.ZERO
    if dimensions == 3:
        body.linear_velocity = Vector3.ZERO
        body.angular_velocity = Vector3.ZERO
        expected_w = body.global_basis.x * 0.01
        body.apply_central_impulse(Vector3(mass_kg, 0, 0))
        body.apply_torque_impulse(body.global_basis.x * float(body.inertia.x) * 0.01)
        native_v = PhysicsServer3D.body_get_state(body.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
        native_w = PhysicsServer3D.body_get_state(body.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
    else:
        body.linear_velocity = Vector2.ZERO
        body.angular_velocity = 0.0
        expected_w = Vector3(0, 0, 0.01)
        body.apply_central_impulse(Vector2(mass_kg * SHIP2.PPM, 0))
        body.apply_torque_impulse(-float(body.inertia) * 0.01)
        native_v = SHIP2.to_si(PhysicsServer2D.body_get_state(body.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY))
        native_w = Vector3(0, 0, -float(PhysicsServer2D.body_get_state(body.get_rid(), PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY)))
    return {"linear_velocity": native_v, "angular_error": native_w.distance_to(expected_w)}

func dimension_tests(dimensions: int) -> void:
    var label: String = str(dimensions) + "d:"
    var body: Variant = SHIP3.new() if dimensions == 3 else SHIP2.new()
    check(body.configure("utility_shuttle", "crew:ship:" + str(dimensions)), label + "configured")
    body.model.command.assist = false
    body.collision_layer = 0
    body.collision_mask = 0
    root.add_child(body)
    var entry_impulse: Dictionary = native_impulse_probe(body, dimensions, 2400.0)
    check((entry_impulse.linear_velocity as Vector3).distance_to(Vector3(1, 0, 0)) < 0.005, label + "tree_entry_publishes_native_mass")
    check(float(entry_impulse.angular_error) < 0.00001, label + "tree_entry_publishes_native_inertia")
    if dimensions == 3:
        body.global_position = Vector3(8, 4, 0)
        body.global_basis = Basis(Vector3.UP, 0.31)
        body.linear_velocity = Vector3(1.2, -0.3, 0.4)
        body.angular_velocity = Vector3(0.08, -0.03, 0.05)
    else:
        body.global_position = SHIP2.to_canvas(Vector3(8, 4, 0))
        body.global_rotation = -0.31
        body.linear_velocity = SHIP2.to_canvas(Vector3(1.2, -0.3, 0))
        body.angular_velocity = -0.05
    await ticks()
    var initial: Dictionary = pose(body, dimensions)
    var before: Dictionary = momentum(body, dimensions)
    var original_state: Variant = body.export_physical_state()
    var native_before: Dictionary = native_velocities(body, dimensions)
    body._publish_native_mass_properties()
    var native_after: Dictionary = native_velocities(body, dimensions)
    var publication_v_delta: float = (native_after.linear_velocity as Vector3).distance_to(native_before.linear_velocity)
    var publication_w_delta: float = (native_after.angular_velocity as Vector3).distance_to(native_before.angular_velocity)
    metrics[label + "publication_native_linear_delta_m_s"] = publication_v_delta
    metrics[label + "publication_native_angular_delta_rad_s"] = publication_w_delta
    metrics[label + "cached_vs_native_spin_before_publication_rad_s"] = (native_before.angular_velocity as Vector3).distance_to(initial.spin_rad_s)
    check(publication_v_delta < 0.000001 and publication_w_delta < 0.000001, label + "mass_publication_applies_no_momentum")
    check(JSON.stringify(body.export_physical_state()) == JSON.stringify(original_state), label + "mass_publication_preserves_explicit_payload")
    var count_before: int = collider_count(body)
    var actor_p: Vector3 = initial.position_m + Vector3(5, 1, 0 if dimensions == 2 else 2)
    var actor_v := Vector3(0.4, 0.7, 0 if dimensions == 2 else -0.6)
    var actor_w: Vector3 = Vector3(0, 0, 0.2) if dimensions == 2 else Vector3(-0.2, 0.4, 0.1)
    var actor_q := Quaternion(Vector3(0, 0, 1), 0.4)
    var actor: Dictionary = actor_record("crew:astronaut", dimensions, actor_p, actor_v, actor_w, actor_q)
    var actor_h: Dictionary = actor_momentum(actor)
    var boarded: Dictionary = body.board("crew:astronaut", 0, actor)
    check(bool(boarded.accepted), label + "board_valid_snapshot")
    check(absf(body.mass - 2500.0) < 0.001, label + "crew_adds_actual_mass")
    check(collider_count(body) == count_before, label + "seated_actor_does_not_duplicate_hull_collider")
    var combined: Dictionary = momentum(body, dimensions)
    var p_error: float = (combined.p as Vector3).distance_to(before.p + actor_h.p)
    var h_error: float = (combined.h as Vector3).distance_to(before.h + actor_h.h)
    metrics[label + "capture_linear_momentum_error_kg_m_s"] = p_error
    metrics[label + "capture_angular_momentum_error_kg_m2_s"] = h_error
    check(p_error < 0.01, label + "capture_linear_momentum")
    check(h_error < 0.1, label + "capture_full_angular_momentum_about_world_origin")
    check(not bool(body.board("crew:intruder", 0).accepted), label + "single_authoritative_occupant")
    check(not body.can_transfer_domain("2d" if dimensions == 3 else "3d"), label + "occupied_transfer_rejected")
    var restored: Dictionary = body.cancel_boarding("crew:astronaut", 0)
    check(bool(restored.accepted) and absf(body.mass - 2400.0) < 0.001, label + "boarding_rollback_restores_mass")
    var restored_pose: Dictionary = pose(body, dimensions)
    check((restored_pose.velocity_m_s as Vector3).distance_to(initial.velocity_m_s) < 0.00001 and (restored_pose.spin_rad_s as Vector3).distance_to(initial.spin_rad_s) < 0.00001, label + "boarding_rollback_restores_both_velocities")
    check(JSON.stringify(body.export_physical_state()) == JSON.stringify(original_state), label + "boarding_rollback_restores_payload")

    body.board("crew:astronaut", 0, actor)
    var seated_state: Variant = body.export_physical_state()
    var seated_pose: Dictionary = pose(body, dimensions)
    var seated_momentum: Dictionary = momentum(body, dimensions)
    var preview: Dictionary = body.preview_disembark("crew:astronaut", 0)
    check(bool(preview.accepted) and body.occupant_id == "crew:astronaut" and absf(body.mass - 2500.0) < 0.001, label + "preview_is_read_only")
    check(JSON.stringify(body.export_physical_state()) == JSON.stringify(seated_state), label + "preview_preserves_serialized_payload")
    var exit_result: Dictionary = body.disembark("crew:astronaut", 0)
    check(bool(exit_result.accepted) and absf(body.mass - 2400.0) < 0.001, label + "exit_removes_crew_mass")
    check((exit_result.position_m as Vector3).distance_to(preview.position_m) < 0.000001 and (exit_result.linear_velocity_m_s as Vector3).distance_to(preview.linear_velocity_m_s) < 0.000001, label + "preview_matches_committed_position_and_velocity")
    check((exit_result.angular_velocity_rad_s as Vector3).distance_to(seated_pose.spin_rad_s) < 0.000001 and absf((exit_result.orientation as Quaternion).dot(seated_pose.orientation)) > 0.999999, label + "exit_inherits_orientation_and_spin")
    var outgoing: Dictionary = actor_record("crew:astronaut", dimensions, exit_result.position_m, exit_result.linear_velocity_m_s, exit_result.angular_velocity_rad_s, exit_result.orientation)
    var outgoing_h: Dictionary = actor_momentum(outgoing)
    var remaining_h: Dictionary = momentum(body, dimensions)
    var separation_p_error: float = (seated_momentum.p as Vector3).distance_to(remaining_h.p + outgoing_h.p)
    var separation_h_error: float = (seated_momentum.h as Vector3).distance_to(remaining_h.h + outgoing_h.h)
    metrics[label + "separation_linear_momentum_error_kg_m_s"] = separation_p_error
    metrics[label + "separation_angular_momentum_error_kg_m2_s"] = separation_h_error
    check(separation_p_error < 0.01 and separation_h_error < 0.1, label + "departure_preserves_combined_linear_and_angular_momentum")
    check(bool(body.cancel_disembark("crew:astronaut", 0).accepted) and absf(body.mass - 2500.0) < 0.001 and body.occupant_id == "crew:astronaut", label + "cancel_exit_restores_occupancy_and_mass")
    var canceled_pose: Dictionary = pose(body, dimensions)
    check((canceled_pose.velocity_m_s as Vector3).distance_to(seated_pose.velocity_m_s) < 0.00001 and (canceled_pose.spin_rad_s as Vector3).distance_to(seated_pose.spin_rad_s) < 0.00001, label + "cancel_exit_restores_both_velocities")
    check(JSON.stringify(body.export_physical_state()) == JSON.stringify(seated_state), label + "cancel_exit_restores_full_payload")

    var impulse_now: Dictionary = native_impulse_probe(body, dimensions, 2500.0)
    metrics[label + "same_tick_occupied_linear_velocity_m_s"] = impulse_now.linear_velocity.x
    metrics[label + "same_tick_occupied_angular_error_rad_s"] = impulse_now.angular_error
    check((impulse_now.linear_velocity as Vector3).distance_to(Vector3(1, 0, 0)) < 0.005, label + "same_tick_native_crew_mass")
    check(float(impulse_now.angular_error) < 0.00001, label + "same_tick_native_crew_inertia")
    await ticks(3)
    var native_velocity: Vector3 = pose(body, dimensions).velocity_m_s
    metrics[label + "native_crew_mass_impulse_velocity_m_s"] = native_velocity.x
    check(native_velocity.distance_to(Vector3(1, 0, 0)) < 0.005, label + "native_solver_uses_crew_mass")
    check(not bool(body.cancel_boarding("crew:astronaut", 0).accepted), label + "boarding_rollback_refuses_advanced_solver")
    body.disembark("crew:astronaut", 0)
    var departure_impulse: Dictionary = native_impulse_probe(body, dimensions, 2400.0)
    metrics[label + "same_tick_departed_linear_velocity_m_s"] = departure_impulse.linear_velocity.x
    metrics[label + "same_tick_departed_angular_error_rad_s"] = departure_impulse.angular_error
    check((departure_impulse.linear_velocity as Vector3).distance_to(Vector3(1, 0, 0)) < 0.005, label + "same_tick_native_departed_mass")
    check(float(departure_impulse.angular_error) < 0.00001, label + "same_tick_native_departed_inertia")
    await ticks()
    check(not bool(body.cancel_disembark("crew:astronaut", 0).accepted), label + "departure_rollback_refuses_advanced_solver")
    var bad: Dictionary = actor.duplicate(true)
    bad.mass_kg = -1.0
    check(not bool(body.board("crew:astronaut", 0, bad).accepted), label + "negative_crew_mass_rejected")
    bad = actor.duplicate(true)
    bad.entity_id = "wrong:identity"
    check(not bool(body.board("crew:astronaut", 0, bad).accepted), label + "crew_identity_mismatch_rejected")
    bad = actor.duplicate(true)
    bad.sector_id = "unsupported:other-sector"
    check(not bool(body.board("crew:astronaut", 0, bad).accepted), label + "mismatched_sector_rejected")
    bad = actor.duplicate(true)
    bad.physics_domain = "2d" if dimensions == 3 else "3d"
    check(not bool(body.board("crew:astronaut", 0, bad).accepted), label + "mismatched_domain_rejected")
    bad = actor.duplicate(true)
    bad.erase("sector_id")
    check(not bool(body.board("crew:astronaut", 0, bad).accepted), label + "missing_coordinate_frame_rejected")
    if dimensions == 2:
        bad = actor.duplicate(true)
        bad.linear_velocity_m_s[2] = 2.0
        check(not bool(body.board("crew:astronaut", 0, bad).accepted), label + "out_of_plane_momentum_rejected")
    body.queue_free()
    await process_frame

func docked_frame_test() -> void:
    var body = SHIP3.new()
    body.configure("utility_shuttle", "crew:docked:offaxis")
    body.model.definition.modules.append({"id": "cargo:offaxis", "kind": "cargo", "mass_kg": 600.0,
        "position_m": Vector3(3, 2, 1), "size_m": Vector3.ONE})
    body.model.mass_properties = MODEL.calculate_mass_properties(body.model.definition.modules)
    body._apply_mass_properties()
    body.model.command.assist = false
    body.collision_layer = 0
    body.collision_mask = 0
    root.add_child(body)
    body.global_position = Vector3(100, 0, 0)
    var anchor := StaticBody3D.new()
    root.add_child(anchor)
    anchor.global_position = body.global_position
    var links = LINKS.new()
    root.add_child(links)
    await ticks()
    check(bool(links.request_dock(body, anchor).accepted), "offaxis_ship_docked")
    var old_axes: Basis = body.principal_to_hull
    check(bool(body.board("crew:passenger", 0).accepted), "docked_offaxis_boarding_accepted")
    check(not old_axes.is_equal_approx(body.principal_to_hull), "crew_changes_offaxis_principal_frame")
    var before: Vector3 = body.global_position
    body.apply_central_impulse(Vector3(3100, 0, 0))
    await ticks(30)
    var drift: float = body.global_position.distance_to(before)
    metrics["docked_mass_frame_change_drift_m"] = drift
    check(drift < 0.1, "recreated_docking_joint_holds_after_principal_frame_change")
    links.release_dock(body)
    body.queue_free()
    anchor.queue_free()
    links.queue_free()
    await process_frame


func unsupported_host_tests(dimensions: int) -> void:
    for rotated in [false, true]:
        var host: Variant = Node3D.new() if dimensions == 3 else Node2D.new()
        root.add_child(host)
        if dimensions == 3:
            host.transform = Transform3D(Basis(Vector3.UP, 0.3), Vector3.ZERO) if rotated else Transform3D(Basis.IDENTITY, Vector3(10, 3, 5))
        else:
            host.rotation = 0.3 if rotated else 0.0
            host.position = Vector2.ZERO if rotated else Vector2(640, 192)
        var body: Variant = SHIP3.new() if dimensions == 3 else SHIP2.new()
        body.configure("utility_shuttle", "crew:unsupported-host")
        body.model.command.assist = false
        body.collision_layer = 0
        body.collision_mask = 0
        host.add_child(body)
        if dimensions == 3:
            body.linear_velocity = Vector3(1, 0.5, -0.2)
            body.angular_velocity = Vector3(0.1, 0.05, 0.03)
        else:
            body.linear_velocity = SHIP2.to_canvas(Vector3(1, 0.5, 0))
            body.angular_velocity = -0.1
        await ticks(2)
        var before_momentum: Dictionary = momentum(body, dimensions)
        var before_state: String = JSON.stringify(body.export_physical_state())
        var values: Dictionary = pose(body, dimensions)
        var actor: Dictionary = actor_record("crew:frame", dimensions, values.position_m, values.velocity_m_s, values.spin_rad_s, values.orientation)
        var result: Dictionary = body.board("crew:frame", 0, actor)
        var suffix: String = str(dimensions) + "d:" + ("rotated" if rotated else "translated")
        check(not bool(result.accepted) and result.reason == "unsupported_boarding_host_transform", suffix + "_host_boarding_explicitly_rejected")
        var after_momentum: Dictionary = momentum(body, dimensions)
        check(absf(body.mass - 2400.0) < 0.001 and body.occupant_id.is_empty() and before_state == JSON.stringify(body.export_physical_state()) and (after_momentum.p as Vector3).distance_to(before_momentum.p) < 0.000001 and (after_momentum.h as Vector3).distance_to(before_momentum.h) < 0.000001, suffix + "_rejection_preserves_native_momentum_and_state")
        host.queue_free()
        await process_frame

func distant_origin_guard_test() -> void:
    for dimensions in [2, 3]:
        for distance_m in [10000.0, 10000000.0]:
            var host: Variant = Node3D.new() if dimensions == 3 else Node2D.new()
            root.add_child(host)
            host.position = Vector3(0.01, 0, 0) if dimensions == 3 else Vector2(0.64, 0)
            var body: Variant = SHIP3.new() if dimensions == 3 else SHIP2.new()
            body.configure("utility_shuttle", "crew:distant-frame")
            body.model.command.assist = false
            body.collision_layer = 0
            body.collision_mask = 0
            body.freeze = true
            host.add_child(body)
            body.position = Vector3(distance_m, 0, 0) if dimensions == 3 else Vector2(distance_m * SHIP2.PPM, 0)
            var result: Dictionary = body.board("crew:fixture", 0)
            check(not bool(result.accepted) and result.reason == "unsupported_boarding_host_transform" and absf(body.mass - 2400.0) < 0.001, str(dimensions) + "d:host_offset_rejected_at_" + str(distance_m) + "_m")
            host.queue_free()
            await process_frame

func crew_geometry_admission_tests(dimensions: int) -> void:
    var body: Variant = SHIP3.new() if dimensions == 3 else SHIP2.new()
    body.configure("utility_shuttle", "crew:geometry:" + str(dimensions))
    body.collision_layer = 0
    body.collision_mask = 0
    body.model.command.assist = false
    root.add_child(body)
    var label: String = str(dimensions) + "d:geometry:"
    var supplied: Dictionary = actor_record("crew:geometry-actor", dimensions, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Quaternion.IDENTITY)
    var baseline: String = JSON.stringify(body.export_physical_state())
    var native_before: Dictionary = native_velocities(body, dimensions)
    var cases: Array = [
        {"status": "compact_geometry_not_represented", "height_m": 1.15, "com_local_m": [0.0, -0.325, 0.0]},
        {"status": "physical_shape_not_settled", "height_m": 1.8, "com_local_m": [0.0, 0.0, 0.0]},
        "standing_settled",
        {"status": "standing_settled", "height_m": 1.8, "com_local_m": [0.0, -0.325, 0.0]},
        {"status": "standing_settled", "height_m": "1.8", "com_local_m": [0.0, 0.0, 0.0]},
        {"status": "standing_settled", "height_m": NAN, "com_local_m": [0.0, 0.0, 0.0]},
        {"status": "standing_settled", "height_m": 1.8, "com_local_m": [0.0, 0.0]},
        {"status": "unknown", "height_m": 1.8, "com_local_m": [0.0, 0.0, 0.0]}]
    for i in range(cases.size()):
        supplied.state["physical_geometry"] = cases[i]
        var receipt: Dictionary = body.board("crew:geometry-actor", 0, supplied)
        check(not bool(receipt.accepted) and receipt.reason in ["crew_geometry_not_represented", "invalid_crew_geometry"], label + "unsupported_rejected:" + str(i))
        check(body.mass == 2400.0 and body.occupant_id.is_empty() and JSON.stringify(body.export_physical_state()) == baseline and native_velocities(body, dimensions) == native_before,
            label + "rejection_is_atomic:" + str(i))
    supplied.state["physical_geometry"] = {"status": "standing_settled", "height_m": 1.8, "com_local_m": [0.0, 0.0, 0.0]}
    check(bool(body.board("crew:geometry-actor", 0, supplied).accepted), label + "standing_metadata_accepted")
    check(body.mass == 2500.0 and body.occupant_id == "crew:geometry-actor", label + "standing_crew_mass_committed")
    check(bool(body.cancel_boarding("crew:geometry-actor", 0).accepted) and body.mass == 2400.0, label + "standing_capture_reversible")
    body.queue_free()
    await process_frame

func _run() -> void:
    await crew_geometry_admission_tests(2)
    await crew_geometry_admission_tests(3)
    await dimension_tests(2)
    await dimension_tests(3)
    await docked_frame_test()
    await unsupported_host_tests(2)
    await unsupported_host_tests(3)
    await distant_origin_guard_test()
    print("ES_PHYSICAL_RESULT " + JSON.stringify({"suite": "spacecraft_crew", "checks": checks, "failures": failures,
        "backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(),
        "metrics": metrics, "retained_failures": retained_failures,
        "evidence_class": "reconstructed_source_runtime_qualification_required"}))
    quit(0 if failures == 0 else 1)
