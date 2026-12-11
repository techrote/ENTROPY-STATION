extends "res://gameplay/spacecraft/spacecraft_model.gd"
## Exact pre-cache allocator from spacecraft checkpoint 37cc5d7a4052ea79604e514092accedadc145bd1.
## Test-only oracle: no optimized implementation is shared with this override.

func allocate(target_force: Vector3, target_torque: Vector3, dimensions: int = 3) -> PackedFloat64Array:
    var arm: float = maxf(0.25, (definition.size_m as Vector3).length() * 0.3)
    var com: Vector3 = mass_properties.center_of_mass_m
    var columns: Array = []
    var solution := PackedFloat64Array()
    solution.resize(definition.thrusters.size())
    solution.fill(0.0)
    var residual: Array[float] = [target_force.x, target_force.y, target_force.z, target_torque.x / arm, target_torque.y / arm, target_torque.z / arm]
    for nozzle in definition.thrusters:
        var force: Vector3 = nozzle.direction * float(nozzle.max_force_n)
        var torque: Vector3 = (nozzle.position_m - com).cross(force) / arm
        if not bool(nozzle.enabled) or (dimensions == 2 and absf(force.z) > 0.1):
            force = Vector3.ZERO
            torque = Vector3.ZERO
        if dimensions == 2:
            force.z = 0.0
            torque.x = 0.0
            torque.y = 0.0
        columns.append([force.x, force.y, force.z, torque.x, torque.y, torque.z])
    # Bounded coordinate descent solves a nonnegative six-axis allocation.
    # It retains physical lever arms and saturates rather than inventing torque.
    for sweep in range(20):
        for i in range(columns.size()):
            var column: Array = columns[i]
            var norm_squared: float = 0.0
            var projection: float = 0.0
            for k in range(6):
                norm_squared += float(column[k]) * float(column[k])
                projection += float(column[k]) * residual[k]
            if norm_squared < 0.000001:
                continue
            var next_value: float = clampf(solution[i] + projection / norm_squared, 0.0, 1.0)
            var difference: float = next_value - solution[i]
            solution[i] = next_value
            for k in range(6):
                residual[k] -= float(column[k]) * difference
    return solution

