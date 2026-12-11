extends RigidBody3D
## Solver-owned 3D spacecraft. The body axes follow principal inertia axes;
## public transforms and all authored modules remain in the original hull frame.

const MODEL = preload("res://gameplay/spacecraft/spacecraft_model.gd")
const CREW = preload("res://gameplay/spacecraft/crew_payload.gd")
const STATE_CODEC = preload("res://gameplay/spacecraft/spacecraft_state_codec.gd")
signal mass_frame_changed
var model = MODEL.new()
var entity_id: String = ""
var sector_id: String = "physical:exterior"
var generation: int = 0
var occupant_id: String = ""
var crew_payload: Dictionary = {}
var occupancy_receipts: Array[Dictionary] = []
var _boarding_rollback: Dictionary = {}
var _disembark_rollback: Dictionary = {}
var docked: bool = false
var authoritative: bool = true
var principal_to_hull: Basis = Basis.IDENTITY
var construction_receipts: Array[Dictionary] = []
var _applied_transactions: Dictionary = {}
var _pending_construction: Array[Dictionary] = []
var _configured: bool = false
var last_control_cost_us: int = 0
var control_sample_count: int = 0
var cumulative_control_impulse_n_s: Vector3 = Vector3.ZERO
var cumulative_control_angular_impulse_nm_s: Vector3 = Vector3.ZERO
var control_elapsed_s: float = 0.0

func configure(vessel_id: String, stable_id: String, entity_generation: int = 0) -> bool:
    if stable_id.is_empty() or not model.configure(vessel_id):
        return false
    entity_id = stable_id
    generation = entity_generation
    gravity_scale = 0.0
    linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
    angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
    linear_damp = 0.0
    angular_damp = 0.0
    continuous_cd = true
    contact_monitor = true
    max_contacts_reported = 12
    collision_layer = int(model.definition.collision_layer)
    collision_mask = int(model.definition.collision_mask)
    can_sleep = false
    _configured = true
    _apply_mass_properties()
    return true

func _ready() -> void:
    if not _configured:
        configure("utility_shuttle", "ship:" + str(get_instance_id()))
    _publish_native_mass_properties()

func hull_basis() -> Basis:
    return global_basis * principal_to_hull.transposed()

func hull_transform() -> Transform3D:
    return Transform3D(hull_basis(), global_position)

func hull_point_to_world(point_m: Vector3) -> Vector3:
    return global_position + hull_basis() * point_m

func velocity_at_hull_point(point_m: Vector3) -> Vector3:
    var offset: Vector3 = hull_basis() * (point_m - model.mass_properties.center_of_mass_m)
    return linear_velocity + angular_velocity.cross(offset)

func _apply_mass_properties() -> void:
    var previous_principal_axes: Basis = principal_to_hull
    var previous_hull_basis: Basis = basis * principal_to_hull.transposed()
    var props: Dictionary = model.mass_properties
    principal_to_hull = props.principal_to_hull
    basis = previous_hull_basis * principal_to_hull
    mass = float(props.mass_kg)
    center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
    center_of_mass = principal_to_hull.transposed() * (props.center_of_mass_m as Vector3)
    inertia = props.principal_inertia_kg_m2
    for child in get_children():
        if child.has_meta("ship_module"):
            remove_child(child)
            child.queue_free()
    var inverse_frame: Basis = principal_to_hull.transposed()
    for module in model.definition.modules:
        if str(module.get("kind", "")) == "crew":
            continue
        var shape := CollisionShape3D.new()
        shape.set_meta("ship_module", true)
        var box := BoxShape3D.new()
        box.size = module.size_m
        shape.shape = box
        shape.transform = Transform3D(inverse_frame, inverse_frame * (module.position_m as Vector3))
        add_child(shape)
        var visual := MeshInstance3D.new()
        visual.set_meta("ship_module", true)
        var mesh := BoxMesh.new()
        mesh.size = module.size_m
        visual.mesh = mesh
        var material := StandardMaterial3D.new()
        material.albedo_color = model.definition.color if str(module.id) == "hull" else Color(0.86, 0.58, 0.26)
        material.roughness = 0.75
        material.metallic = 0.35
        visual.material_override = material
        visual.transform = shape.transform
        add_child(visual)
    var canopy := MeshInstance3D.new()
    canopy.set_meta("ship_module", true)
    var canopy_mesh := BoxMesh.new()
    var dimensions: Vector3 = model.definition.size_m
    canopy_mesh.size = Vector3(dimensions.x * 0.58, dimensions.y * 0.18, dimensions.z * 0.23)
    canopy.mesh = canopy_mesh
    var canopy_material := StandardMaterial3D.new()
    canopy_material.albedo_color = Color(0.04, 0.12, 0.16)
    canopy_material.emission_enabled = true
    canopy_material.emission = Color(0.08, 0.28, 0.32)
    canopy.material_override = canopy_material
    canopy.transform = Transform3D(inverse_frame, inverse_frame * Vector3(0, dimensions.y * 0.53, -dimensions.z * 0.23))
    add_child(canopy)
    _publish_native_mass_properties()
    if not previous_principal_axes.is_equal_approx(principal_to_hull):
        mass_frame_changed.emit()

