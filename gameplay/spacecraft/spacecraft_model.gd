extends RefCounted
## Original constrained thrust allocation and full mass-property calculation.
## No atmospheric, cellular or terrain-sampling dependencies.

const DEFINITIONS = preload("res://gameplay/spacecraft/spacecraft_definition.gd")
var definition: Dictionary = {}
var mass_properties: Dictionary = {}
var energy_j: float = 0.0
var throttles: PackedFloat64Array = PackedFloat64Array()
var command: Dictionary = {"translation": Vector3.ZERO, "rotation": Vector3.ZERO, "assist": true, "brake": false}
var last_result: Dictionary = {}
var last_sequence: int = -1
var last_tick: int = -1
# Geometry/norms only: force targets, spool response and energy remain live.
var _allocation_cache: Dictionary = {}
var allocation_cache_rebuild_count: int = 0

func configure(vessel_id: String) -> bool:
    definition = DEFINITIONS.make(vessel_id)
    if not DEFINITIONS.validate(definition).is_empty():
        return false
    _allocation_cache.clear()
    allocation_cache_rebuild_count = 0
    energy_j = definition.energy_capacity_j
    mass_properties = calculate_mass_properties(definition.modules)
    throttles.resize(definition.thrusters.size())
    throttles.fill(0.0)
    command.assist = definition.default_assist
    return true

func submit(input: Dictionary, generation: int) -> Dictionary:
    # Runtime fence tokens are strict integers. Persistent JSON decoders have
    # their own explicit normalization; command admission must never truncate.
    for field in ["generation", "sequence", "tick"]:
        if not input.get(field) is int:
            return {"accepted": false, "reason": "invalid_command_fence", "field": field}
    if input.generation != generation:
        return {"accepted": false, "reason": "stale_generation"}
    var sequence: int = input.sequence
    var tick: int = input.tick
    if sequence <= last_sequence:
        return {"accepted": false, "reason": "duplicate_or_out_of_order"}
    if tick < last_tick or tick < 0:
        return {"accepted": false, "reason": "stale_tick"}
    for field in ["translation", "rotation"]:
        if not input.get(field, Vector3.ZERO) is Vector3:
            return {"accepted": false, "reason": "invalid_command_vector", "field": field}
    for field in ["assist", "brake"]:
        if input.has(field) and not input[field] is bool:
            return {"accepted": false, "reason": "invalid_command_mode", "field": field}
    var translation: Vector3 = input.get("translation", Vector3.ZERO)
    var rotation: Vector3 = input.get("rotation", Vector3.ZERO)
    if not translation.is_finite() or not rotation.is_finite():
        return {"accepted": false, "reason": "nonfinite_command"}
    command = {"translation": translation.limit_length(1.0), "rotation": rotation.limit_length(1.0),
        "assist": bool(input.get("assist", command.assist)), "brake": bool(input.get("brake", false))}
    last_sequence = sequence
    last_tick = tick
    return {"accepted": true, "reason": "accepted", "sequence": sequence}

func stop() -> void:
    command.translation = Vector3.ZERO
    command.rotation = Vector3.ZERO
    command.brake = false
    throttles.fill(0.0)

func set_thruster_enabled(component_id: String, enabled: bool) -> bool:
    for i in range(definition.thrusters.size()):
        if definition.thrusters[i].id == component_id:
            definition.thrusters[i].enabled = enabled
            if not enabled:
                throttles[i] = 0.0
            return true
    return false

