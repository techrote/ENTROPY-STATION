extends SceneTree
## Actual constrained panel motion, power removal, obstruction and lifecycle.
const HATCH = preload("res://gameplay/spacecraft/mechanical_hatch.gd")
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
        push_error("SPACECRAFT_HATCH: " + label)

func ticks(count: int) -> void:
    for i in range(count):
        await physics_frame
        await process_frame

func wait_near(hatch, target: float, max_seconds: float = 5.0) -> bool:
    var start: int = Engine.get_physics_frames()
    while Engine.get_physics_frames() - start < int(max_seconds * Engine.physics_ticks_per_second):
        await physics_frame
        await process_frame
        if absf(hatch.displacement_m() - target) < 0.035 and hatch.panel.linear_velocity.length() < 0.08:
            return true
    return false

func _run() -> void:
    var anchor := StaticBody3D.new()
    root.add_child(anchor)
    var hatch = HATCH.new()
    root.add_child(hatch)
    check(hatch.configure(anchor, Transform3D.IDENTITY, "hatch:test", 1.8), "hatch_configured")
    check(hatch.panel is RigidBody3D and hatch.joint is Generic6DOFJoint3D, "real_panel_and_constraint")
    check(not bool(hatch.submit_command({"generation": 3, "sequence": 1, "open": true}).accepted), "stale_hatch_command")
    check(bool(hatch.submit_command({"generation": 0, "sequence": 1, "open": true}).accepted), "open_command")
    check(not bool(hatch.submit_command({"generation": 0, "sequence": 1, "open": true}).accepted), "duplicate_hatch_command")
    var opened: bool = await wait_near(hatch, 1.8)
    check(opened, "actual_panel_opens_along_positive_guide")
    metrics["open_displacement_m"] = hatch.displacement_m()
    check(absf(hatch.panel.global_position.y) < 0.01 and absf(hatch.panel.global_position.z) < 0.01 and hatch.panel.global_basis.get_rotation_quaternion().angle_to(Quaternion.IDENTITY) < 0.01, "guide_restrains_other_five_axes")
    check(hatch.actuator_work_j > 1.0, "actuator_work_is_measured")
    hatch.set_powered(false)
    var old_work: float = hatch.actuator_work_j
    hatch.submit_command({"generation": 0, "sequence": 2, "open": false})
    await ticks(20)
    check(hatch.last_force_n == 0.0 and hatch.actuator_work_j == old_work, "unpowered_actuator_does_no_work")
    hatch.set_powered(true)
    check(await wait_near(hatch, 0.0), "actual_panel_closes_reversibly")

    # A narrow external obstruction sits 0.6 m along the travel. With a 1.5 m
    # panel, its front face meets the panel at a positive but incomplete opening.
    var obstruction := StaticBody3D.new()
    var collider := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(0.2, 1.0, 0.5)
    collider.shape = box
    obstruction.add_child(collider)
    root.add_child(obstruction)
    obstruction.global_position = Vector3(1.45, 0, 0)
    hatch.submit_command({"generation": 0, "sequence": 3, "open": true})
    await ticks(120)
    var blocked: float = hatch.displacement_m()
    metrics["obstructed_displacement_m"] = blocked
    check(blocked > 0.1 and blocked < 0.75, "physical_obstruction_stops_panel")
    check(absf(hatch.last_force_n) <= hatch.max_force_n and hatch.panel.global_position.is_finite(), "obstruction_does_not_teleport_or_exceed_actuator_force")
    obstruction.queue_free()
    await process_frame
    check(await wait_near(hatch, 1.8), "panel_resumes_after_obstruction_removed")
    anchor.queue_free()
    await ticks(2)
    check(not hatch.powered and not hatch._configured, "anchor_lifecycle_disables_actuation")
    hatch.queue_free()
    await process_frame
    print("ES_PHYSICAL_RESULT " + JSON.stringify({"suite": "spacecraft_hatch", "checks": checks, "failures": failures,
        "backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(),
        "metrics": metrics, "retained_failures": retained_failures,
        "evidence_class": "reconstructed_source_runtime_qualification_required"}))
    quit(0 if failures == 0 else 1)