func _publish_native_mass_properties() -> void:
    if not is_inside_tree():
        return
    # Godot Rapier 0.36.1 defers custom mass properties without setting its
    # pending flag. An immediate impulse otherwise uses the previous native
    # mass/inertia, even though the public getters already report the new values.
    # Reset marks that flag; explicit server setters restore our authored COM
    # and inertia; a zero impulse forces the pending native recomputation.
    # This is one synchronous publication transaction, with no elapsed tick.
    # Node3D queues transform notifications. Publish a changed principal frame
    # first so native world inertia uses the same axes as the body/shape record.
    # This is a no-op when no transform notification is pending.
    force_update_transform()
    var rid: RID = get_rid()
    PhysicsServer3D.body_reset_mass_properties(rid)
    PhysicsServer3D.body_set_param(rid, PhysicsServer3D.BODY_PARAM_MASS, mass)
    PhysicsServer3D.body_set_param(rid, PhysicsServer3D.BODY_PARAM_CENTER_OF_MASS, center_of_mass)
    PhysicsServer3D.body_set_param(rid, PhysicsServer3D.BODY_PARAM_INERTIA, inertia)
    PhysicsServer3D.body_apply_central_impulse(rid, Vector3.ZERO)

func _physics_process(delta: float) -> void:
    var started_us: int = Time.get_ticks_usec()
    if not _configured or not authoritative:
        return
    while not _pending_construction.is_empty():
        _apply_construction(_pending_construction.pop_front())
    if freeze or docked:
        model.stop()
        return
    var frame: Basis = hull_basis()
    var result: Dictionary = model.step(delta, frame.transposed() * linear_velocity, frame.transposed() * angular_velocity)
    for actuation in result.actuations:
        apply_force(frame * (actuation.force_n as Vector3), frame * (actuation.position_m as Vector3))
    cumulative_control_impulse_n_s += frame * (result.force_n as Vector3) * delta
    cumulative_control_angular_impulse_nm_s += frame * (result.torque_nm as Vector3) * delta
    control_elapsed_s += delta
    last_control_cost_us = Time.get_ticks_usec() - started_us
    control_sample_count += 1

func submit_command(input: Dictionary) -> Dictionary:
    if input.has("entity_id") and (not input.entity_id is String or input.entity_id != entity_id):
        return {"accepted": false, "reason": "entity_mismatch"}
    if not authoritative:
        return {"accepted": false, "reason": "not_authoritative"}
    if docked:
        return {"accepted": false, "reason": "docked"}
    return model.submit(input, generation)

func set_physics_authority(active: bool) -> void:
    authoritative = active
    if not active:
        model.stop()

func set_component_enabled(component_id: String, enabled: bool) -> bool:
    return model.set_thruster_enabled(component_id, enabled)

func _occupancy_checkpoint() -> Dictionary:
    return {"modules": model.definition.modules.duplicate(true), "pose": hull_transform(),
        "linear_velocity": linear_velocity, "angular_velocity": angular_velocity,
        "command": model.command.duplicate(true), "throttles": model.throttles.duplicate(),
        "occupant_id": occupant_id, "crew_payload": crew_payload.duplicate(true),
        "boarding_rollback": _boarding_rollback.duplicate(true),
        "control_count": control_sample_count, "physics_frame": Engine.get_physics_frames()}

