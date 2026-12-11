extends RigidBody2D
## Planar counterpart. SI values cross the Canvas boundary once, at 64 px/m.

const MODEL = preload("res://gameplay/spacecraft/spacecraft_model.gd")
const CREW = preload("res://gameplay/spacecraft/crew_payload.gd")
const STATE_CODEC = preload("res://gameplay/spacecraft/spacecraft_state_codec.gd")
signal mass_frame_changed
const PPM: float = 64.0
var model = MODEL.new()
var entity_id: String = ""
var sector_id: String = "physical:planar"
var generation: int = 0
var occupant_id: String = ""
var crew_payload: Dictionary = {}
var occupancy_receipts: Array[Dictionary] = []
var _boarding_rollback: Dictionary = {}
var _disembark_rollback: Dictionary = {}
var docked: bool = false
var authoritative: bool = true
var _applied_transactions: Dictionary = {}
var _configured: bool = false
var last_control_cost_us: int = 0
var control_sample_count: int = 0
var cumulative_control_impulse_n_s: Vector3 = Vector3.ZERO
var cumulative_control_angular_impulse_nm_s: Vector3 = Vector3.ZERO
var control_elapsed_s: float = 0.0

static func to_canvas(value: Vector3) -> Vector2:
    return Vector2(value.x, -value.y) * PPM

static func to_si(value: Vector2) -> Vector3:
    return Vector3(value.x / PPM, -value.y / PPM, 0.0)

func configure(vessel_id: String, stable_id: String, entity_generation: int = 0) -> bool:
    if stable_id.is_empty() or not model.configure(vessel_id):
        return false
    entity_id = stable_id
    generation = entity_generation
    gravity_scale = 0.0
    linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
    angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
    linear_damp = 0.0
    angular_damp = 0.0
    continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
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
    return Basis(Vector3(0, 0, 1), -global_rotation)

func hull_point_to_world(point_m: Vector3) -> Vector3:
    return to_si(global_position) + hull_basis() * point_m

func velocity_at_hull_point(point_m: Vector3) -> Vector3:
    var offset: Vector3 = hull_basis() * (point_m - model.mass_properties.center_of_mass_m)
    return to_si(linear_velocity) + Vector3(0, 0, -angular_velocity).cross(offset)

func _apply_mass_properties() -> void:
    var props: Dictionary = model.mass_properties
    mass = float(props.mass_kg)
    center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
    center_of_mass = to_canvas(props.center_of_mass_m)
    inertia = float((props.tensor_kg_m2 as Basis).z.z) * PPM * PPM
    for child in get_children():
        if child.has_meta("ship_module"):
            remove_child(child)
            child.queue_free()
    for module in model.definition.modules:
        if str(module.get("kind", "")) == "crew":
            continue
        var shape := CollisionShape2D.new()
        shape.set_meta("ship_module", true)
        var rectangle := RectangleShape2D.new()
        rectangle.size = Vector2(module.size_m.x, module.size_m.y) * PPM
        shape.shape = rectangle
        shape.position = to_canvas(module.position_m)
        add_child(shape)
    _publish_native_mass_properties()
    queue_redraw()

func _publish_native_mass_properties() -> void:
    if not is_inside_tree():
        return
    # Godot Rapier 0.36.1 defers custom mass properties without setting its
    # pending flag. An immediate impulse otherwise uses the previous native
    # mass/inertia, even though the public getters already report the new values.
    # Reset marks that flag; explicit server setters restore our authored COM
    # and inertia; a zero impulse forces the pending native recomputation.
    # This is one synchronous publication transaction, with no elapsed tick.
    var rid: RID = get_rid()
    PhysicsServer2D.body_reset_mass_properties(rid)
    PhysicsServer2D.body_set_param(rid, PhysicsServer2D.BODY_PARAM_MASS, mass)
    PhysicsServer2D.body_set_param(rid, PhysicsServer2D.BODY_PARAM_CENTER_OF_MASS, center_of_mass)
    PhysicsServer2D.body_set_param(rid, PhysicsServer2D.BODY_PARAM_INERTIA, inertia)
    PhysicsServer2D.body_apply_central_impulse(rid, Vector2.ZERO)