func step(delta: float, hull_velocity_m_s: Vector3, hull_angular_velocity_rad_s: Vector3, dimensions: int = 3) -> Dictionary:
    if delta <= 0.0 or not is_finite(delta):
        return {"actuations": [], "force_n": Vector3.ZERO, "torque_nm": Vector3.ZERO, "energy_used_j": 0.0}
    var mass_value: float = mass_properties.mass_kg
    var translation: Vector3 = command.translation
    var rotation: Vector3 = command.rotation
    if dimensions == 2:
        translation.z = 0.0
        rotation.x = 0.0
        rotation.y = 0.0
    var force: Vector3
    var desired_angular_acceleration: Vector3
    var acceleration: Vector3 = definition.acceleration_m_s2
    if bool(command.assist) or bool(command.brake):
        var target_velocity: Vector3 = translation * float(definition.speed_m_s)
        if bool(command.brake):
            target_velocity = Vector3.ZERO
        force = (target_velocity - hull_velocity_m_s) * float(definition.velocity_gain_s) * mass_value
    else:
        force = Vector3(translation.x * acceleration.x, translation.y * acceleration.y, translation.z * acceleration.z) * mass_value
    var target_rate: Vector3 = rotation * float(definition.angular_speed_rad_s)
    if bool(command.assist) or bool(command.brake):
        desired_angular_acceleration = (target_rate - hull_angular_velocity_rad_s) * float(definition.angular_gain_s)
    else:
        desired_angular_acceleration = rotation * float(definition.angular_gain_s) * float(definition.angular_speed_rad_s)
    var inertia: Basis = mass_properties.tensor_kg_m2
    var torque: Vector3 = inertia * desired_angular_acceleration
    if dimensions == 2:
        force.z = 0.0
        torque.x = 0.0
        torque.y = 0.0
    var fractions: PackedFloat64Array = allocate(force, torque, dimensions)
    var actuations: Array[Dictionary] = []
    var required_energy: float = 0.0
    for i in range(definition.thrusters.size()):
        var nozzle: Dictionary = definition.thrusters[i]
        var response: float = maxf(float(nozzle.response_s), 0.001)
        throttles[i] = lerpf(throttles[i], fractions[i], 1.0 - exp(-delta / response))
        if not bool(nozzle.enabled) or (dimensions == 2 and absf(nozzle.direction.z) > 0.5):
            throttles[i] = 0.0
        required_energy += throttles[i] * float(nozzle.max_force_n) * float(nozzle.power_w_per_n) * delta
    var energy_scale: float = minf(1.0, energy_j / required_energy) if required_energy > 0.0 else 1.0
    var actual_force := Vector3.ZERO
    var actual_torque := Vector3.ZERO
    var com: Vector3 = mass_properties.center_of_mass_m
    for i in range(definition.thrusters.size()):
        var nozzle: Dictionary = definition.thrusters[i]
        var applied: Vector3 = nozzle.direction * (float(nozzle.max_force_n) * throttles[i] * energy_scale)
        if applied.length_squared() < 0.00000001:
            continue
        var local_torque: Vector3 = (nozzle.position_m - com).cross(applied)
        actual_force += applied
        actual_torque += local_torque
        actuations.append({"id": nozzle.id, "force_n": applied, "position_m": nozzle.position_m, "fraction": throttles[i] * energy_scale})
    var energy_used: float = minf(energy_j, required_energy)
    energy_j = maxf(0.0, energy_j - energy_used)
    last_result = {"actuations": actuations, "requested_force_n": force, "requested_torque_nm": torque,
        "force_n": actual_force, "torque_nm": actual_torque, "energy_used_j": energy_used,
        "residual_force_n": force - actual_force, "residual_torque_nm": torque - actual_torque}
    return last_result

func _allocation_layout(dimensions: int) -> Dictionary:
    var size: Vector3 = definition.size_m
    var com: Vector3 = mass_properties.center_of_mass_m
    var nozzles: Array = definition.thrusters
    if _allocation_cache.has(dimensions):
        var cached: Dictionary = _allocation_cache[dimensions]
        var previous: Array = cached.nozzles
        var matches: bool = cached["size"] == size and cached.com == com and previous.size() == nozzles.size()
        if matches:
            for i in range(nozzles.size()):
                var nozzle: Dictionary = nozzles[i]
                var row: Array = previous[i]
                if row[0] != nozzle.position_m or row[1] != nozzle.direction or row[2] != float(nozzle.max_force_n) or row[3] != bool(nozzle.enabled):
                    matches = false
                    break
        if matches:
            return cached
    # Public definitions can be changed by approved assembly/state restore and
    # component damage. Compare exact geometric dependencies rather than relying
    # on callers to remember an invalidation flag or on a hash with collisions.
    var arm: float = maxf(0.25, size.length() * 0.3)
    var columns: Array = []
    var snapshots: Array = []
    var norms := PackedFloat64Array()
    norms.resize(nozzles.size())
    for i in range(nozzles.size()):
        var nozzle: Dictionary = nozzles[i]
        var force: Vector3 = nozzle.direction * float(nozzle.max_force_n)
        var torque: Vector3 = (nozzle.position_m - com).cross(force) / arm
        if not bool(nozzle.enabled) or (dimensions == 2 and absf(force.z) > 0.1):
            force = Vector3.ZERO
            torque = Vector3.ZERO
        if dimensions == 2:
            force.z = 0.0
            torque.x = 0.0
            torque.y = 0.0
        var column: Array = [force.x, force.y, force.z, torque.x, torque.y, torque.z]
        columns.append(column)
        snapshots.append([nozzle.position_m, nozzle.direction, float(nozzle.max_force_n), bool(nozzle.enabled)])
        var norm_squared: float = 0.0
        for k in range(6):
            norm_squared += float(column[k]) * float(column[k])
        norms[i] = norm_squared
    var rebuilt: Dictionary = {"size": size, "com": com, "arm": arm,
        "columns": columns, "norm_squared": norms, "nozzles": snapshots}
    _allocation_cache[dimensions] = rebuilt
    allocation_cache_rebuild_count += 1
    return rebuilt