func _restore_occupancy(saved: Dictionary) -> void:
    model.definition.modules = saved.modules.duplicate(true)
    model.mass_properties = MODEL.calculate_mass_properties(model.definition.modules)
    _apply_mass_properties()
    global_transform = Transform3D(saved.pose.basis * principal_to_hull, saved.pose.origin)
    linear_velocity = saved.linear_velocity
    angular_velocity = saved.angular_velocity
    model.command = saved.command.duplicate(true)
    model.throttles = saved.throttles.duplicate()
    occupant_id = str(saved.occupant_id)
    crew_payload = saved.crew_payload.duplicate(true)
    _boarding_rollback = saved.boarding_rollback.duplicate(true)


func has_supported_physical_host() -> bool:
    if not is_inside_tree():
        return false
    var host: Node = get_parent()
    if not host is Node3D:
        return true
    var frame: Transform3D = host.global_transform
    return frame.origin.length() <= 0.000001 and frame.basis.x.distance_to(Vector3.RIGHT) <= 0.000001 and frame.basis.y.distance_to(Vector3.UP) <= 0.000001 and frame.basis.z.distance_to(Vector3.BACK) <= 0.000001

func board(actor_id: String, expected_generation: int, actor_state: Dictionary = {}) -> Dictionary:
    if expected_generation != generation or not authoritative:
        return {"accepted": false, "reason": "stale_generation_or_authority"}
    if not has_supported_physical_host():
        return {"accepted": false, "reason": "unsupported_boarding_host_transform"}
    if not actor_state.is_empty() and (actor_state.get("physics_domain") != "3d" or actor_state.get("sector_id") != sector_id):
        return {"accepted": false, "reason": "crew_coordinate_frame_mismatch"}
    if actor_id.is_empty() or not occupant_id.is_empty():
        return {"accepted": false, "reason": "seat_unavailable"}
    if not _pending_construction.is_empty():
        return {"accepted": false, "reason": "assembly_pending"}
    var seat := Vector3.ZERO
    var frame: Basis = hull_basis()
    var crew: Dictionary = CREW.read(actor_id, actor_state, hull_point_to_world(seat), velocity_at_hull_point(seat),
        frame.get_rotation_quaternion(), 3, angular_velocity)
    if not bool(crew.valid):
        return {"accepted": false, "reason": crew.reason}
    var old_props: Dictionary = model.mass_properties
    var modules: Array = model.definition.modules.duplicate(true)
    modules.append(CREW.module_for(crew, seat))
    var new_props: Dictionary = MODEL.calculate_mass_properties(modules)
    if new_props.is_empty():
        return {"accepted": false, "reason": "invalid_crew_mass_properties"}
    _boarding_rollback = _occupancy_checkpoint()
    var receipt: Dictionary = CREW.merge(old_props, new_props, frame, global_position, linear_velocity, angular_velocity, crew, 3)
    model.definition.modules = modules
    model.mass_properties = new_props
    crew_payload = crew.duplicate(true)
    _disembark_rollback = {}
    occupant_id = actor_id
    _apply_mass_properties()
    linear_velocity = receipt.linear_velocity_m_s
    angular_velocity = receipt.angular_velocity_rad_s
    model.stop()
    receipt.merge({"accepted": true, "reason": "crew_payload_boarded", "entity_id": entity_id, "actor_id": actor_id,
        "generation": generation, "crew_mass_kg": crew.mass_kg, "ship_mass_kg": mass, "station_constraint_active": docked})
    occupancy_receipts.append(receipt.duplicate(true))
    return receipt

func cancel_boarding(actor_id: String, expected_generation: int) -> Dictionary:
    if not authoritative or actor_id != occupant_id or actor_id.is_empty() or expected_generation != generation or _boarding_rollback.is_empty():
        return {"accepted": false, "reason": "boarding_rollback_mismatch"}
    if int(_boarding_rollback.control_count) != control_sample_count or int(_boarding_rollback.physics_frame) != Engine.get_physics_frames():
        return {"accepted": false, "reason": "boarding_already_advanced"}
    var saved: Dictionary = _boarding_rollback
    _restore_occupancy(saved)
    var receipt: Dictionary = {"accepted": true, "reason": "boarding_rolled_back", "actor_id": actor_id, "entity_id": entity_id,
        "generation": generation, "ship_mass_kg": mass}
    occupancy_receipts.append(receipt.duplicate(true))
    return receipt