func _physics_process(delta: float) -> void:
    var started_us: int = Time.get_ticks_usec()
    if not _configured or not authoritative:
        return
    if freeze or docked:
        model.stop()
        return
    var frame: Basis = hull_basis()
    var result: Dictionary = model.step(delta, frame.transposed() * to_si(linear_velocity), Vector3(0, 0, -angular_velocity), 2)
    for actuation in result.actuations:
        apply_force(to_canvas(frame * (actuation.force_n as Vector3)), to_canvas(frame * (actuation.position_m as Vector3)))
    cumulative_control_impulse_n_s += frame * (result.force_n as Vector3) * delta
    cumulative_control_angular_impulse_nm_s += Vector3(0, 0, result.torque_nm.z) * delta
    control_elapsed_s += delta
    last_control_cost_us = Time.get_ticks_usec() - started_us
    control_sample_count += 1
    queue_redraw()

func _draw() -> void:
    if model.definition.is_empty():
        return
    for module in model.definition.modules:
        if str(module.get("kind", "")) == "crew":
            continue
        var dimensions := Vector2(module.size_m.x, module.size_m.y) * PPM
        var center: Vector2 = to_canvas(module.position_m)
        var color: Color = model.definition.color if str(module.id) == "hull" else Color(0.86, 0.58, 0.26)
        draw_rect(Rect2(center - dimensions * 0.5, dimensions), color)
        draw_rect(Rect2(center - dimensions * 0.5, dimensions), color.lightened(0.3), false, 2.0)
    draw_line(Vector2.ZERO, Vector2(55, 0), Color(0.1, 0.25, 0.3), 7.0)
    for actuation in model.last_result.get("actuations", []):
        var point: Vector2 = to_canvas(actuation.position_m)
        var force: Vector3 = actuation.force_n
        if absf(force.z) < 0.1:
            draw_line(point, point - Vector2(force.x, -force.y).normalized() * (8.0 + 34.0 * float(actuation.fraction)), Color(0.55, 0.86, 1.0), 4.0)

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
    return {"modules": model.definition.modules.duplicate(true), "pose": global_transform,
        "linear_velocity": linear_velocity, "angular_velocity": angular_velocity,
        "command": model.command.duplicate(true), "throttles": model.throttles.duplicate(),
        "occupant_id": occupant_id, "crew_payload": crew_payload.duplicate(true),
        "boarding_rollback": _boarding_rollback.duplicate(true),
        "control_count": control_sample_count, "physics_frame": Engine.get_physics_frames()}

func _restore_occupancy(saved: Dictionary) -> void:
    model.definition.modules = saved.modules.duplicate(true)
    model.mass_properties = MODEL.calculate_mass_properties(model.definition.modules)
    _apply_mass_properties()
    global_transform = saved.pose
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
    if not host is CanvasItem:
        return true
    var frame: Transform2D = host.get_global_transform()
    return frame.origin.length() <= PPM * 0.000001 and frame.x.distance_to(Vector2.RIGHT) <= 0.000001 and frame.y.distance_to(Vector2.DOWN) <= 0.000001

func board(actor_id: String, expected_generation: int, actor_state: Dictionary = {}) -> Dictionary:
    if expected_generation != generation or not authoritative:
        return {"accepted": false, "reason": "stale_generation_or_authority"}
    if not has_supported_physical_host():
        return {"accepted": false, "reason": "unsupported_boarding_host_transform"}
    if not actor_state.is_empty() and (actor_state.get("physics_domain") != "2d" or actor_state.get("sector_id") != sector_id):
        return {"accepted": false, "reason": "crew_coordinate_frame_mismatch"}
    if actor_id.is_empty() or not occupant_id.is_empty():
        return {"accepted": false, "reason": "seat_unavailable"}
    var seat := Vector3.ZERO
    var frame: Basis = hull_basis()
    var crew: Dictionary = CREW.read(actor_id, actor_state, hull_point_to_world(seat), velocity_at_hull_point(seat),
        frame.get_rotation_quaternion(), 2, Vector3(0, 0, -angular_velocity))
    if not bool(crew.valid):
        return {"accepted": false, "reason": crew.reason}
    var old_props: Dictionary = model.mass_properties
    var modules: Array = model.definition.modules.duplicate(true)
    modules.append(CREW.module_for(crew, seat))
    var new_props: Dictionary = MODEL.calculate_mass_properties(modules)
    if new_props.is_empty():
        return {"accepted": false, "reason": "invalid_crew_mass_properties"}
    _boarding_rollback = _occupancy_checkpoint()
    var receipt: Dictionary = CREW.merge(old_props, new_props, frame, to_si(global_position), to_si(linear_velocity), Vector3(0, 0, -angular_velocity), crew, 2)
    model.definition.modules = modules
    model.mass_properties = new_props
    crew_payload = crew.duplicate(true)
    _disembark_rollback = {}
    occupant_id = actor_id
    _apply_mass_properties()
    linear_velocity = to_canvas(receipt.linear_velocity_m_s)
    angular_velocity = -float(receipt.angular_velocity_rad_s.z)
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
    point.z = 0.0
    var receipt: Dictionary = CREW.separate(model.mass_properties, remaining, hull_basis(), to_si(global_position),
        to_si(linear_velocity), Vector3(0, 0, -angular_velocity), crew_payload, point, 2)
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
    linear_velocity = to_canvas(receipt.remaining_linear_velocity_m_s)
    angular_velocity = -float(receipt.remaining_angular_velocity_rad_s.z)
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

