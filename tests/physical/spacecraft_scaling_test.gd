extends SceneTree
## Exact numerical cache equivalence and hosted active-body callback scaling.
## This is CPU functional evidence; no owner hardware or graphics acceptance.

const MODEL = preload("res://gameplay/spacecraft/spacecraft_model.gd")
const REFERENCE = preload("res://tests/physical/fixtures/spacecraft_uncached_model.gd")
const SHIP3 = preload("res://gameplay/spacecraft/spacecraft_body_3d.gd")
const SHIP2 = preload("res://gameplay/spacecraft/spacecraft_body_2d.gd")
var checks: int = 0
var failures: int = 0
var retained_failures: Array[String] = []
var metrics: Dictionary = {"exact_step_comparisons": 0, "exact_allocation_comparisons": 0}

class CallbackSampler extends Node:
    var bodies: Array = []
    var previous_counts: Array[int] = []
    var total_cost_us: Array[float] = []
    var body_cost_us: Array[float] = []
    var tick_interval_us: Array[float] = []
    var observed_ticks: int = 0
    var discontinuities: int = 0
    var previous_time_us: int = 0
    var done: bool = false
    var warmup_ticks: int = 16
    var sample_ticks: int = 120

    func _physics_process(_delta: float) -> void:
        if done:
            return
        var now_us: int = Time.get_ticks_usec()
        var total: float = 0.0
        for i in range(bodies.size()):
            var body: Variant = bodies[i]
            var count: int = body.control_sample_count
            if count != previous_counts[i] + 1:
                discontinuities += 1
            previous_counts[i] = count
            total += float(body.last_control_cost_us)
            if observed_ticks >= warmup_ticks:
                body_cost_us.append(float(body.last_control_cost_us))
        if observed_ticks >= warmup_ticks:
            total_cost_us.append(total)
            tick_interval_us.append(float(now_us - previous_time_us))
        previous_time_us = now_us
        observed_ticks += 1
        if total_cost_us.size() >= sample_ticks:
            done = true
            set_physics_process(false)

func _initialize() -> void:
    phase("initialize")
    call_deferred("_run")

func phase(label: String) -> void:
    print("ES_SCALING_PHASE " + JSON.stringify({"phase": label, "checks": checks,
        "failures": failures, "physics_tick": Engine.get_physics_frames(),
        "monotonic_ms": Time.get_ticks_msec()}))