func preview_disembark(actor_id: String, expected_generation: int) -> Dictionary:
    if not authoritative or expected_generation != generation or occupant_id != actor_id or actor_id.is_empty() or crew_payload.is_empty():
        return {"accepted": false, "reason": "occupancy_mismatch"}
    if not has_supported_physical_host():
        return {"accepted": false, "reason": "unsupported_boarding_host_transform"}
    var modules: Array = []
    for module in model.definition.modules:
        if str(module.id) != "crew:" + actor_id:
            modules.append(module.duplicate(true))
    var remaining: Dictionary = MODEL.calculate_mass_properties(modules)
    if remaining.is_empty():
        return {"accepted": false, "reason": "invalid_remaining_mass"}
    var point: Vector3 = model.definition.boarding_point_m
    var receipt: Dictionary = CREW.separate(model.mass_properties, remaining, hull_basis(), global_position,
        linear_velocity, angular_velocity, crew_payload, point, 3)
    receipt.merge({"accepted": true, "reason": "crew_payload_disembark_preview", "entity_id": entity_id, "actor_id": actor_id,
        "generation": generation, "ship_mass_kg": remaining.mass_kg, "station_constraint_active": docked,
        "preview_physics_tick": Engine.get_physics_frames()})
    return receipt

func disembark(actor_id: String, expected_generation: int, options: Dictionary = {}) -> Dictionary:
    if bool(options.get("rollback", false)):
        return cancel_boarding(actor_id, expected_generation)
    var receipt: Dictionary = preview_disembark(actor_id, expected_generation)
    if not bool(receipt.accepted):
        return receipt
    _disembark_rollback = _occupancy_checkpoint()
    _disembark_rollback["actor_id"] = actor_id
    var modules: Array = []
    for module in model.definition.modules:
        if str(module.id) != "crew:" + actor_id:
            modules.append(module.duplicate(true))
    model.definition.modules = modules
    model.mass_properties = MODEL.calculate_mass_properties(modules)
    _apply_mass_properties()
    linear_velocity = receipt.remaining_linear_velocity_m_s
    angular_velocity = receipt.remaining_angular_velocity_rad_s
    occupant_id = ""
    crew_payload = {}
    _boarding_rollback = {}
    model.stop()
    receipt["reason"] = "crew_payload_disembarked"
    occupancy_receipts.append(receipt.duplicate(true))
    return receipt

func cancel_disembark(actor_id: String, expected_generation: int) -> Dictionary:
    if not authoritative or not occupant_id.is_empty() or actor_id.is_empty() or expected_generation != generation or _disembark_rollback.is_empty() or str(_disembark_rollback.actor_id) != actor_id:
        return {"accepted": false, "reason": "disembark_rollback_mismatch"}
    if int(_disembark_rollback.control_count) != control_sample_count or int(_disembark_rollback.physics_frame) != Engine.get_physics_frames():
        return {"accepted": false, "reason": "disembark_already_advanced"}
    var saved: Dictionary = _disembark_rollback
    _restore_occupancy(saved)
    _disembark_rollback = {}
    var receipt: Dictionary = {"accepted": true, "reason": "disembark_rolled_back", "actor_id": actor_id,
        "entity_id": entity_id, "generation": generation, "ship_mass_kg": mass}
    occupancy_receipts.append(receipt.duplicate(true))
    return receipt

