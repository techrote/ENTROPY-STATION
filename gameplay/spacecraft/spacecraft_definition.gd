extends RefCounted
## Original vacuum vessel definitions. All geometry and forces are in canonical SI.
## The bow is -Z; the planar adapter uses the canonical XY slice.

static func ids() -> Array[String]:
    return ["eva_rig", "utility_shuttle", "salvage_tug", "survey_cutter", "cargo_platform"]

static func make(vessel_id: String) -> Dictionary:
    var spec: Dictionary
    match vessel_id:
        "eva_rig":
            spec = {"title": "Personal EVA rig", "mass": 120.0, "size": Vector3(0.75, 1.8, 0.6), "accel": Vector3(1.6, 1.6, 2.2), "speed": 5.0, "rate": 1.1, "response": 0.08, "energy": 1200000.0, "assist": true, "color": Color(0.86, 0.83, 0.65)}
        "salvage_tug":
            spec = {"title": "Mule salvage tug", "mass": 7200.0, "size": Vector3(5.8, 3.0, 7.0), "accel": Vector3(1.4, 1.4, 2.2), "speed": 9.0, "rate": 0.42, "response": 0.42, "energy": 96000000.0, "assist": true, "color": Color(0.89, 0.57, 0.2)}
        "survey_cutter":
            spec = {"title": "Needle survey cutter", "mass": 1900.0, "size": Vector3(2.4, 1.6, 8.4), "accel": Vector3(1.3, 1.1, 8.5), "speed": 28.0, "rate": 0.7, "response": 0.17, "energy": 48000000.0, "assist": false, "color": Color(0.4, 0.74, 0.82)}
        "cargo_platform":
            spec = {"title": "Raft freight platform", "mass": 18000.0, "size": Vector3(10.0, 3.0, 12.0), "accel": Vector3(0.65, 0.55, 1.3), "speed": 7.0, "rate": 0.2, "response": 0.75, "energy": 180000000.0, "assist": true, "color": Color(0.58, 0.65, 0.55)}
        "utility_shuttle":
            spec = {"title": "Wren utility shuttle", "mass": 2400.0, "size": Vector3(3.6, 2.0, 5.4), "accel": Vector3(3.0, 3.0, 5.0), "speed": 12.0, "rate": 0.8, "response": 0.14, "energy": 36000000.0, "assist": true, "color": Color(0.67, 0.81, 0.77)}
        _:
            return {}
    var dry_mass: float = spec.mass
    var size: Vector3 = spec.size
    var half: Vector3 = size * 0.46
    var thrusters: Array[Dictionary] = []
    for axis in range(3):
        for sign_value in [-1.0, 1.0]:
            var direction := Vector3.ZERO
            direction[axis] = sign_value
            var axis_force: float = dry_mass * spec.accel[axis]
            if axis == 2 and sign_value > 0.0:
                axis_force *= 0.55
            var perpendicular_a: int = (axis + 1) % 3
            var perpendicular_b: int = (axis + 2) % 3
            for side_a in [-1.0, 1.0]:
                for side_b in [-1.0, 1.0]:
                    var position := Vector3.ZERO
                    position[axis] = -sign_value * half[axis]
                    position[perpendicular_a] = side_a * half[perpendicular_a]
                    position[perpendicular_b] = side_b * half[perpendicular_b]
                    thrusters.append({"id": "thruster:%d" % thrusters.size(), "position_m": position, "direction": direction,
                        "max_force_n": axis_force / 4.0, "response_s": spec.response, "power_w_per_n": 35.0, "enabled": true})
    return {
        "schema_version": 1, "vessel_id": vessel_id, "title": spec.title, "size_m": size,
        "modules": [{"id": "hull", "kind": "hull", "mass_kg": dry_mass, "position_m": Vector3.ZERO, "size_m": size}],
        "thrusters": thrusters, "acceleration_m_s2": spec.accel, "speed_m_s": spec.speed,
        "angular_speed_rad_s": spec.rate, "velocity_gain_s": 1.6, "angular_gain_s": 2.8,
        "energy_capacity_j": spec.energy, "default_assist": spec.assist, "color": spec.color,
        "docking_port_m": Vector3(0, 0, -size.z * 0.5), "boarding_point_m": Vector3(maxf(size.x * 0.7, size.x * 0.5 + 0.5), 0, 0),
        "tow_point_m": Vector3(0, 0, size.z * 0.5), "collision_layer": 4, "collision_mask": 15
    }

