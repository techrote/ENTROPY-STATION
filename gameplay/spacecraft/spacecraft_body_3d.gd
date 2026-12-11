extends RigidBody3D
## Solver-owned 3D spacecraft. The body axes follow principal inertia axes;
## public transforms and all authored modules remain in the original hull frame.

const MODEL = preload("res://gameplay/spacecraft/spacecraft_model.gd")
var model = MODEL.new()
var entity_id: String = ""
var sector_id: String = "physical:exterior"
var generation: int = 0
var occupant_id: String = ""
var docked: bool = false
var authoritative: bool = true
var principal_to_hull: Basis = Basis.IDENTITY
var construction_receipts: Array[Dictionary] = []
var _applied_transactions: Dictionary = {}
var _pending_construction: Array[Dictionary] = []
var _configured: bool = false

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

func _physics_process(delta: float) -> void:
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

func submit_command(input: Dictionary) -> Dictionary:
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

func board(actor_id: String, expected_generation: int) -> Dictionary:
    if expected_generation != generation or not authoritative:
        return {"accepted": false, "reason": "stale_generation_or_authority"}
    if actor_id.is_empty() or not occupant_id.is_empty():
        return {"accepted": false, "reason": "seat_unavailable"}
    occupant_id = actor_id
    model.stop()
    return {"accepted": true, "entity_id": entity_id, "actor_id": actor_id, "generation": generation}

func disembark(actor_id: String, expected_generation: int) -> Dictionary:
    if expected_generation != generation or occupant_id != actor_id or actor_id.is_empty():
        return {"accepted": false, "reason": "occupancy_mismatch"}
    occupant_id = ""
    model.stop()
    var point: Vector3 = model.definition.boarding_point_m
    return {"accepted": true, "entity_id": entity_id, "actor_id": actor_id, "generation": generation,
        "position_m": hull_point_to_world(point), "linear_velocity_m_s": velocity_at_hull_point(point),
        "orientation": hull_basis().get_rotation_quaternion()}

func queue_construction(receipt: Dictionary) -> Dictionary:
    var transaction_id: String = str(receipt.get("transaction_id", ""))
    if not bool(receipt.get("approved", false)) or str(receipt.get("entity_id", "")) != entity_id:
        return {"accepted": false, "reason": "unapproved_or_wrong_entity"}
    if int(receipt.get("expected_generation", -1)) != generation:
        return {"accepted": false, "reason": "stale_generation"}
    if transaction_id.is_empty() or _applied_transactions.has(transaction_id):
        return {"accepted": false, "reason": "duplicate_or_empty_transaction"}
    for pending in _pending_construction:
        if str(pending.transaction_id) == transaction_id:
            return {"accepted": false, "reason": "duplicate_pending_transaction"}
    if str(receipt.get("operation", "")) != "attach_module":
        return {"accepted": false, "reason": "unsupported_operation"}
    var module: Dictionary = receipt.get("module", {}).duplicate(true)
    var proposed: Dictionary = model.definition.duplicate(true)
    proposed.modules.append(module)
    if not MODEL.DEFINITIONS.validate(proposed).is_empty():
        return {"accepted": false, "reason": "invalid_module"}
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
    var frame: Basis = hull_basis()
    var old_props: Dictionary = model.mass_properties
    var old_com_world: Vector3 = global_position + frame * (old_props.center_of_mass_m as Vector3)
    var old_tensor_world: Basis = frame * (old_props.tensor_kg_m2 as Basis) * frame.transposed()
    var module: Dictionary = receipt.module.duplicate(true)
    var incoming_mass: float = module.mass_kg
    var incoming_velocity: Vector3 = receipt.get("incoming_linear_velocity_m_s", Vector3.ZERO)
    var incoming_spin: Vector3 = receipt.get("incoming_angular_velocity_rad_s", Vector3.ZERO)
    var module_world: Vector3 = global_position + frame * (module.position_m as Vector3)
    var old_momentum: Vector3 = linear_velocity * float(old_props.mass_kg)
    var added_momentum: Vector3 = incoming_velocity * incoming_mass
    model.definition.modules.append(module)
    model.mass_properties = MODEL.calculate_mass_properties(model.definition.modules)
    var new_com_world: Vector3 = global_position + frame * (model.mass_properties.center_of_mass_m as Vector3)
    var incoming_props: Dictionary = MODEL.calculate_mass_properties([{"mass_kg": incoming_mass, "position_m": Vector3.ZERO, "size_m": module.size_m}])
    var incoming_tensor_world: Basis = frame * (incoming_props.tensor_kg_m2 as Basis) * frame.transposed()
    var angular_momentum: Vector3 = old_tensor_world * angular_velocity + (old_com_world - new_com_world).cross(old_momentum)
    angular_momentum += incoming_tensor_world * incoming_spin + (module_world - new_com_world).cross(added_momentum)
    var new_tensor_world: Basis = frame * (model.mass_properties.tensor_kg_m2 as Basis) * frame.transposed()
    var merged_velocity: Vector3 = (old_momentum + added_momentum) / float(model.mass_properties.mass_kg)
    var merged_spin: Vector3 = new_tensor_world.inverse() * angular_momentum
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
        "energy_j": model.energy_j, "occupant_id": occupant_id, "docked": docked,
        "vessel_id": model.definition.get("vessel_id", ""), "authority": authoritative,
        "thrusters": model.last_result.duplicate(true)}

func export_physical_state() -> Dictionary:
    return {"vessel_id": model.definition.vessel_id, "modules": model.definition.modules.duplicate(true),
        "thrusters": model.definition.thrusters.duplicate(true), "energy_j": model.energy_j, "occupant_id": occupant_id,
        "last_sequence": model.last_sequence, "last_tick": model.last_tick,
        "applied_transactions": _applied_transactions.duplicate(true)}

func import_physical_state(state: Dictionary) -> void:
    if state.is_empty():
        return
    var vessel_id: String = str(state.get("vessel_id", "utility_shuttle"))
    model.configure(vessel_id)
    model.definition.modules = state.get("modules", model.definition.modules).duplicate(true)
    model.definition.thrusters = state.get("thrusters", model.definition.thrusters).duplicate(true)
    model.mass_properties = MODEL.calculate_mass_properties(model.definition.modules)
    model.energy_j = clampf(float(state.get("energy_j", model.energy_j)), 0.0, model.definition.energy_capacity_j)
    occupant_id = str(state.get("occupant_id", ""))
    model.last_sequence = int(state.get("last_sequence", -1))
    model.last_tick = int(state.get("last_tick", -1))
    _applied_transactions = state.get("applied_transactions", {}).duplicate(true)
    _apply_mass_properties()

func can_transfer_domain(_destination_domain: String) -> bool:
    return not docked and _pending_construction.is_empty() and int(get_meta("es_mechanical_links", 0)) == 0 and principal_to_hull.is_equal_approx(Basis.IDENTITY)