func queue_construction(receipt: Dictionary) -> Dictionary:
    # A mission003 approval is a strict runtime receipt, not truthy text or a
    # truncated generation. Reject malformed fences before staging any work.
    for field in ["transaction_id", "entity_id", "operation"]:
        if not receipt.get(field) is String:
            return {"accepted": false, "reason": "invalid_transaction_field", "field": field}
    if not receipt.get("approved") is bool or not receipt.get("expected_generation") is int:
        return {"accepted": false, "reason": "invalid_transaction_fence"}
    if not authoritative:
        return {"accepted": false, "reason": "not_authoritative"}
    if docked or int(get_meta("es_mechanical_links", 0)) > 0:
        return {"accepted": false, "reason": "constraint_active"}
    var transaction_id: String = receipt.transaction_id
    if not receipt.approved or receipt.entity_id != entity_id:
        return {"accepted": false, "reason": "unapproved_or_wrong_entity"}
    if receipt.expected_generation != generation:
        return {"accepted": false, "reason": "stale_generation"}
    if transaction_id.is_empty() or _applied_transactions.has(transaction_id):
        return {"accepted": false, "reason": "duplicate_or_empty_transaction"}
    if receipt.operation != "attach_module":
        return {"accepted": false, "reason": "unsupported_operation"}
    if not receipt.get("module") is Dictionary:
        return {"accepted": false, "reason": "invalid_module"}
    var module: Dictionary = receipt.module.duplicate(true)
    if not module.get("id") is String or (module.has("kind") and not module.kind is String):
        return {"accepted": false, "reason": "invalid_module_identity"}
    if str(module.get("kind", "")) == "crew" or str(module.get("id", "")).begins_with("crew:"):
        return {"accepted": false, "reason": "crew_is_occupancy_owned"}
    for pending in _pending_construction:
        if str(pending.transaction_id) == transaction_id:
            return {"accepted": false, "reason": "duplicate_pending_transaction"}
        if str(pending.module.get("id", "")) == str(module.get("id", "")):
            return {"accepted": false, "reason": "duplicate_pending_module_id"}
    var proposed: Dictionary = model.definition.duplicate(true)
    proposed.modules.append(module)
    if not MODEL.DEFINITIONS.validate(proposed).is_empty():
        return {"accepted": false, "reason": "invalid_module"}
    if not receipt.get("incoming_linear_velocity_m_s", Vector3.ZERO) is Vector3 or not receipt.get("incoming_angular_velocity_rad_s", Vector3.ZERO) is Vector3:
        return {"accepted": false, "reason": "invalid_momentum_type"}
    var incoming_velocity: Vector3 = receipt.get("incoming_linear_velocity_m_s", Vector3.ZERO)
    var incoming_spin: Vector3 = receipt.get("incoming_angular_velocity_rad_s", Vector3.ZERO)
    if not incoming_velocity.is_finite() or not incoming_spin.is_finite():
        return {"accepted": false, "reason": "nonfinite_momentum"}
    _pending_construction.append(receipt.duplicate(true))
    return {"accepted": true, "reason": "staged_for_fixed_tick", "transaction_id": transaction_id}

func _apply_construction(receipt: Dictionary) -> void:
    if int(receipt.expected_generation) != generation:
        construction_receipts.append({"accepted": false, "reason": "stale_at_commit", "transaction_id": receipt.transaction_id})
        return
    if not authoritative or docked or int(get_meta("es_mechanical_links", 0)) > 0:
        construction_receipts.append({"accepted": false, "reason": "constraint_or_authority_changed_at_commit", "transaction_id": receipt.transaction_id})
        return
    var module: Dictionary = receipt.module.duplicate(true)
    var proposed: Dictionary = model.definition.duplicate(true)
    proposed.modules.append(module)
    if not MODEL.DEFINITIONS.validate(proposed).is_empty():
        construction_receipts.append({"accepted": false, "reason": "assembly_changed_at_commit", "transaction_id": receipt.transaction_id})
        return
    var new_properties: Dictionary = MODEL.calculate_mass_properties(proposed.modules)
    var isolated_module: Dictionary = module.duplicate(true)
    isolated_module.position_m = Vector3.ZERO
    var incoming_properties: Dictionary = MODEL.calculate_mass_properties([isolated_module])
    if new_properties.is_empty() or incoming_properties.is_empty():
        construction_receipts.append({"accepted": false, "reason": "invalid_mass_properties_at_commit", "transaction_id": receipt.transaction_id})
        return
    var frame: Basis = hull_basis()
    var old_props: Dictionary = model.mass_properties
    var old_com_world: Vector3 = global_position + frame * (old_props.center_of_mass_m as Vector3)
    var old_tensor_world: Basis = frame * (old_props.tensor_kg_m2 as Basis) * frame.transposed()
    var incoming_mass: float = module.mass_kg
    var incoming_velocity: Vector3 = receipt.get("incoming_linear_velocity_m_s", Vector3.ZERO)
    var incoming_spin: Vector3 = receipt.get("incoming_angular_velocity_rad_s", Vector3.ZERO)
    var module_world: Vector3 = global_position + frame * (module.position_m as Vector3)
    var old_momentum: Vector3 = linear_velocity * float(old_props.mass_kg)
    var added_momentum: Vector3 = incoming_velocity * incoming_mass
    var new_com_world: Vector3 = global_position + frame * (new_properties.center_of_mass_m as Vector3)
    var incoming_tensor_world: Basis = frame * (incoming_properties.tensor_kg_m2 as Basis) * frame.transposed()
    var angular_momentum: Vector3 = old_tensor_world * angular_velocity + (old_com_world - new_com_world).cross(old_momentum)
    angular_momentum += incoming_tensor_world * incoming_spin + (module_world - new_com_world).cross(added_momentum)
    var new_tensor_world: Basis = frame * (new_properties.tensor_kg_m2 as Basis) * frame.transposed()
    var merged_velocity: Vector3 = (old_momentum + added_momentum) / float(new_properties.mass_kg)
    var merged_spin: Vector3 = new_tensor_world.inverse() * angular_momentum
    if not merged_velocity.is_finite() or not merged_spin.is_finite():
        construction_receipts.append({"accepted": false, "reason": "nonfinite_merge_at_commit", "transaction_id": receipt.transaction_id})
        return
    model.definition.modules = proposed.modules
    model.mass_properties = new_properties
    _apply_mass_properties()
    linear_velocity = merged_velocity
    angular_velocity = merged_spin
    _applied_transactions[str(receipt.transaction_id)] = true
    construction_receipts.append({"accepted": true, "reason": "attached_conserving_momentum", "transaction_id": receipt.transaction_id,
        "generation": generation, "mass_kg": mass, "linear_momentum_kg_m_s": old_momentum + added_momentum,
        "angular_momentum_kg_m2_s": angular_momentum})
    model.stop()

