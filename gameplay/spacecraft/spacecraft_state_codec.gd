extends RefCounted
## JSON-only persistent spacecraft payload. Recovered after executor outage.
const MODEL = preload("res://gameplay/spacecraft/spacecraft_model.gd")
const CREW = preload("res://gameplay/spacecraft/crew_payload.gd")

static func array3(value: Vector3) -> Array:
    return [value.x, value.y, value.z]

static func array4(value: Quaternion) -> Array:
    return [value.x, value.y, value.z, value.w]

static func array9(value: Basis) -> Array:
    return [value.x.x, value.x.y, value.x.z, value.y.x, value.y.y, value.y.z, value.z.x, value.z.y, value.z.z]

static func _number(value: Variant) -> bool:
    return (value is int or value is float) and is_finite(float(value))

static func _integer(value: Variant, minimum: int = -1) -> bool:
    return _number(value) and float(value) >= float(minimum) and absf(float(value)) < 9007199254740992.0 and float(value) == floorf(float(value))

static func _encode(value: Variant, depth: int = 0) -> Dictionary:
    if depth > 24:
        return {"valid": false}
    if value == null or value is bool or value is String:
        return {"valid": true, "value": value}
    if value is int or value is float:
        return {"valid": true, "value": value} if _number(value) else {"valid": false}
    if value is Vector3:
        return {"valid": true, "value": array3(value)} if value.is_finite() else {"valid": false}
    if value is Quaternion:
        return {"valid": true, "value": array4(value)} if value.is_finite() else {"valid": false}
    if value is Basis:
        return {"valid": true, "value": array9(value)} if value.x.is_finite() and value.y.is_finite() and value.z.is_finite() else {"valid": false}
    if value is Array:
        var result: Array = []
        for item in value:
            var encoded: Dictionary = _encode(item, depth + 1)
            if not bool(encoded.valid):
                return {"valid": false}
            result.append(encoded.value)
        return {"valid": true, "value": result}
    if value is Dictionary:
        var result: Dictionary = {}
        for key in value:
            if not key is String:
                return {"valid": false}
            var encoded: Dictionary = _encode(value[key], depth + 1)
            if not bool(encoded.valid):
                return {"valid": false}
            result[key] = encoded.value
        return {"valid": true, "value": result}
    return {"valid": false}

static func _json_only(value: Variant, depth: int = 0) -> bool:
    if depth > 24:
        return false
    if value == null or value is bool or value is String:
        return true
    if value is int or value is float:
        return _number(value)
    if value is Array:
        for item in value:
            if not _json_only(item, depth + 1):
                return false
        return true
    if value is Dictionary:
        for key in value:
            if not key is String or not _json_only(value[key], depth + 1):
                return false
        return true
    return false

static func _tensor(value: Variant) -> Variant:
    if not value is Array or value.size() != 9:
        return null
    for n in value:
        if not _number(n):
            return null
    var tensor := Basis(Vector3(value[0], value[1], value[2]), Vector3(value[3], value[4], value[5]), Vector3(value[6], value[7], value[8]))
    return tensor if MODEL.DEFINITIONS.valid_inertia_tensor(tensor) else null

static func pack(model, occupant_id: String, crew_payload: Dictionary, transactions: Dictionary) -> Variant:
    if model.definition.is_empty() or not MODEL.DEFINITIONS.validate(model.definition).is_empty():
        return null
    var disabled: Array[String] = []
    for nozzle in model.definition.thrusters:
        if not bool(nozzle.enabled):
            disabled.append(str(nozzle.id))
    var raw: Dictionary = {"schema_version": 1, "vessel_id": model.definition.vessel_id,
        "modules": model.definition.modules, "disabled_thruster_ids": disabled,
        "energy_j": model.energy_j, "occupant_id": occupant_id, "crew_payload": crew_payload,
        "assist": bool(model.command.assist), "last_sequence": model.last_sequence, "last_tick": model.last_tick,
        "applied_transactions": transactions}
    var encoded: Dictionary = _encode(raw)
    if not bool(encoded.valid):
        return null
    var decoded: Dictionary = unpack(encoded.value)
    return encoded.value if bool(decoded.valid) else null

