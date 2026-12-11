extends RigidBody2D
## Planar counterpart. SI values cross the Canvas boundary once, at 64 px/m.

const MODEL = preload("res://gameplay/spacecraft/spacecraft_model.gd")
const PPM: float = 64.0
var model = MODEL.new()
var entity_id: String = ""
var sector_id: String = "physical:planar"
var generation: int = 0
var occupant_id: String = ""
var docked: bool = false
var authoritative: bool = true
var _configured: bool = false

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
        var shape := CollisionShape2D.new()
        shape.set_meta("ship_module", true)
        var rectangle := RectangleShape2D.new()
        rectangle.size = Vector2(module.size_m.x, module.size_m.y) * PPM
        shape.shape = rectangle
        shape.position = to_canvas(module.position_m)
        add_child(shape)
    queue_redraw()

func _physics_process(delta: float) -> void:
    if not _configured or not authoritative:
        return
    if freeze or docked:
        model.stop()
        return
    var frame: Basis = hull_basis()
    var result: Dictionary = model.step(delta, frame.transposed() * to_si(linear_velocity), Vector3(0, 0, -angular_velocity), 2)
    for actuation in result.actuations:
        apply_force(to_canvas(frame * (actuation.force_n as Vector3)), to_canvas(frame * (actuation.position_m as Vector3)))
    queue_redraw()

func _draw() -> void:
    if model.definition.is_empty():
        return
    for module in model.definition.modules:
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
    point.z = 0.0
    return {"accepted": true, "entity_id": entity_id, "actor_id": actor_id, "generation": generation,
        "position_m": hull_point_to_world(point), "linear_velocity_m_s": velocity_at_hull_point(point),
        "orientation": hull_basis().get_rotation_quaternion()}

func snapshot() -> Dictionary:
    return {"entity_id": entity_id, "sector_id": sector_id, "generation": generation, "physics_domain": "2d",
        "position_m": to_si(global_position), "orientation": hull_basis().get_rotation_quaternion(),
        "linear_velocity_m_s": to_si(linear_velocity), "angular_velocity_rad_s": Vector3(0, 0, -angular_velocity),
        "mass_kg": mass, "center_of_mass_m": model.mass_properties.get("center_of_mass_m", Vector3.ZERO),
        "energy_j": model.energy_j, "occupant_id": occupant_id, "docked": docked,
        "vessel_id": model.definition.get("vessel_id", ""), "authority": authoritative,
        "thrusters": model.last_result.duplicate(true)}

func export_physical_state() -> Dictionary:
    return {"vessel_id": model.definition.vessel_id, "modules": model.definition.modules.duplicate(true),
        "thrusters": model.definition.thrusters.duplicate(true), "energy_j": model.energy_j, "occupant_id": occupant_id,
        "last_sequence": model.last_sequence, "last_tick": model.last_tick}

func import_physical_state(state: Dictionary) -> void:
    if state.is_empty():
        return
    model.configure(str(state.get("vessel_id", "utility_shuttle")))
    model.definition.modules = state.get("modules", model.definition.modules).duplicate(true)
    model.definition.thrusters = state.get("thrusters", model.definition.thrusters).duplicate(true)
    model.mass_properties = MODEL.calculate_mass_properties(model.definition.modules)
    model.energy_j = clampf(float(state.get("energy_j", model.energy_j)), 0.0, model.definition.energy_capacity_j)
    occupant_id = str(state.get("occupant_id", ""))
    model.last_sequence = int(state.get("last_sequence", -1))
    model.last_tick = int(state.get("last_tick", -1))
    _apply_mass_properties()

func can_transfer_domain(_destination_domain: String) -> bool:
    return not docked and int(get_meta("es_mechanical_links", 0)) == 0 and (model.mass_properties.principal_to_hull as Basis).is_equal_approx(Basis.IDENTITY)