func snapshot() -> Dictionary:
    return {"entity_id": entity_id, "sector_id": sector_id, "generation": generation, "physics_domain": "3d",
        "position_m": global_position, "orientation": hull_basis().get_rotation_quaternion(),
        "linear_velocity_m_s": linear_velocity, "angular_velocity_rad_s": angular_velocity,
        "mass_kg": mass, "center_of_mass_m": model.mass_properties.get("center_of_mass_m", Vector3.ZERO),
        "energy_j": model.energy_j, "occupant_id": occupant_id, "crew_mass_kg": crew_payload.get("mass_kg", 0.0), "docked": docked,
        "vessel_id": model.definition.get("vessel_id", ""), "authority": authoritative,
        "thrusters": model.last_result.duplicate(true)}

func export_physical_state() -> Variant:
    if not _configured:
        return null
    return STATE_CODEC.pack(model, occupant_id, crew_payload, _applied_transactions)

func validate_physical_record(record: Dictionary) -> bool:
    return _configured and STATE_CODEC.validate_physical_record(record, 3)

func import_physical_state(state: Dictionary) -> bool:
    if not _configured:
        return false
    var decoded: Dictionary = STATE_CODEC.unpack(state)
    if not bool(decoded.valid):
        return false
    if not decoded.crew_payload.is_empty() and int(decoded.crew_payload.dimensions) != 3:
        return false
    model = decoded.model
    occupant_id = str(decoded.occupant_id)
    crew_payload = decoded.crew_payload.duplicate(true)
    _applied_transactions = decoded.applied_transactions.duplicate(true)
    _pending_construction.clear()
    _boarding_rollback = {}
    _disembark_rollback = {}
    _apply_mass_properties()
    return true

func entity_record() -> Dictionary:
    var state: Variant = export_physical_state()
    if not state is Dictionary:
        return {}
    var q: Quaternion = basis.get_rotation_quaternion().normalized()
    var carried: Vector3 = inertia
    return {"schema_version": 1, "entity_id": entity_id, "sector_id": sector_id, "kind": "spacecraft",
        "physics_domain": "3d", "generation": generation,
        "pose_m": {"position_xyz": STATE_CODEC.array3(position), "quaternion_xyzw": STATE_CODEC.array4(q)},
        "linear_velocity_m_s": STATE_CODEC.array3(linear_velocity), "angular_velocity_rad_s": STATE_CODEC.array3(angular_velocity),
        "mass_kg": mass, "state": {"adapter": state, "pose_frame": "physical_principal_axes",
        "linear_velocity_reference": "center_of_mass",
        "physical_inertia": {"diagonal_kg_m2": STATE_CODEC.array3(carried), "planar_z_kg_m2": carried.z, "source": "explicit_body"}}}

func can_transfer_domain(_destination_domain: String) -> bool:
    return export_physical_state() is Dictionary and occupant_id.is_empty() and not docked and _pending_construction.is_empty() and int(get_meta("es_mechanical_links", 0)) == 0 and principal_to_hull.is_equal_approx(Basis.IDENTITY) and (model.mass_properties.center_of_mass_m as Vector3).length() < 0.00001
