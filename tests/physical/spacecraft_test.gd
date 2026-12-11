extends SceneTree
## Pure mass/allocation checks plus actual backend thrust, docking and tow tests.

const DEFINITIONS = preload("res://gameplay/spacecraft/spacecraft_definition.gd")
const MODEL = preload("res://gameplay/spacecraft/spacecraft_model.gd")
const SHIP3 = preload("res://gameplay/spacecraft/spacecraft_body_3d.gd")
const SHIP2 = preload("res://gameplay/spacecraft/spacecraft_body_2d.gd")
const LINKS = preload("res://gameplay/spacecraft/mechanical_links.gd")
var checks: int = 0
var failures: int = 0
var metrics: Dictionary = {}
var retained_failures: Array[String] = []

func _initialize() -> void:
    call_deferred("_run")

func check(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failures += 1
        retained_failures.append(label)
        push_error("SPACECRAFT: " + label)

func close(a: float, b: float, tolerance: float) -> bool:
    return absf(a - b) <= tolerance

func basis_error(a: Basis, b: Basis) -> float:
    return maxf((a.x - b.x).length(), maxf((a.y - b.y).length(), (a.z - b.z).length()))

func command(translation: Vector3, sequence: int = 1, assist: bool = false) -> Dictionary:
    return {"generation": 0, "sequence": sequence, "tick": sequence, "translation": translation, "rotation": Vector3.ZERO, "assist": assist, "brake": false}

func pure_tests() -> void:
    var speeds: Dictionary = {}
    for vessel_id in DEFINITIONS.ids():
        var definition: Dictionary = DEFINITIONS.make(vessel_id)
        check(DEFINITIONS.validate(definition).is_empty(), "definition:" + vessel_id)
        var model = MODEL.new()
        check(model.configure(vessel_id), "configure:" + vessel_id)
        var props: Dictionary = model.mass_properties
        check(float(props.mass_kg) > 0.0 and (props.center_of_mass_m as Vector3).length() < 0.000001, "symmetric_COM:" + vessel_id)
        var inertia: Vector3 = props.principal_inertia_kg_m2
        check(minf(inertia.x, minf(inertia.y, inertia.z)) > 0.0, "positive_inertia:" + vessel_id)
        speeds[str(definition.speed_m_s)] = true
    check(speeds.size() == 5, "five_distinct_flight_envelopes")
    var model = MODEL.new()
    model.configure("utility_shuttle")
    var definition: Dictionary = model.definition
    var dimensions: Vector3 = definition.size_m
    var expected_izz: float = float(model.mass_properties.mass_kg) * (dimensions.x * dimensions.x + dimensions.y * dimensions.y) / 12.0
    check(close((model.mass_properties.tensor_kg_m2 as Basis).z.z, expected_izz, 0.001), "analytic_box_inertia")
    check(not bool(model.submit({"generation": 99, "sequence": 1, "tick": 1}, 0).accepted), "stale_command_rejected")
    check(bool(model.submit(command(Vector3(0.3, 0, 0)), 0).accepted), "fresh_command_accepted")
    check(not bool(model.submit(command(Vector3(0.3, 0, 0)), 0).accepted), "duplicate_command_rejected")
    var initial_energy: float = model.energy_j
    var first: Dictionary = model.step(1.0 / 60.0, Vector3.ZERO, Vector3.ZERO)
    var initial_force: float = first.force_n.length()
    var energy_used: float = float(first.energy_used_j)
    var result: Dictionary = first
    for i in range(240):
        result = model.step(1.0 / 60.0, Vector3.ZERO, Vector3.ZERO)
        energy_used += float(result.energy_used_j)
    var target_force: float = float(model.mass_properties.mass_kg) * float(definition.acceleration_m_s2.x) * 0.3
    check(absf(result.force_n.x - target_force) < target_force * 0.01, "bounded_allocator_translation")
    check(result.torque_nm.length() < 0.5, "balanced_thrust_negligible_torque")
    check(initial_force < result.force_n.length() * 0.2, "spool_response_not_instant")
    check(close(initial_energy - model.energy_j, energy_used, 0.001), "energy_ledger")
    model.energy_j = 1.0
    result = model.step(0.1, Vector3.ZERO, Vector3.ZERO)
    check(close(model.energy_j, 0.0, 0.000001) and close(result.energy_used_j, 1.0, 0.000001), "finite_energy_depletion")
    result = model.step(0.1, Vector3.ZERO, Vector3.ZERO)
    check(result.force_n.length() < 0.000001, "empty_energy_no_thrust")
    var damaged = MODEL.new()
    damaged.configure("utility_shuttle")
    for nozzle in damaged.definition.thrusters:
        if nozzle.direction.x < -0.5:
            damaged.set_thruster_enabled(nozzle.id, false)
    damaged.submit(command(Vector3(-1, 0, 0)), 0)
    for i in range(120):
        result = damaged.step(1.0 / 60.0, Vector3.ZERO, Vector3.ZERO)
    check(absf(result.force_n.x) < 0.001, "disabled_nozzles_cannot_invent_reverse_thrust")
    var modules: Array = definition.modules.duplicate(true)
    modules.append({"id": "cargo", "mass_kg": 600.0, "position_m": Vector3(3, 2, 1), "size_m": Vector3(1, 1, 1)})
    var asymmetric: Dictionary = MODEL.calculate_mass_properties(modules)
    check((asymmetric.center_of_mass_m as Vector3).distance_to(Vector3(0.6, 0.4, 0.2)) < 0.000001, "asymmetric_mass_COM")
    var axes: Basis = asymmetric.principal_to_hull
    var diagonal := Basis.from_scale(asymmetric.principal_inertia_kg_m2)
    var tensor: Basis = asymmetric.tensor_kg_m2
    var tensor_scale: float = maxf(tensor.x.length(), maxf(tensor.y.length(), tensor.z.length()))
    var relative_tensor_error: float = basis_error(axes * diagonal * axes.transposed(), tensor) / tensor_scale
    # Basis uses float32 in official single-precision builds. The retained
    # absolute 0.001 bound failed at 0.00123436 on a ~13665 kg*m^2 tensor.
    # Eight machine epsilons bounds the composed rotations dimensionlessly.
    check(relative_tensor_error <= 8.0 * 1.1920928955078125e-7, "full_tensor_principal_reconstruction")
    metrics["principal_tensor_relative_error"] = relative_tensor_error
    for mass_scale in [0.01, 1.0, 100.0]:
        var scaled: Array = modules.duplicate(true)
        for item in scaled:
            item.mass_kg *= mass_scale
        var scaled_properties: Dictionary = MODEL.calculate_mass_properties(scaled)
        var scaled_axes: Basis = scaled_properties.principal_to_hull
        var scaled_tensor: Basis = scaled_properties.tensor_kg_m2
        var scale_norm: float = maxf(scaled_tensor.x.length(), maxf(scaled_tensor.y.length(), scaled_tensor.z.length()))
        var scaled_error: float = basis_error(scaled_axes * Basis.from_scale(scaled_properties.principal_inertia_kg_m2) * scaled_axes.transposed(), scaled_tensor) / scale_norm
        check(scaled_error <= 8.0 * 1.1920928955078125e-7, "principal_relative_error_mass_scale:" + str(mass_scale))
    check(absf(axes.determinant() - 1.0) < 0.000001, "principal_frame_right_handed")
    metrics["box_inertia_kg_m2"] = expected_izz
    metrics["mass_kg_with_cargo"] = asymmetric.mass_kg
    metrics["principal_tensor_error"] = basis_error(axes * diagonal * axes.transposed(), asymmetric.tensor_kg_m2)

func make_test_body(position_m: Vector3, body_mass: float = 100.0) -> RigidBody3D:
    var body := RigidBody3D.new()
    body.mass = body_mass
    body.gravity_scale = 0.0
    body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
    body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
    body.linear_damp = 0.0
    body.angular_damp = 0.0
    body.can_sleep = false
    body.collision_layer = 8
    body.collision_mask = 0
    var collider := CollisionShape3D.new()
    var sphere := SphereShape3D.new()
    sphere.radius = 0.25
    collider.shape = sphere
    body.add_child(collider)
    root.add_child(body)
    body.global_position = position_m
    return body

func ticks(count: int) -> void:
    for i in range(count):
        await physics_frame
        await process_frame

func runtime_tests() -> void:
    var ship3 = SHIP3.new()
    check(ship3.configure("utility_shuttle", "test:ship3"), "3d_body_configured")
    root.add_child(ship3)
    ship3.global_position = Vector3(100, 0, 0)
    var ship2 = SHIP2.new()
    check(ship2.configure("utility_shuttle", "test:ship2"), "2d_body_configured")
    root.add_child(ship2)
    ship2.global_position = Vector2(-12000, 0)
    ship3.submit_command(command(Vector3(0.4, 0, 0)))
    ship2.submit_command(command(Vector3(0.4, 0, 0)))
    var physics_costs: Array[int] = []
    var seen_callbacks: int = -1
    var starting_tick: int = Engine.get_physics_frames()
    for i in range(120):
        await physics_frame
        await process_frame
        if ship3.control_sample_count != seen_callbacks:
            physics_costs.append(ship3.last_control_cost_us)
            seen_callbacks = ship3.control_sample_count
    # Actual callback integrals include catch-up steps that occur before the
    # process-frame await resumes. A force may be pending for one solver phase.
    var expected3: Vector3 = ship3.cumulative_control_impulse_n_s / ship3.mass
    var expected2: Vector3 = ship2.cumulative_control_impulse_n_s / ship2.mass
    var observed3: Vector3 = ship3.linear_velocity
    var observed2: Vector3 = ship2.snapshot().linear_velocity_m_s
    var pending_phase_bound3: float = (ship3.model.last_result.force_n as Vector3).length() / ship3.mass / float(Engine.physics_ticks_per_second)
    var pending_phase_bound2: float = (ship2.model.last_result.force_n as Vector3).length() / ship2.mass / float(Engine.physics_ticks_per_second)
    check(observed3.distance_to(expected3) < 0.08, "3d_real_force_integral")
    check(observed2.distance_to(expected2) < 0.08, "2d_real_force_integral_SI")
    check(observed3.distance_to(expected3) <= pending_phase_bound3 + 0.005, "3d_integral_within_one_pending_solver_phase")
    check(observed2.distance_to(expected2) <= pending_phase_bound2 + 0.005, "2d_integral_within_one_pending_solver_phase")
    check(observed3.distance_to(observed2) < 0.1, "2d_3d_thrust_unit_equivalence")
    metrics["3d_velocity_m_s"] = [observed3.x, observed3.y, observed3.z]
    metrics["3d_force_integral_error_m_s"] = observed3.distance_to(expected3)
    metrics["2d_force_integral_error_m_s"] = observed2.distance_to(expected2)
    metrics["pending_solver_phase_bound_3d_m_s"] = pending_phase_bound3
    metrics["pending_solver_phase_bound_2d_m_s"] = pending_phase_bound2
    metrics["actual_engine_ticks"] = Engine.get_physics_frames() - starting_tick
    metrics["actual_control_callbacks_3d"] = ship3.control_sample_count
    metrics["actual_control_callbacks_2d"] = ship2.control_sample_count
    metrics["actual_control_elapsed_s"] = ship3.control_elapsed_s
    physics_costs.sort()
    metrics["sampled_control_callback_count"] = physics_costs.size()
    metrics["sampled_control_callback_p50_us"] = physics_costs[int((physics_costs.size() - 1) * 0.5)]
    metrics["sampled_control_callback_p95_us"] = physics_costs[int((physics_costs.size() - 1) * 0.95)]
    metrics["sampled_control_callback_p99_us"] = physics_costs[int((physics_costs.size() - 1) * 0.99)]
    metrics["timing_scope"] = "Actual sampled spacecraft _physics_process callback wall cost; shared hosted executor, excludes unsampled catch-up callbacks and native solver. Not gameplay frame pacing or hardware acceptance."
    check(bool(ship3.board("test:astronaut", 0).accepted), "boarding")
    check(not bool(ship3.board("test:second", 0).accepted), "exclusive_occupancy")
    check(not bool(ship3.disembark("test:second", 0).accepted), "wrong_actor_cannot_disembark")
    check(bool(ship3.disembark("test:astronaut", 0).accepted), "disembark_velocity_receipt")
    ship3.model.stop()
    ship2.model.stop()
    ship3.queue_free()
    ship2.queue_free()
    await process_frame
    var links = LINKS.new()
    root.add_child(links)
    var tug: RigidBody3D = make_test_body(Vector3(0, 0, 60))
    var cargo: RigidBody3D = make_test_body(Vector3(6, 0, 60))
    var tow: Dictionary = links.attach_tow(tug, cargo, Vector3.ZERO, Vector3.ZERO, 4.0,
        {"stiffness_n_m": 200.0, "damping_n_s_m": 50.0, "break_force_n": 5000.0})
    check(bool(tow.accepted), "tow_attach")
    await ticks(60)
    var total_momentum: Vector3 = tug.linear_velocity * tug.mass + cargo.linear_velocity * cargo.mass
    check(total_momentum.length() < 0.02, "tow_equal_opposite_momentum")
    check(tug.global_position.distance_to(cargo.global_position) < 5.5, "tow_pulls_real_bodies")
    check(bool(links.release_tow(tow.tow_id).accepted), "tow_release")
    metrics["tow_momentum_error_kg_m_s"] = total_momentum.length()
    tug.queue_free()
    cargo.queue_free()
    await process_frame
    var dock_ship = SHIP3.new()
    dock_ship.configure("utility_shuttle", "test:docking")
    dock_ship.model.command.assist = false
    root.add_child(dock_ship)
    dock_ship.global_position = Vector3(0, 0, 100)
    var anchor := StaticBody3D.new()
    root.add_child(anchor)
    anchor.global_position = dock_ship.global_position
    await ticks(2)
    dock_ship.linear_velocity = Vector3(3, 0, 0)
    check(not bool(links.request_dock(dock_ship, anchor).accepted), "fast_docking_rejected")
    dock_ship.linear_velocity = Vector3.ZERO
    await ticks(2)
    var dock: Dictionary = links.request_dock(dock_ship, anchor)
    check(bool(dock.accepted), "physical_docking_joint")
    check(not dock_ship.can_transfer_domain("2d"), "docking_blocks_transfer")
    var dock_origin: Vector3 = dock_ship.global_position
    dock_ship.apply_central_impulse(Vector3(2400, 0, 0))
    await ticks(60)
    var drift: float = dock_ship.global_position.distance_to(dock_origin)
    check(drift < 0.25, "fixed_joint_holds_impulse")
    metrics["dock_drift_m"] = drift
    check(bool(links.release_dock(dock_ship).accepted), "dock_reversible")
    await ticks(2)
    dock_ship.apply_central_impulse(Vector3(2400, 0, 0))
    var released_position: Vector3 = dock_ship.global_position
    await ticks(30)
    check(dock_ship.global_position.distance_to(released_position) > 0.25, "released_ship_moves")
    dock_ship.linear_velocity = Vector3(2, 0, 0)
    dock_ship.angular_velocity = Vector3.ZERO
    dock_ship.model.command.assist = false
    var old_mass: float = dock_ship.mass
    var construction: Dictionary = {"approved": true, "transaction_id": "test:attach", "entity_id": dock_ship.entity_id,
        "expected_generation": 0, "operation": "attach_module",
        "module": {"id": "salvage", "kind": "cargo", "mass_kg": 600.0, "position_m": Vector3(3, 2, 1), "size_m": Vector3.ONE},
        "incoming_linear_velocity_m_s": Vector3(2, 0, 0), "incoming_angular_velocity_rad_s": Vector3.ZERO}
    check(bool(dock_ship.queue_construction(construction).accepted), "approved_assembly_staged")
    check(not bool(dock_ship.queue_construction(construction).accepted), "duplicate_assembly_rejected")
    await ticks(3)
    check(close(dock_ship.mass, old_mass + 600.0, 0.0001), "real_assembly_mass_update")
    check(dock_ship.linear_velocity.distance_to(Vector3(2, 0, 0)) < 0.02, "assembly_linear_momentum_preserved")
    check(dock_ship.angular_velocity.length() < 0.02, "comoving_cargo_no_spurious_spin")
    check(not dock_ship.can_transfer_domain("2d"), "off_axis_principal_transfer_explicitly_rejected")
    var props: Dictionary = dock_ship.model.mass_properties
    var reconstructed: Basis = dock_ship.principal_to_hull * Basis.from_scale(dock_ship.inertia) * dock_ship.principal_to_hull.transposed()
    check(basis_error(reconstructed, props.tensor_kg_m2) < 0.01, "actual_body_full_tensor")
    dock_ship.queue_free()
    anchor.queue_free()
    links.queue_free()
    await process_frame

func port_velocity_tests() -> void:
    var links = LINKS.new()
    root.add_child(links)
    var ship3: RigidBody3D = make_test_body(Vector3(0, 0, 200))
    var anchor3: RigidBody3D = make_test_body(Vector3(4, 0, 200))
    ship3.linear_velocity = Vector3.ZERO
    anchor3.linear_velocity = Vector3.ZERO
    ship3.angular_velocity = Vector3(0, 1, 0)
    anchor3.angular_velocity = Vector3(0, 0.5, 0)
    var options3: Dictionary = {"ship_port_m": Vector3(0, 0, 2), "anchor_port_m": Vector3(0, 0, -1)}
    var guide3: Dictionary = links.guidance(ship3, anchor3, options3)
    # Port speeds are +2X and -0.5X; delta is (4,0,-3), giving closing speed2.
    check(close(float(guide3.relative_speed_m_s), 2.5, 0.00001), "guidance_uses_rotating_3d_port_speeds")
    check(close(float(guide3.closing_speed_m_s), 2.0, 0.00001), "guidance_closing_speed_uses_port_geometry")
    check(close(float(guide3.distance_m), 5.0, 0.00001), "guidance_distance_uses_authored_ports")
    metrics["rotating_3d_port_relative_speed_m_s"] = guide3.relative_speed_m_s
    ship3.queue_free()
    anchor3.queue_free()
    var ship2 := RigidBody2D.new()
    var anchor2 := RigidBody2D.new()
    for body in [ship2, anchor2]:
        body.gravity_scale = 0.0
        body.collision_layer = 0
        body.collision_mask = 0
        body.center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
        root.add_child(body)
    ship2.global_position = Vector2(0, -12800)
    anchor2.global_position = Vector2(256, -12800)
    ship2.center_of_mass = Vector2(64, 0)
    anchor2.center_of_mass = Vector2(0, 64)
    ship2.angular_velocity = -1.0
    anchor2.angular_velocity = -0.5
    var options2: Dictionary = {"ship_port_m": Vector3(2, 0, 0), "anchor_port_m": Vector3.ZERO}
    var guide2: Dictionary = links.guidance(ship2, anchor2, options2)
    # Canonical port speeds (0,1) and(-.5,0), measured from custom COMs.
    check(close(float(guide2.relative_speed_m_s), sqrt(1.25), 0.00001), "guidance_2d_port_velocity_uses_custom_com")
    check(close(float(guide2.closing_speed_m_s), 0.5, 0.00001), "guidance_2d_canvas_angular_sign_and_units")
    metrics["rotating_2d_port_relative_speed_m_s"] = guide2.relative_speed_m_s
    ship2.queue_free()
    anchor2.queue_free()
    links.queue_free()
    await process_frame

func _run() -> void:
    pure_tests()
    await port_velocity_tests()
    await runtime_tests()
    var result: Dictionary = {"suite": "spacecraft", "checks": checks, "failures": failures,
        "backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(),
        "metrics": metrics, "retained_failures": retained_failures, "evidence_class": "headless_functional_not_hardware_performance"}
    print("ES_PHYSICAL_RESULT " + JSON.stringify(result))
    quit(0 if failures == 0 else 1)