func allocate(target_force: Vector3, target_torque: Vector3, dimensions: int = 3) -> PackedFloat64Array:
    var layout: Dictionary = _allocation_layout(dimensions)
    var arm: float = layout.arm
    var columns: Array = layout.columns
    var norms: PackedFloat64Array = layout.norm_squared
    var solution := PackedFloat64Array()
    solution.resize(columns.size())
    solution.fill(0.0)
    # These are the original six float64 residuals. Scalars avoid repeated
    # Variant-array indexing; every product/add/subtract retains its old order.
    var r0: float = target_force.x
    var r1: float = target_force.y
    var r2: float = target_force.z
    var r3: float = target_torque.x / arm
    var r4: float = target_torque.y / arm
    var r5: float = target_torque.z / arm
    for sweep in range(20):
        for i in range(columns.size()):
            var column: Array = columns[i]
            var c0: float = column[0]
            var c1: float = column[1]
            var c2: float = column[2]
            var c3: float = column[3]
            var c4: float = column[4]
            var c5: float = column[5]
            var norm_squared: float = norms[i]
            var projection: float = 0.0
            projection += c0 * r0
            projection += c1 * r1
            projection += c2 * r2
            projection += c3 * r3
            projection += c4 * r4
            projection += c5 * r5
            if norm_squared < 0.000001:
                continue
            var next_value: float = clampf(solution[i] + projection / norm_squared, 0.0, 1.0)
            var difference: float = next_value - solution[i]
            solution[i] = next_value
            r0 -= c0 * difference
            r1 -= c1 * difference
            r2 -= c2 * difference
            r3 -= c3 * difference
            r4 -= c4 * difference
            r5 -= c5 * difference
    return solution

static func calculate_mass_properties(modules: Array) -> Dictionary:
    var total: float = 0.0
    var center := Vector3.ZERO
    for module in modules:
        total += float(module.mass_kg)
        center += (module.position_m as Vector3) * float(module.mass_kg)
    if total <= 0.0 or not is_finite(total) or not center.is_finite():
        return {}
    center /= total
    var xx: float = 0.0
    var yy: float = 0.0
    var zz: float = 0.0
    var xy: float = 0.0
    var xz: float = 0.0
    var yz: float = 0.0
    for module in modules:
        var m: float = module.mass_kg
        var s: Vector3 = module.size_m
        var r: Vector3 = module.position_m - center
        var own := Basis.from_scale(m * Vector3(s.y * s.y + s.z * s.z, s.x * s.x + s.z * s.z, s.x * s.x + s.y * s.y) / 12.0)
        if module.has("inertia_tensor_kg_m2"):
            if not DEFINITIONS.valid_inertia_tensor(module.inertia_tensor_kg_m2):
                return {}
            own = module.inertia_tensor_kg_m2
        xx += own.x.x + m * (r.y * r.y + r.z * r.z)
        yy += own.y.y + m * (r.x * r.x + r.z * r.z)
        zz += own.z.z + m * (r.x * r.x + r.y * r.y)
        xy += own.x.y - m * r.x * r.y
        xz += own.x.z - m * r.x * r.z
        yz += own.y.z - m * r.y * r.z
    var tensor := Basis(Vector3(xx, xy, xz), Vector3(xy, yy, yz), Vector3(xz, yz, zz))
    if not DEFINITIONS.valid_inertia_tensor(tensor):
        return {}
    var principal: Dictionary = diagonalize_symmetric(tensor)
    return {"mass_kg": total, "center_of_mass_m": center, "tensor_kg_m2": tensor,
        "principal_inertia_kg_m2": principal.diagonal, "principal_to_hull": principal.axes}

static func diagonalize_symmetric(tensor: Basis) -> Dictionary:
    var a: Array = [[tensor.x.x, tensor.y.x, tensor.z.x], [tensor.x.y, tensor.y.y, tensor.z.y], [tensor.x.z, tensor.y.z, tensor.z.z]]
    var v: Array = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]
    for iteration in range(24):
        var p: int = 0
        var q: int = 1
        var biggest: float = absf(a[0][1])
        for i in range(3):
            for j in range(i + 1, 3):
                if absf(a[i][j]) > biggest:
                    biggest = absf(a[i][j])
                    p = i
                    q = j
        if biggest < 0.000000001:
            break
        var tau: float = (float(a[q][q]) - float(a[p][p])) / (2.0 * float(a[p][q]))
        var t: float = (1.0 if tau >= 0.0 else -1.0) / (absf(tau) + sqrt(1.0 + tau * tau))
        var c: float = 1.0 / sqrt(1.0 + t * t)
        var s: float = t * c
        var apq: float = a[p][q]
        a[p][p] = float(a[p][p]) - t * apq
        a[q][q] = float(a[q][q]) + t * apq
        a[p][q] = 0.0
        a[q][p] = 0.0
        for k in range(3):
            if k != p and k != q:
                var akp: float = a[k][p]
                var akq: float = a[k][q]
                a[k][p] = c * akp - s * akq
                a[p][k] = a[k][p]
                a[k][q] = s * akp + c * akq
                a[q][k] = a[k][q]
            var vkp: float = v[k][p]
            var vkq: float = v[k][q]
            v[k][p] = c * vkp - s * vkq
            v[k][q] = s * vkp + c * vkq
    var axes := Basis(Vector3(v[0][0], v[1][0], v[2][0]), Vector3(v[0][1], v[1][1], v[2][1]), Vector3(v[0][2], v[1][2], v[2][2])).orthonormalized()
    if axes.determinant() < 0.0:
        axes.z = -axes.z
    return {"axes": axes, "diagonal": Vector3(a[0][0], a[1][1], a[2][2])}