static func unpack(state: Dictionary) -> Dictionary:
    var invalid: Dictionary = {"valid": false, "reason": "invalid_persistent_spacecraft"}
    if not _json_only(state) or state.get("schema_version") != 1:
        return invalid
    if not state.get("vessel_id") is String or not state.get("occupant_id") is String or not state.get("assist") is bool:
        return invalid
    if not state.get("modules") is Array or state.modules.is_empty() or state.modules.size() > 128:
        return invalid
    if not _integer(state.get("last_sequence")) or not _integer(state.get("last_tick")):
        return invalid
    if not state.get("disabled_thruster_ids") is Array or not state.get("applied_transactions") is Dictionary or not state.get("crew_payload") is Dictionary:
        return invalid
    var model = MODEL.new()
    if not model.configure(str(state.vessel_id)):
        return invalid
    if not _number(state.get("energy_j")) or float(state.energy_j) < 0.0 or float(state.energy_j) > float(model.definition.energy_capacity_j):
        return invalid
    var modules: Array = []
    var hull_count: int = 0
    var crew_count: int = 0
    var crew_module: Dictionary = {}
    for saved in state.modules:
        if not saved is Dictionary or not saved.get("id") is String or not saved.get("kind", "") is String:
            return invalid
        var position_value: Variant = CREW.vector(saved.get("position_m"))
        var size_value: Variant = CREW.vector(saved.get("size_m"))
        if position_value == null or size_value == null or not _number(saved.get("mass_kg")):
            return invalid
        var module: Dictionary = saved.duplicate(true)
        module.position_m = position_value
        module.size_m = size_value
        if saved.has("inertia_tensor_kg_m2"):
            var tensor: Variant = _tensor(saved.inertia_tensor_kg_m2)
            if tensor == null:
                return invalid
            module.inertia_tensor_kg_m2 = tensor
        if str(module.id) == "hull":
            hull_count += 1
        if str(module.get("kind", "")) == "crew" or str(module.id).begins_with("crew:"):
            crew_count += 1
            crew_module = module
        modules.append(module)
    if hull_count != 1:
        return invalid
    model.definition.modules = modules
    if not MODEL.DEFINITIONS.validate(model.definition).is_empty():
        return invalid
    model.mass_properties = MODEL.calculate_mass_properties(modules)
    if model.mass_properties.is_empty():
        return invalid
    var disabled_seen: Dictionary = {}
    for component in state.disabled_thruster_ids:
        if not component is String or disabled_seen.has(component) or not model.set_thruster_enabled(component, false):
            return invalid
        disabled_seen[component] = true
    var transactions: Dictionary = {}
    for transaction_id in state.applied_transactions:
        if not transaction_id is String or transaction_id.is_empty() or state.applied_transactions[transaction_id] != true:
            return invalid
        transactions[transaction_id] = true
    var occupant_id: String = state.occupant_id
    var crew: Dictionary = {}
    if occupant_id.is_empty():
        if crew_count != 0 or not state.crew_payload.is_empty():
            return invalid
    else:
        if crew_count != 1 or str(crew_module.id) != "crew:" + occupant_id or str(crew_module.kind) != "crew":
            return invalid
        var payload: Dictionary = state.crew_payload
        if str(payload.get("actor_id", "")) != occupant_id or not _integer(payload.get("dimensions"), 2) or int(payload.dimensions) not in [2, 3]:
            return invalid
        var actor: Dictionary = {"entity_id": occupant_id, "mass_kg": payload.get("mass_kg"),
            "pose_m": {"position_xyz": payload.get("position_m"), "quaternion_xyzw": payload.get("orientation")},
            "linear_velocity_m_s": payload.get("velocity_m_s"), "angular_velocity_rad_s": payload.get("angular_velocity_rad_s"),
            "state": {"physical_inertia_kg_m2": payload.get("physical_inertia_kg_m2")}}
        crew = CREW.read(occupant_id, actor, Vector3.ZERO, Vector3.ZERO, Quaternion.IDENTITY, int(payload.dimensions))
        if not bool(crew.valid) or absf(float(crew.mass_kg) - float(crew_module.mass_kg)) > maxf(0.00001, float(crew.mass_kg) * 0.000001):
            return invalid
        if not crew_module.has("inertia_tensor_kg_m2") or not (crew_module.inertia_tensor_kg_m2 as Basis).is_equal_approx(Basis.from_scale(crew.physical_inertia_kg_m2)):
            return invalid
    model.energy_j = float(state.energy_j)
    model.command.assist = bool(state.assist)
    model.stop()
    model.last_sequence = int(state.last_sequence)
    model.last_tick = int(state.last_tick)
    return {"valid": true, "model": model, "occupant_id": occupant_id,
        "crew_payload": crew, "applied_transactions": transactions}


static func _record_number_matches(actual: Variant, expected: float) -> bool:
    if not _number(actual) or not is_finite(expected) or expected <= 0.0:
        return false
    # Native Basis/Vector storage in the official single-precision builds is
    # float32. Compare physical quantities relative to their own SI magnitude.
    var tolerance: float = maxf(0.000000001, absf(expected) * 8.0 * 1.1920928955078125e-7)
    return absf(float(actual) - expected) <= tolerance

static func validate_physical_record(record: Dictionary, dimensions: int) -> bool:
    # The coordinator calls this before importing or writing any body property.
    # An adapter-owned module model and an unrelated positive outer body mass
    # are not one coherent physical state.
    if record.get("physics_domain") != ("2d" if dimensions == 2 else "3d"):
        return false
    var persistent: Variant = record.get("state")
    if not persistent is Dictionary or not persistent.get("adapter") is Dictionary or not persistent.get("physical_inertia") is Dictionary:
        return false
    var decoded: Dictionary = unpack(persistent.adapter)
    if not bool(decoded.valid):
        return false
    if not decoded.crew_payload.is_empty() and int(decoded.crew_payload.dimensions) != dimensions:
        return false
    var properties: Dictionary = decoded.model.mass_properties
    if not _record_number_matches(record.get("mass_kg"), float(properties.mass_kg)):
        return false
    var physical: Dictionary = persistent.physical_inertia
    var supplied_value: Variant = CREW.vector(physical.get("diagonal_kg_m2"))
    if supplied_value == null:
        return false
    var supplied: Vector3 = supplied_value
    if supplied.x < 0.0 or supplied.y < 0.0 or supplied.z <= 0.0:
        return false
    var expected: Vector3 = properties.principal_inertia_kg_m2
    if dimensions == 2:
        expected.z = (properties.tensor_kg_m2 as Basis).z.z
    if not _record_number_matches(supplied.z, expected.z):
        return false
    if physical.has("planar_z_kg_m2") and not _record_number_matches(physical.planar_z_kg_m2, expected.z):
        return false
    if dimensions == 3:
        # A true planar source may only carry Izz. The volumetric factory owns
        # the missing positive X/Y moments, matching body_adapter's fill policy.
        if supplied.x > 0.0 and not _record_number_matches(supplied.x, expected.x):
            return false
        if supplied.y > 0.0 and not _record_number_matches(supplied.y, expected.y):
            return false
    # COM is derived from validated modules on import. The outer foundation
    # schema carries no independent COM field that may override that result.
    return true
