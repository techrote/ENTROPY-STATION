extends RefCounted
## Original physical crew capture/separation. Recovered implementation; requalify.
const EPS: float = 0.00001

static func vector(value: Variant) -> Variant:
    if value is Vector3:
        return value if value.is_finite() else null
    if value is Array and value.size() == 3:
        for n in value:
            if not (n is int or n is float) or not is_finite(float(n)):
                return null
        return Vector3(value[0], value[1], value[2])
    return null

static func orientation(value: Variant) -> Variant:
    var q: Quaternion
    if value is Quaternion:
        q = value
    elif value is Array and value.size() == 4:
        for n in value:
            if not (n is int or n is float) or not is_finite(float(n)):
                return null
        q = Quaternion(value[0], value[1], value[2], value[3])
    else:
        return null
    if not q.is_finite() or q.length_squared() < EPS:
        return null
    return q.normalized()

static func read(actor_id: String, actor_state: Dictionary, default_position: Vector3,
        default_velocity: Vector3, default_orientation: Quaternion, dimensions: int,
        default_spin: Vector3 = Vector3.ZERO) -> Dictionary:
    var mass_value: float = 100.0
    var position_value: Variant = default_position
    var velocity_value: Variant = default_velocity
    var spin_value: Variant = default_spin
    var orientation_value: Variant = default_orientation
    var inertia_value: Variant = Vector3(29.56, 5.12, 29.56) if dimensions == 3 else Vector3(0, 0, 30.4133333333)
    if not actor_state.is_empty():
        if str(actor_state.get("entity_id", "")) != actor_id:
            return {"valid": false, "reason": "crew_identity_mismatch"}
        var supplied_mass: Variant = actor_state.get("mass_kg")
        if not (supplied_mass is int or supplied_mass is float):
            return {"valid": false, "reason": "invalid_crew_mass"}
        mass_value = float(supplied_mass)
        var pose: Variant = actor_state.get("pose_m")
        var state: Variant = actor_state.get("state", {})
        if not pose is Dictionary or not state is Dictionary:
            return {"valid": false, "reason": "invalid_crew_pose"}
        # Current crew capture treats pose origin as the actor COM and does not
        # carry compact collision geometry. Refuse explicit unsupported geometry
        # before either vessel adapter stages occupancy or recomputes its mass.
        if state.has("physical_geometry"):
            var geometry: Variant = state.physical_geometry
            if not geometry is Dictionary:
                return {"valid": false, "reason": "invalid_crew_geometry"}
            if not geometry.get("status") is String or geometry.status != "standing_settled":
                return {"valid": false, "reason": "crew_geometry_not_represented"}
            var height: Variant = geometry.get("height_m")
            var com: Variant = vector(geometry.get("com_local_m"))
            if not (height is int or height is float) or not is_finite(float(height)) or float(height) <= 0.0 or com == null:
                return {"valid": false, "reason": "invalid_crew_geometry"}
            if (com as Vector3).length() > EPS:
                return {"valid": false, "reason": "crew_geometry_not_represented"}
        position_value = vector(pose.get("position_xyz"))
        orientation_value = orientation(pose.get("quaternion_xyzw"))
        velocity_value = vector(actor_state.get("linear_velocity_m_s"))
        spin_value = vector(actor_state.get("angular_velocity_rad_s"))
        inertia_value = vector(state.get("physical_inertia_kg_m2"))
    if not is_finite(mass_value) or mass_value <= 0.0:
        return {"valid": false, "reason": "invalid_crew_mass"}
    if position_value == null or velocity_value == null or spin_value == null or orientation_value == null or inertia_value == null:
        return {"valid": false, "reason": "invalid_crew_physical_state"}
    var p: Vector3 = position_value
    var v: Vector3 = velocity_value
    var w: Vector3 = spin_value
    var q: Quaternion = orientation_value
    var i: Vector3 = inertia_value
    if not p.is_finite() or not v.is_finite() or not w.is_finite() or not q.is_finite() or not i.is_finite() or minf(i.x, minf(i.y, i.z)) < 0.0:
        return {"valid": false, "reason": "nonfinite_or_negative_crew_inertia"}
    if dimensions == 2:
        if absf(p.z) + absf(v.z) + absf(w.x) + absf(w.y) + absf(q.x) + absf(q.y) > EPS or i.z <= 0.0:
            return {"valid": false, "reason": "nonplanar_crew_state"}
    elif minf(i.x, minf(i.y, i.z)) <= 0.0:
        return {"valid": false, "reason": "invalid_volumetric_crew_inertia"}
    return {"valid": true, "reason": "validated", "actor_id": actor_id, "mass_kg": mass_value,
        "position_m": p, "velocity_m_s": v, "angular_velocity_rad_s": w,
        "orientation": q, "physical_inertia_kg_m2": i, "dimensions": dimensions}

static func module_for(crew: Dictionary, seat_m: Vector3) -> Dictionary:
    return {"id": "crew:" + str(crew.actor_id), "kind": "crew", "mass_kg": float(crew.mass_kg),
        "position_m": seat_m, "size_m": Vector3(0.64, 1.8, 0.64),
        "inertia_tensor_kg_m2": Basis.from_scale(crew.physical_inertia_kg_m2)}

