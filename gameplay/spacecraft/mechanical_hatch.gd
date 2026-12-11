extends Node3D
## Original force-driven sliding hatch with a real constrained rigid panel.
## Call configure after adding this service to a physical domain's scene.
## The actuator reports external work; inventory and station power are not owned here.
var entity_id: String = ""
var generation: int = 0
var panel: RigidBody3D
var joint: Generic6DOFJoint3D
var travel_m: float = 1.8
var speed_m_s: float = 0.8
var max_force_n: float = 1800.0
var target_open: bool = false
var powered: bool = true
var actuator_work_j: float = 0.0
var actuator_heat_j: float = 0.0
var last_force_n: float = 0.0
var fixed_callbacks: int = 0
var _anchor: WeakRef
var _closed_anchor_frame: Transform3D = Transform3D.IDENTITY
var _last_sequence: int = -1
var _configured: bool = false

func configure(anchor: PhysicsBody3D, closed_world_frame: Transform3D, stable_id: String = "hatch:lab",
        distance_m: float = 1.8, panel_mass_kg: float = 80.0) -> bool:
    if _configured or not is_inside_tree() or not is_instance_valid(anchor) or not anchor.is_inside_tree() or stable_id.is_empty():
        return false
    if not is_finite(distance_m) or distance_m <= 0.1 or not is_finite(panel_mass_kg) or panel_mass_kg <= 0.0:
        return false
    if not closed_world_frame.origin.is_finite() or not closed_world_frame.basis.is_equal_approx(closed_world_frame.basis.orthonormalized()) or closed_world_frame.basis.determinant() < 0.99999:
        return false
    entity_id = stable_id
    travel_m = distance_m
    _anchor = weakref(anchor)
    _closed_anchor_frame = anchor.global_transform.affine_inverse() * closed_world_frame
    panel = RigidBody3D.new()
    panel.name = "HatchPanel"
    panel.mass = panel_mass_kg
    panel.gravity_scale = 0.0
    panel.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
    panel.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
    panel.linear_damp = 0.0
    panel.angular_damp = 0.0
    panel.can_sleep = false
    panel.continuous_cd = true
    panel.collision_layer = 8
    panel.collision_mask = 15
    panel.set_meta("es_magnetic", true)
    var size_m := Vector3(1.5, 2.2, 0.18)
    panel.inertia = panel_mass_kg / 12.0 * Vector3(size_m.y * size_m.y + size_m.z * size_m.z,
        size_m.x * size_m.x + size_m.z * size_m.z, size_m.x * size_m.x + size_m.y * size_m.y)
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size_m
    shape.shape = box
    panel.add_child(shape)
    var visual := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size_m
    visual.mesh = mesh
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.24, 0.38, 0.45)
    material.roughness = 0.78
    visual.material_override = material
    panel.add_child(visual)
    add_child(panel)
    panel.global_transform = closed_world_frame
    joint = Generic6DOFJoint3D.new()
    joint.name = "HatchGuide"
    add_child(joint)
    joint.global_transform = closed_world_frame
    for axis in range(3):
        var suffix: String = ["x", "y", "z"][axis]
        joint.call("set_flag_" + suffix, Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
        joint.call("set_flag_" + suffix, Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
        joint.call("set_param_" + suffix, Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
        joint.call("set_param_" + suffix, Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, travel_m if axis == 0 else 0.0)
        joint.call("set_param_" + suffix, Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, 0.0)
        joint.call("set_param_" + suffix, Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, 0.0)
    # Rapier uses frame2 - frame1 for the linear coordinate. Static anchor is A.
    joint.node_a = joint.get_path_to(anchor)
    joint.node_b = joint.get_path_to(panel)
    joint.exclude_nodes_from_collision = true
    _configured = true
    return true

func submit_command(command: Dictionary) -> Dictionary:
    if not _configured or not command.get("generation") is int or int(command.generation) != generation:
        return {"accepted": false, "reason": "stale_generation"}
    if not command.get("sequence") is int or int(command.sequence) <= _last_sequence:
        return {"accepted": false, "reason": "stale_or_duplicate_sequence"}
    if not command.get("open") is bool:
        return {"accepted": false, "reason": "invalid_open_target"}
    target_open = bool(command.open)
    _last_sequence = int(command.sequence)
    return {"accepted": true, "entity_id": entity_id, "generation": generation, "sequence": _last_sequence}

func set_powered(active: bool) -> void:
    powered = active

func closed_frame() -> Transform3D:
    var anchor: Node = _anchor.get_ref() if _anchor != null else null
    return anchor.global_transform * _closed_anchor_frame if is_instance_valid(anchor) else global_transform

func displacement_m() -> float:
    if not is_instance_valid(panel):
        return 0.0
    var frame: Transform3D = closed_frame()
    return (frame.basis.transposed() * (panel.global_position - frame.origin)).x

func _physics_process(delta: float) -> void:
    if not _configured or not is_instance_valid(panel):
        return
    var anchor: Node = _anchor.get_ref()
    if not is_instance_valid(anchor):
        powered = false
        if is_instance_valid(joint):
            joint.queue_free()
        _configured = false
        return
    last_force_n = 0.0
    fixed_callbacks += 1
    if not powered or delta <= 0.0:
        return
    var frame: Transform3D = closed_frame()
    var direction: Vector3 = frame.basis.x
    var anchor_velocity := Vector3.ZERO
    if anchor is RigidBody3D:
        anchor_velocity = anchor.linear_velocity + anchor.angular_velocity.cross(panel.global_position - anchor.global_position - anchor.global_basis * anchor.center_of_mass)
    var speed: float = (panel.linear_velocity - anchor_velocity).dot(direction)
    var target: float = travel_m if target_open else 0.0
    var offset: float = (panel.global_position - frame.origin).dot(direction)
    var desired_speed: float = clampf((target - offset) * 4.0, -speed_m_s, speed_m_s)
    var force: float = clampf((desired_speed - speed) * panel.mass * 12.0, -max_force_n, max_force_n)
    last_force_n = force
    panel.apply_central_force(direction * force)
    if anchor is RigidBody3D:
        anchor.apply_force(-direction * force, panel.global_position - anchor.global_position)
    # The external actuator can supply or dissipate energy; it is not free power.
    var work: float = force * speed * delta
    actuator_work_j += maxf(0.0, work)
    actuator_heat_j += maxf(0.0, -work)

func snapshot() -> Dictionary:
    return {"entity_id": entity_id, "generation": generation, "open_target": target_open,
        "powered": powered, "displacement_m": displacement_m(), "travel_m": travel_m,
        "actuator_work_j": actuator_work_j, "actuator_heat_j": actuator_heat_j,
        "force_n": last_force_n, "fixed_callbacks": fixed_callbacks,
        "physical_constraint": is_instance_valid(joint)}