func snapshot() -> Dictionary:
    return {"entity_id": entity_id, "sector_id": sector_id, "generation": generation, "physics_domain": "2d",
        "position_m": to_si(global_position), "orientation": hull_basis().get_rotation_quaternion(),
        "linear_velocity_m_s": to_si(linear_velocity), "angular_velocity_rad_s": Vector3(0, 0, -angular_velocity),
        "mass_kg": mass, "center_of_mass_m": model.mass_properties.get("center_of_mass_m", Vector3.ZERO),
        "energy_j": model.energy_j, "occupant_id": occupant_id, "crew_mass_kg": crew_payload.get("mass_kg", 0.0), "docked": docked,
        "vessel_id": model.definition.get("vessel_id", ""), "authority": authoritative,
        "thrusters": model.last_result.duplicate(true)}

func export_physical_state() -> Variant:
    if not _configured:
        return null
    return STATE_CODEC.pack(model, occupant_id, crew_payload, _applied_transactions)

func validate_physical_record(record: Dictionary) -> bool:
    return _configured and STATE_CODEC.validate_physical_record(record, 2)

func import_physical_state(state: Dictionary) -> bool:
    if not _configured:
        return false
    var decoded: Dictionary = STATE_CODEC.unpack(state)
    if not bool(decoded.valid):
        return false
    if not decoded.crew_payload.is_empty() and int(decoded.crew_payload.dimensions) != 2:
        return false
    model = decoded.model
    occupant_id = str(decoded.occupant_id)
    crew_payload = decoded.crew_payload.duplicate(true)
    _applied_transactions = decoded.applied_transactions.duplicate(true)
    _boarding_rollback = {}
    _disembark_rollback = {}
    _apply_mass_properties()
    return true

func entity_record() -> Dictionary:
    var state: Variant = export_physical_state()
    if not state is Dictionary:
        return {}
    var q := Quaternion(Vector3(0, 0, 1), -rotation)
    var carried: Vector3 = model.mass_properties.principal_inertia_kg_m2
    carried.z = inertia / (PPM * PPM)
    return {"schema_version": 1, "entity_id": entity_id, "sector_id": sector_id, "kind": "spacecraft",
        "physics_domain": "2d", "generation": generation,
        "pose_m": {"position_xyz": STATE_CODEC.array3(to_si(position)), "quaternion_xyzw": STATE_CODEC.array4(q)},
        "linear_velocity_m_s": STATE_CODEC.array3(to_si(linear_velocity)), "angular_velocity_rad_s": STATE_CODEC.array3(Vector3(0, 0, -angular_velocity)),
        "mass_kg": mass, "state": {"adapter": state, "pose_frame": "canonical_xy",
        "linear_velocity_reference": "center_of_mass",
        "physical_inertia": {"diagonal_kg_m2": STATE_CODEC.array3(carried), "planar_z_kg_m2": carried.z, "source": "explicit_body"}}}

func can_transfer_domain(_destination_domain: String) -> bool:
    return export_physical_state() is Dictionary and occupant_id.is_empty() and not docked and int(get_meta("es_mechanical_links", 0)) == 0 and (model.mass_properties.principal_to_hull as Basis).is_equal_approx(Basis.IDENTITY) and (model.mass_properties.center_of_mass_m as Vector3).length() < 0.00001