static func validate(definition: Dictionary) -> Array[String]:
    var errors: Array[String] = []
    if definition.is_empty():
        errors.append("unknown_vessel")
        return errors
    if definition.get("modules", []).is_empty():
        errors.append("missing_modules")
    var module_ids: Dictionary = {}
    for module in definition.get("modules", []):
        if not module is Dictionary or not module.get("position_m") is Vector3 or not module.get("size_m") is Vector3 or not (module.get("mass_kg") is float or module.get("mass_kg") is int):
            errors.append("invalid_module_types")
            continue
        if module.has("inertia_tensor_kg_m2") and not valid_inertia_tensor(module.inertia_tensor_kg_m2):
            errors.append("invalid_module_tensor")
        var mass_value: float = float(module.get("mass_kg", 0.0))
        var position: Vector3 = module.get("position_m", Vector3.ZERO)
        var size: Vector3 = module.get("size_m", Vector3.ZERO)
        if mass_value <= 0.0 or not is_finite(mass_value) or not position.is_finite() or not size.is_finite() or minf(size.x, minf(size.y, size.z)) <= 0.0:
            errors.append("invalid_module")
        var module_id: String = str(module.get("id", ""))
        if module_id.is_empty() or module_ids.has(module_id):
            errors.append("duplicate_or_empty_module")
        module_ids[module_id] = true
    var nozzle_ids: Dictionary = {}
    for nozzle in definition.get("thrusters", []):
        if not nozzle is Dictionary or not nozzle.get("direction") is Vector3 or not nozzle.get("position_m") is Vector3:
            errors.append("invalid_thruster_types")
            continue
        var force: float = float(nozzle.get("max_force_n", 0.0))
        var direction: Vector3 = nozzle.get("direction", Vector3.ZERO)
        var position: Vector3 = nozzle.get("position_m", Vector3.ZERO)
        var nozzle_id: String = str(nozzle.get("id", ""))
        if force <= 0.0 or not is_finite(force) or not position.is_finite() or not direction.is_finite() or absf(direction.length() - 1.0) > 0.00001:
            errors.append("invalid_thruster")
        if nozzle_ids.has(nozzle_id) or nozzle_id.is_empty():
            errors.append("duplicate_or_empty_thruster")
        nozzle_ids[nozzle_id] = true
    return errors

static func valid_inertia_tensor(value: Variant) -> bool:
    if not value is Basis:
        return false
    var tensor: Basis = value
    if not tensor.x.is_finite() or not tensor.y.is_finite() or not tensor.z.is_finite():
        return false
    var scale_value: float = maxf(1.0, maxf(tensor.x.length(), maxf(tensor.y.length(), tensor.z.length())))
    var tolerance: float = scale_value * 0.000001
    if absf(tensor.x.y - tensor.y.x) > tolerance or absf(tensor.x.z - tensor.z.x) > tolerance or absf(tensor.y.z - tensor.z.y) > tolerance:
        return false
    if minf(tensor.x.x, minf(tensor.y.y, tensor.z.z)) < 0.0:
        return false
    var minor_tolerance: float = tolerance * scale_value
    if tensor.x.x * tensor.y.y - tensor.x.y * tensor.y.x < -minor_tolerance or tensor.x.x * tensor.z.z - tensor.x.z * tensor.z.x < -minor_tolerance or tensor.y.y * tensor.z.z - tensor.y.z * tensor.z.y < -minor_tolerance:
        return false
    return is_finite(tensor.determinant()) and tensor.determinant() >= -minor_tolerance * scale_value