static func world_tensor(properties: Dictionary, frame: Basis) -> Basis:
    return frame * (properties.tensor_kg_m2 as Basis) * frame.transposed()

static func spin_for(tensor: Basis, momentum: Vector3, dimensions: int) -> Vector3:
    if dimensions == 2:
        return Vector3(0, 0, momentum.z / tensor.z.z)
    return tensor.inverse() * momentum

static func kinetic(mass_value: float, velocity: Vector3, tensor: Basis, spin: Vector3) -> float:
    return 0.5 * mass_value * velocity.length_squared() + 0.5 * spin.dot(tensor * spin)

static func merge(old_properties: Dictionary, new_properties: Dictionary, frame: Basis,
        origin: Vector3, velocity: Vector3, spin: Vector3, crew: Dictionary, dimensions: int) -> Dictionary:
    var old_mass: float = old_properties.mass_kg
    var new_mass: float = new_properties.mass_kg
    var crew_mass: float = crew.mass_kg
    var old_com: Vector3 = origin + frame * (old_properties.center_of_mass_m as Vector3)
    var new_com: Vector3 = origin + frame * (new_properties.center_of_mass_m as Vector3)
    var old_tensor: Basis = world_tensor(old_properties, frame)
    var new_tensor: Basis = world_tensor(new_properties, frame)
    var incoming_frame := Basis(crew.orientation)
    var incoming_tensor: Basis = incoming_frame * Basis.from_scale(crew.physical_inertia_kg_m2) * incoming_frame.transposed()
    var old_p: Vector3 = velocity * old_mass
    var incoming_p: Vector3 = (crew.velocity_m_s as Vector3) * crew_mass
    var p: Vector3 = old_p + incoming_p
    var h: Vector3 = old_tensor * spin + (old_com - new_com).cross(old_p)
    h += incoming_tensor * (crew.angular_velocity_rad_s as Vector3) + ((crew.position_m as Vector3) - new_com).cross(incoming_p)
    var merged_v: Vector3 = p / new_mass
    var merged_w: Vector3 = spin_for(new_tensor, h, dimensions)
    var before: float = kinetic(old_mass, velocity, old_tensor, spin) + kinetic(crew_mass, crew.velocity_m_s, incoming_tensor, crew.angular_velocity_rad_s)
    var after: float = kinetic(new_mass, merged_v, new_tensor, merged_w)
    return {"linear_velocity_m_s": merged_v, "angular_velocity_rad_s": merged_w,
        "linear_momentum_kg_m_s": p, "angular_momentum_about_com_kg_m2_s": h,
        "capture_energy_change_j": after - before, "capture_work_supplied_j": maxf(0.0, after - before),
        "capture_energy_lost_j": maxf(0.0, before - after), "momentum_reference": "combined_center_of_mass"}

static func separate(combined: Dictionary, remaining: Dictionary, frame: Basis,
        origin: Vector3, velocity: Vector3, spin: Vector3, crew: Dictionary,
        departure_point_m: Vector3, dimensions: int) -> Dictionary:
    var all_mass: float = combined.mass_kg
    var remaining_mass: float = remaining.mass_kg
    var crew_mass: float = crew.mass_kg
    var all_com: Vector3 = origin + frame * (combined.center_of_mass_m as Vector3)
    var remaining_com: Vector3 = origin + frame * (remaining.center_of_mass_m as Vector3)
    var position_value: Vector3 = origin + frame * departure_point_m
    var departure_v: Vector3 = velocity + spin.cross(position_value - all_com)
    var departure_w: Vector3 = spin
    var all_tensor: Basis = world_tensor(combined, frame)
    var remaining_tensor: Basis = world_tensor(remaining, frame)
    var crew_tensor: Basis = frame * Basis.from_scale(crew.physical_inertia_kg_m2) * frame.transposed()
    var all_p: Vector3 = velocity * all_mass
    var outgoing_p: Vector3 = departure_v * crew_mass
    var remaining_p: Vector3 = all_p - outgoing_p
    var all_h: Vector3 = all_tensor * spin + all_com.cross(all_p)
    var outgoing_h: Vector3 = crew_tensor * departure_w + position_value.cross(outgoing_p)
    var remaining_h: Vector3 = all_h - outgoing_h - remaining_com.cross(remaining_p)
    var remaining_v: Vector3 = remaining_p / remaining_mass
    var remaining_w: Vector3 = spin_for(remaining_tensor, remaining_h, dimensions)
    var before: float = kinetic(all_mass, velocity, all_tensor, spin)
    var after: float = kinetic(remaining_mass, remaining_v, remaining_tensor, remaining_w) + kinetic(crew_mass, departure_v, crew_tensor, departure_w)
    return {"position_m": position_value, "linear_velocity_m_s": departure_v,
        "angular_velocity_rad_s": departure_w, "orientation": frame.get_rotation_quaternion(),
        "remaining_linear_velocity_m_s": remaining_v, "remaining_angular_velocity_rad_s": remaining_w,
        "crew_mass_kg": crew_mass, "linear_momentum_kg_m_s": all_p,
        "angular_momentum_about_world_origin_kg_m2_s": all_h, "separation_energy_change_j": after - before,
        "separation_work_supplied_j": maxf(0.0, after - before), "separation_energy_lost_j": maxf(0.0, before - after)}
