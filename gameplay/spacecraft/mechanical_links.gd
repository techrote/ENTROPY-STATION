extends Node
## Real backend constraints for docking; force-paired, tension-only winch links.
## Runtime object references remain here and are never written to persistent IDs.

var docks: Dictionary = {}
var tows: Dictionary = {}
var receipts: Array[Dictionary] = []
var _next_tow: int = 1

func request_dock(ship: Node, anchor: Node, options: Dictionary = {}) -> Dictionary:
    if not is_instance_valid(ship) or not is_instance_valid(anchor) or not ship.is_inside_tree() or not anchor.is_inside_tree():
        return _receipt(false, "missing_body")
    if docks.has(ship.get_instance_id()):
        return _receipt(false, "already_docked")
    var is_3d: bool = ship is RigidBody3D and anchor is PhysicsBody3D
    var is_2d: bool = ship is RigidBody2D and anchor is PhysicsBody2D
    if not is_3d and not is_2d:
        return _receipt(false, "domain_mismatch")
    if ship == anchor:
        return _receipt(false, "self_dock")
    if not _authority(ship):
        return _receipt(false, "not_authoritative")
    if not options.get("ship_port_m", Vector3.ZERO) is Vector3 or not options.get("anchor_port_m", Vector3.ZERO) is Vector3:
        return _receipt(false, "invalid_port_type")
    for key in ["max_distance_m", "max_relative_speed_m_s", "max_angle_rad"]:
        var value: Variant = options.get(key, 1.0)
        if not (value is int or value is float) or not is_finite(float(value)) or float(value) < 0.0:
            return _receipt(false, "invalid_capture_limit")
    var ship_port: Vector3 = options.get("ship_port_m", Vector3.ZERO)
    var anchor_port: Vector3 = options.get("anchor_port_m", Vector3.ZERO)
    if not ship_port.is_finite() or not anchor_port.is_finite():
        return _receipt(false, "nonfinite_port")
    var ship_point: Vector3 = _point(ship, ship_port)
    var anchor_point: Vector3 = _point(anchor, anchor_port)
    var relative_speed: float = (_velocity(ship, ship_port) - _velocity(anchor, anchor_port)).length()
    var distance: float = ship_point.distance_to(anchor_point)
    var ship_basis: Basis = _basis(ship)
    var anchor_basis: Basis = _basis(anchor)
    var angle: float = ship_basis.get_rotation_quaternion().angle_to(anchor_basis.get_rotation_quaternion())
    if not is_finite(distance) or not is_finite(relative_speed) or not is_finite(angle):
        return _receipt(false, "nonfinite_approach")
    if distance > float(options.get("max_distance_m", 1.25)):
        return _receipt(false, "outside_capture_radius", {"distance_m": distance})
    if relative_speed > float(options.get("max_relative_speed_m_s", 1.2)):
        return _receipt(false, "approach_too_fast", {"relative_speed_m_s": relative_speed})
    if angle > float(options.get("max_angle_rad", 0.4)):
        return _receipt(false, "misaligned", {"angle_rad": angle})
    var joint: Node
    if is_3d:
        var fixed := Generic6DOFJoint3D.new()
        add_child(fixed)
        fixed.global_transform = Transform3D(anchor_basis, (ship_point + anchor_point) * 0.5)
        for axis in range(3):
            var suffix: String = ["x", "y", "z"][axis]
            fixed.call("set_flag_" + suffix, Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
            fixed.call("set_flag_" + suffix, Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
            fixed.call("set_param_" + suffix, Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
            fixed.call("set_param_" + suffix, Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
            fixed.call("set_param_" + suffix, Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, 0.0)
            fixed.call("set_param_" + suffix, Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, 0.0)
        fixed.node_a = fixed.get_path_to(ship)
        fixed.node_b = fixed.get_path_to(anchor)
        fixed.exclude_nodes_from_collision = true
        joint = fixed
    else:
        var pin := PinJoint2D.new()
        add_child(pin)
        pin.global_position = Vector2((ship_point.x + anchor_point.x) * 32.0, -(ship_point.y + anchor_point.y) * 32.0)
        pin.angular_limit_enabled = true
        pin.angular_limit_lower = 0.0
        pin.angular_limit_upper = 0.0
        pin.node_a = pin.get_path_to(ship)
        pin.node_b = pin.get_path_to(anchor)
        pin.disable_collision = true
        joint = pin
    if _has_property(ship, "docked"):
        ship.set("docked", true)
    var entry: Dictionary = {"ship": weakref(ship), "anchor": weakref(anchor), "joint": joint,
        "generation": _generation(ship), "anchor_generation": _generation(anchor),
        "entity_id": _entity_id(ship), "anchor_id": _entity_id(anchor)}
    docks[ship.get_instance_id()] = entry
    for body in [ship, anchor]:
        var refresh: Callable = _refresh_body_joints.bind(body)
        if body.has_signal("mass_frame_changed") and not body.is_connected("mass_frame_changed", refresh):
            body.connect("mass_frame_changed", refresh)
    return _receipt(true, "physical_joint_created", {"entity_id": entry.entity_id, "anchor_id": entry.anchor_id,
        "distance_m": distance, "relative_speed_m_s": relative_speed, "angle_rad": angle, "generation": entry.generation})

func _refresh_body_joints(body: Node) -> void:
    # Body-local constraint frames change when a spacecraft adopts new principal
    # axes. Recreate the real joint at its existing world transform. Clearing a
    # node path first leaked a RapierJointBase in the retained adverse fixture.
    for key in docks.keys():
        var entry: Dictionary = docks[key]
        var ship: Node = entry.ship.get_ref()
        var anchor: Node = entry.anchor.get_ref()
        if not is_instance_valid(ship) or not is_instance_valid(anchor) or (body != ship and body != anchor):
            continue
        var previous: Node = entry.joint
        if not is_instance_valid(previous):
            continue
        var replacement: Node = previous.duplicate(0)
        previous.free()
        add_child(replacement)
        replacement.set("node_a", replacement.get_path_to(ship))
        replacement.set("node_b", replacement.get_path_to(anchor))
        entry.joint = replacement

func release_dock(ship: Node) -> Dictionary:
    if not is_instance_valid(ship) or not docks.has(ship.get_instance_id()):
        return _receipt(false, "not_docked")
    var entry: Dictionary = docks[ship.get_instance_id()]
    if is_instance_valid(entry.joint):
        entry.joint.queue_free()
    docks.erase(ship.get_instance_id())
    if _has_property(ship, "docked"):
        ship.set("docked", false)
    return _receipt(true, "dock_released", {"entity_id": _entity_id(ship), "generation": _generation(ship)})

func guidance(ship: Node, anchor: Node, options: Dictionary = {}) -> Dictionary:
    var source: Vector3 = _point(ship, options.get("ship_port_m", Vector3.ZERO))
    var target: Vector3 = _point(anchor, options.get("anchor_port_m", Vector3.ZERO))
    var delta: Vector3 = target - source
    var relative_velocity: Vector3 = _velocity(ship, options.get("ship_port_m", Vector3.ZERO)) - _velocity(anchor, options.get("anchor_port_m", Vector3.ZERO))
    return {"offset_m": delta, "distance_m": delta.length(), "closing_speed_m_s": relative_velocity.dot(delta.normalized()),
        "relative_speed_m_s": relative_velocity.length(), "alignment_rad": _basis(ship).get_rotation_quaternion().angle_to(_basis(anchor).get_rotation_quaternion()),
        "suggested_velocity_m_s": delta.limit_length(3.0)}

func attach_tow(ship: Node, cargo: Node, ship_local_anchor: Vector3 = Vector3.ZERO, cargo_local_anchor: Vector3 = Vector3.ZERO, length_m: float = 6.0, options: Dictionary = {}) -> Dictionary:
    if not is_instance_valid(ship) or not is_instance_valid(cargo) or ship == cargo:
        return _receipt(false, "invalid_tow_bodies")
    if not ((ship is RigidBody3D and cargo is RigidBody3D) or (ship is RigidBody2D and cargo is RigidBody2D)):
        return _receipt(false, "tow_domain_mismatch")
    if not _authority(ship) or not _authority(cargo):
        return _receipt(false, "not_authoritative")
    if not is_finite(length_m) or length_m < 0.5 or not ship_local_anchor.is_finite() or not cargo_local_anchor.is_finite():
        return _receipt(false, "invalid_tow_geometry")
    for key in ["stiffness_n_m", "damping_n_s_m", "break_force_n"]:
        var coefficient: Variant = options.get(key, 1.0)
        if not (coefficient is int or coefficient is float) or not is_finite(float(coefficient)) or float(coefficient) < 0.0 or (key != "damping_n_s_m" and float(coefficient) == 0.0):
            return _receipt(false, "invalid_tow_coefficient")
    var tow_id: String = "tow:%d" % _next_tow
    _next_tow += 1
    tows[tow_id] = {"ship": weakref(ship), "cargo": weakref(cargo), "ship_anchor": ship_local_anchor, "cargo_anchor": cargo_local_anchor,
        "length_m": length_m, "stiffness_n_m": float(options.get("stiffness_n_m", 1800.0)),
        "damping_n_s_m": float(options.get("damping_n_s_m", 600.0)), "break_force_n": float(options.get("break_force_n", 18000.0)),
        "tension_n": 0.0, "work_j": 0.0, "generation": _generation(ship), "cargo_generation": _generation(cargo)}
    _mark_link(ship, 1)
    _mark_link(cargo, 1)
    return _receipt(true, "tow_attached", {"tow_id": tow_id, "ship_id": _entity_id(ship), "cargo_id": _entity_id(cargo)})

func release_tow(tow_id: String) -> Dictionary:
    if not tows.has(tow_id):
        return _receipt(false, "missing_tow")
    _unmark_tow(tows[tow_id])
    tows.erase(tow_id)
    return _receipt(true, "tow_released", {"tow_id": tow_id})

func reel_tow(tow_id: String, length_change_m: float) -> Dictionary:
    if not tows.has(tow_id) or not is_finite(length_change_m):
        return _receipt(false, "invalid_winch_command")
    var tow: Dictionary = tows[tow_id]
    var old_length: float = tow.length_m
    tow.length_m = clampf(old_length + clampf(length_change_m, -0.25, 0.25), 0.5, 100.0)
    var work: float = maxf(0.0, old_length - float(tow.length_m)) * float(tow.tension_n)
    tow.work_j += work
    return _receipt(true, "winch_adjusted", {"tow_id": tow_id, "length_m": tow.length_m, "external_winch_work_j": work})

func _physics_process(_delta: float) -> void:
    for key in docks.keys():
        var entry: Dictionary = docks[key]
        var ship: Node = entry.ship.get_ref()
        var anchor: Node = entry.anchor.get_ref()
        if not is_instance_valid(ship) or not is_instance_valid(anchor) or _generation(ship) != int(entry.generation) or _generation(anchor) != int(entry.anchor_generation) or not _authority(ship):
            if is_instance_valid(entry.joint):
                entry.joint.queue_free()
            if is_instance_valid(ship) and _has_property(ship, "docked"):
                ship.set("docked", false)
            docks.erase(key)
            _receipt(false, "dock_invalidated_by_lifecycle", {"entity_id": entry.entity_id})
    for tow_id in tows.keys():
        var tow: Dictionary = tows[tow_id]
        var ship: Node = tow.ship.get_ref()
        var cargo: Node = tow.cargo.get_ref()
        if not is_instance_valid(ship) or not is_instance_valid(cargo) or _generation(ship) != int(tow.generation) or _generation(cargo) != int(tow.cargo_generation) or not _authority(ship) or not _authority(cargo):
            _unmark_tow(tow)
            tows.erase(tow_id)
            _receipt(false, "tow_invalidated_by_lifecycle", {"tow_id": tow_id})
            continue
        var source: Vector3 = _point(ship, tow.ship_anchor)
        var target: Vector3 = _point(cargo, tow.cargo_anchor)
        var delta: Vector3 = target - source
        var distance: float = delta.length()
        var extension: float = maxf(0.0, distance - float(tow.length_m))
        tow.tension_n = 0.0
        if extension <= 0.0 or distance < 0.00001:
            continue
        var normal: Vector3 = delta / distance
        var speed: float = (_velocity(cargo, tow.cargo_anchor) - _velocity(ship, tow.ship_anchor)).dot(normal)
        var tension: float = maxf(0.0, extension * float(tow.stiffness_n_m) + speed * float(tow.damping_n_s_m))
        if tension > float(tow.break_force_n):
            _unmark_tow(tow)
            tows.erase(tow_id)
            _receipt(false, "tow_overload", {"tow_id": tow_id, "tension_n": tension})
            continue
        tow.tension_n = tension
        _force_at(ship, normal * tension, source)
        _force_at(cargo, -normal * tension, target)

func _exit_tree() -> void:
    for entry in docks.values():
        var ship: Node = entry.ship.get_ref()
        if is_instance_valid(ship) and _has_property(ship, "docked"):
            ship.set("docked", false)
    docks.clear()
    for tow in tows.values():
        _unmark_tow(tow)
    tows.clear()

static func _point(body: Node, local_point: Vector3) -> Vector3:
    if body.has_method("hull_point_to_world"):
        return body.call("hull_point_to_world", local_point)
    if body is Node3D:
        return body.global_position + body.global_basis * local_point
    var canvas: Vector2 = body.to_global(Vector2(local_point.x, -local_point.y) * 64.0)
    return Vector3(canvas.x / 64.0, -canvas.y / 64.0, 0.0)

static func _velocity(body: Node, local_point: Vector3) -> Vector3:
    if body.has_method("velocity_at_hull_point"):
        return body.call("velocity_at_hull_point", local_point)
    if body is RigidBody3D:
        var offset: Vector3 = body.global_basis * local_point - body.global_basis * body.center_of_mass
        return body.linear_velocity + body.angular_velocity.cross(offset)
    if body is RigidBody2D:
        var velocity := Vector3(body.linear_velocity.x / 64.0, -body.linear_velocity.y / 64.0, 0)
        var com_m := Vector3(body.center_of_mass.x / 64.0, -body.center_of_mass.y / 64.0, 0.0)
        var offset: Vector3 = _point(body, local_point) - _point(body, com_m)
        return velocity + Vector3(0, 0, -body.angular_velocity).cross(offset)
    return Vector3.ZERO

static func _basis(body: Node) -> Basis:
    if body.has_method("hull_basis"):
        return body.call("hull_basis")
    if body is Node3D:
        return body.global_basis.orthonormalized()
    return Basis(Vector3(0, 0, 1), -body.global_rotation)

static func _force_at(body: Node, force: Vector3, point: Vector3) -> void:
    if body is RigidBody3D:
        body.apply_force(force, point - body.global_position)
    else:
        var origin := Vector3(body.global_position.x / 64.0, -body.global_position.y / 64.0, 0.0)
        var offset: Vector3 = point - origin
        body.apply_force(Vector2(force.x, -force.y) * 64.0, Vector2(offset.x, -offset.y) * 64.0)

static func _has_property(body: Object, property: String) -> bool:
    for item in body.get_property_list():
        if str(item.name) == property:
            return true
    return false

static func _generation(body: Object) -> int:
    return int(body.get("generation")) if _has_property(body, "generation") else 0

static func _entity_id(body: Object) -> String:
    return str(body.get("entity_id")) if _has_property(body, "entity_id") else str(body.get_instance_id())

static func _authority(body: Object) -> bool:
    return bool(body.get("authoritative")) if _has_property(body, "authoritative") else true

func _receipt(accepted: bool, reason: String, details: Dictionary = {}) -> Dictionary:
    var result: Dictionary = details.duplicate(true)
    result.accepted = accepted
    result.reason = reason
    receipts.append(result.duplicate(true))
    if receipts.size() > 4096:
        receipts.pop_front()
    return result

static func _mark_link(body: Node, change: int) -> void:
    if is_instance_valid(body):
        body.set_meta("es_mechanical_links", maxi(0, int(body.get_meta("es_mechanical_links", 0)) + change))

static func _unmark_tow(tow: Dictionary) -> void:
    _mark_link(tow.ship.get_ref(), -1)
    _mark_link(tow.cargo.get_ref(), -1)