func check(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failures += 1
        retained_failures.append(label)
        push_error("SPACECRAFT_SCALING: " + label)

func equal_allocations(cached: Variant, reference: Variant, dimensions: int) -> bool:
    var equal: bool = true
    for sample in range(12):
        var force := Vector3(float(sample - 6) * 1501.0, float(sample % 4 - 2) * 409.0, float(sample % 3 - 1) * 2401.0)
        var torque := Vector3(float(sample % 5 - 2) * 601.0, float(sample - 6) * 313.0, float(sample % 4 - 2) * 809.0)
        var optimized: PackedFloat64Array = cached.allocate(force, torque, dimensions)
        var old: PackedFloat64Array = reference.allocate(force, torque, dimensions)
        equal = equal and optimized == old
        metrics.exact_allocation_comparisons += 1
    return equal

func equal_steps(cached: Variant, reference: Variant, dimensions: int, count: int = 24) -> bool:
    var equal: bool = true
    for sample in range(count):
        var sequence: int = int(cached.last_sequence) + 1
        var input: Dictionary = {"generation": 0, "sequence": sequence, "tick": sequence,
            "translation": Vector3(sin(float(sample) * 0.7), cos(float(sample) * 0.3) * 0.4, -0.6),
            "rotation": Vector3(0.2, -0.3, sin(float(sample) * 0.2) * 0.25),
            "assist": sample % 3 != 0, "brake": sample % 7 == 0}
        var optimized_admission: Dictionary = cached.submit(input, 0)
        var reference_admission: Dictionary = reference.submit(input, 0)
        equal = equal and bool(optimized_admission.accepted) and bool(reference_admission.accepted)
        var velocity := Vector3(float(sample) * 0.05, -0.3, 0.2)
        var spin := Vector3(0.02, -0.07, 0.1)
        var delta: float = [1.0 / 30.0, 1.0 / 60.0, 1.0 / 120.0][sample % 3]
        var optimized: Dictionary = cached.step(delta, velocity, spin, dimensions)
        var old: Dictionary = reference.step(delta, velocity, spin, dimensions)
        equal = equal and optimized == old and cached.throttles == reference.throttles and cached.energy_j == reference.energy_j
        metrics.exact_step_comparisons += 1
    return equal

func cache_equivalence() -> void:
    for vessel_id in MODEL.DEFINITIONS.ids():
        for dimensions in [2, 3]:
            var cached = MODEL.new()
            var reference = REFERENCE.new()
            check(cached.configure(vessel_id) and reference.configure(vessel_id), "paired_configure:" + vessel_id + ":" + str(dimensions))
            check(equal_allocations(cached, reference, dimensions) and equal_steps(cached, reference, dimensions), "exact_force_torque_spool_energy:" + vessel_id + ":" + str(dimensions))
            check(cached.allocation_cache_rebuild_count == 1, "unchanged_layout_reused:" + vessel_id + ":" + str(dimensions))
            var thruster_id: String = cached.definition.thrusters[0].id
            cached.set_thruster_enabled(thruster_id, false)
            reference.set_thruster_enabled(thruster_id, false)
            check(equal_allocations(cached, reference, dimensions) and equal_steps(cached, reference, dimensions, 6), "damage_preserves_exact_result:" + vessel_id + ":" + str(dimensions))
            check(cached.allocation_cache_rebuild_count == 2, "damage_invalidates_layout:" + vessel_id + ":" + str(dimensions))
            cached.energy_j = 1.0
            reference.energy_j = 1.0
            check(equal_steps(cached, reference, dimensions, 3) and cached.energy_j == 0.0, "energy_limit_remains_live:" + vessel_id + ":" + str(dimensions))
    for dimensions in [2, 3]:
        var cached = MODEL.new()
        var reference = REFERENCE.new()
        cached.configure("utility_shuttle")
        reference.configure("utility_shuttle")
        check(equal_allocations(cached, reference, dimensions), "layout_mutation_baseline:" + str(dimensions))
        for mutation in ["cargo_com", "crew_com", "remove_payload", "nozzle_position", "nozzle_direction", "nozzle_force", "nozzle_enabled", "hull_size", "nozzle_order"]:
            var previous_builds: int = cached.allocation_cache_rebuild_count
            for candidate in [cached, reference]:
                match mutation:
                    "cargo_com":
                        candidate.definition.modules.append({"id": "cache:cargo", "kind": "cargo", "mass_kg": 220.0, "position_m": Vector3(2, 1, 0.5), "size_m": Vector3(0.8, 0.6, 0.4)})
                        candidate.mass_properties = MODEL.calculate_mass_properties(candidate.definition.modules)
                    "crew_com":
                        candidate.definition.modules.append({"id": "crew:cache", "kind": "crew", "mass_kg": 100.0, "position_m": Vector3(0, 0.4, -0.8), "size_m": Vector3(0.6, 1.8, 0.5)})
                        candidate.mass_properties = MODEL.calculate_mass_properties(candidate.definition.modules)
                    "remove_payload":
                        candidate.definition.modules.resize(1)
                        candidate.mass_properties = MODEL.calculate_mass_properties(candidate.definition.modules)
                    "nozzle_position":
                        candidate.definition.thrusters[1].position_m += Vector3(0.3, -0.2, 0.1)
                    "nozzle_direction":
                        candidate.definition.thrusters[1].direction = Vector3(0.8, 0.6, 0.0)
                    "nozzle_force":
                        candidate.definition.thrusters[1].max_force_n *= 0.63
                    "nozzle_enabled":
                        candidate.definition.thrusters[1].enabled = false
                    "hull_size":
                        candidate.definition.size_m *= 1.1
                    "nozzle_order":
                        candidate.definition.thrusters.reverse()
            check(equal_allocations(cached, reference, dimensions) and equal_steps(cached, reference, dimensions, 4), "exact_after:" + mutation + ":" + str(dimensions))
            check(cached.allocation_cache_rebuild_count == previous_builds + 1, "invalidate_after:" + mutation + ":" + str(dimensions))
        var live_builds: int = cached.allocation_cache_rebuild_count
        for candidate in [cached, reference]:
            candidate.definition.thrusters[0].response_s *= 1.7
            candidate.definition.thrusters[0].power_w_per_n *= 1.3
        check(equal_steps(cached, reference, dimensions, 6) and cached.allocation_cache_rebuild_count == live_builds, "response_and_power_live_without_geometric_rebuild:" + str(dimensions))
        var other_dimensions: int = 3 if dimensions == 2 else 2
        check(equal_allocations(cached, reference, other_dimensions) and cached.allocation_cache_rebuild_count == live_builds + 1, "separate_dimensional_layout:" + str(dimensions))
        check(equal_allocations(cached, reference, dimensions) and cached.allocation_cache_rebuild_count == live_builds + 1, "return_to_cached_dimension:" + str(dimensions))
        cached.configure("salvage_tug")
        reference.configure("salvage_tug")
        check(cached.allocation_cache_rebuild_count == 0 and equal_allocations(cached, reference, dimensions) and cached.allocation_cache_rebuild_count == 1, "reconfigure_clears_layout:" + str(dimensions))

func statistics(values: Array[float]) -> Dictionary:
    if values.is_empty():
        return {"samples": 0}
    var ordered: Array[float] = values.duplicate()
    ordered.sort()
    var total: float = 0.0
    for value in ordered:
        total += value
    return {"samples": ordered.size(), "mean": total / float(ordered.size()),
        "p50": ordered[int(floor(float(ordered.size() - 1) * 0.50))],
        "p95": ordered[int(floor(float(ordered.size() - 1) * 0.95))],
        "p99": ordered[int(floor(float(ordered.size() - 1) * 0.99))],
        "max": ordered[-1]}

func active_cohort(dimensions: int, count: int, use_cache: bool) -> Dictionary:
    phase("cohort_begin:" + str(dimensions) + ":" + str(count) + ":" + str(use_cache))
    var sampler := CallbackSampler.new()
    var ids: Array[String] = MODEL.DEFINITIONS.ids()
    for i in range(count):
        var body: Variant = SHIP3.new() if dimensions == 3 else SHIP2.new()
        if not use_cache:
            body.model = REFERENCE.new()
        var vessel_id: String = "utility_shuttle" if count == 1 else ids[i % ids.size()]
        body.configure(vessel_id, "scaling:" + str(dimensions) + ":" + str(i))
        body.collision_layer = 0
        body.collision_mask = 0
        root.add_child(body)
        if dimensions == 3:
            body.global_position = Vector3(float(i) * 100.0, 0, 500.0)
        else:
            body.global_position = Vector2(float(i) * 6400.0, -32000.0)
        body.submit_command({"generation": 0, "sequence": 0, "tick": 0,
            "translation": Vector3(0.2, 0.1, -0.3), "rotation": Vector3(0.1, -0.2, 0.15),
            "assist": true, "brake": false})
        sampler.bodies.append(body)
        sampler.previous_counts.append(body.control_sample_count)
    sampler.process_physics_priority = 100
    var started_us: int = Time.get_ticks_usec()
    root.add_child(sampler)
    while not sampler.done and Time.get_ticks_usec() - started_us < 30000000:
        await process_frame
    var row: Dictionary = {"dimensions": dimensions, "active_bodies": count, "cached": use_cache,
        "warmup_ticks": sampler.warmup_ticks, "observed_ticks": sampler.observed_ticks,
        "callback_discontinuities": sampler.discontinuities, "physics_ticks_per_second": Engine.physics_ticks_per_second,
        "aggregate_control_callback_us": statistics(sampler.total_cost_us),
        "individual_control_callback_us": statistics(sampler.body_cost_us),
        "host_tick_interval_us": statistics(sampler.tick_interval_us),
        "elapsed_wall_s": float(Time.get_ticks_usec() - started_us) / 1000000.0,
        "collision_pairs": 0, "catalogue": "utility at1; repeated five-vessel mix at8/32"}
    var finite_state: bool = true
    for body in sampler.bodies:
        if dimensions == 3:
            finite_state = finite_state and body.linear_velocity.is_finite() and body.angular_velocity.is_finite()
        else:
            finite_state = finite_state and body.linear_velocity.is_finite() and is_finite(float(body.angular_velocity))
        body.queue_free()
    check(sampler.done and sampler.total_cost_us.size() == 120 and sampler.discontinuities == 0, "every_fixed_callback_sampled:" + str(dimensions) + ":" + str(count) + ":" + str(use_cache))
    check(finite_state, "active_body_state_finite:" + str(dimensions) + ":" + str(count) + ":" + str(use_cache))
    sampler.queue_free()
    await process_frame
    phase("cohort_complete:" + str(dimensions) + ":" + str(count) + ":" + str(use_cache))
    return row

func _run() -> void:
    phase("numerical_equivalence_begin")
    cache_equivalence()
    phase("numerical_equivalence_complete")
    var rows: Array[Dictionary] = []
    for dimensions in [2, 3]:
        for count in [1, 8, 32]:
            # Alternate order to make warm-host ordering visible instead of
            # always assigning the second, warmer run to the optimized path.
            for use_cache in ([false, true] if count == 8 else [true, false]):
                rows.append(await active_cohort(dimensions, count, use_cache))
    metrics["active_body_scaling"] = rows
    metrics["equivalence_requirement"] = "exact Variant/PackedFloat64Array equality; no numerical tolerance"
    metrics["sample_scope"] = "actual callback sums and wall tick intervals; no renderer or owner hardware acceptance"
    print("ES_PHYSICAL_RESULT " + JSON.stringify({"suite": "spacecraft_scaling", "checks": checks, "failures": failures,
        "backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(),
        "metrics": metrics, "retained_failures": retained_failures,
        "evidence_class": "hosted_headless_callback_cost_and_functional_equivalence"}))
    quit(0 if failures == 0 else 1)
