extends RigidBody3D
## Volumetric adapter for the same suit and equipment identity as astronaut_2d.
## ISOLATED EXPERIMENT: paired support forces in pre-solve Node callback.
const Session = preload("res://gameplay/actors/actor_session.gd")
var _pending_support_exchange: Dictionary = {}
var support_exchange_node_lag_m: float = 0.0
var support_exchange_inertia_error: float = 0.0
var support_exchange_unclosed_angular_impulse := Vector3.ZERO
var support_exchange_missing_direct_states: int = 0
var support_exchange_phase_trace: Array[Dictionary] = []
var _support_diagnostic_origin := Vector3.ZERO
var _support_diagnostic_origin_valid: bool = false
var support_exchange_sample_count: int = 0
var support_exchange_max_delay_ticks: int = 0
var entity_id: String = "astronaut:unassigned"
var sector_id: String = "physical:exterior"
var generation: int = 0
var authority_active: bool = true
var session = Session.new()
var gravity_m_s2 := Vector3.ZERO
var magnetic: bool = false
var grounded: bool = false
var climbing: bool = false
var support_normal := Vector3.UP
var support_distance_m: float = 0.9
var support_velocity_m_s := Vector3.ZERO
var support_angular_velocity_rad_s := Vector3.ZERO
var last_plan: Dictionary = {}
var last_tether: Dictionary = {}
var _support: Dictionary = {}
var _magnetic_hold_body: WeakRef
var _magnetic_hold_local_m := Vector3.ZERO
var _tether_anchor: WeakRef
var _tether_local_m := Vector3.ZERO
var _grabbed: WeakRef
var _grab_local_m := Vector3.ZERO
var _shape: CapsuleShape3D
var _collision: CollisionShape3D
var _visual: Node3D
var _height_m: float = 1.8
var _configured: bool = false
var _saved_layer: int = 2
var _saved_mask: int = 13
var _standing_clear_ticks: int = 0

func configure(id: String, position_m: Vector3 = Vector3.ZERO, profile_id: String = "salvager") -> void:
	entity_id = id
	session.configure(profile_id)
	position = position_m
	mass = float(session.profile.mass_kg)
	_height_m = float(session.profile.height_m)
	var r: float = float(session.profile.radius_m)
	var transverse: float = mass * (_height_m * _height_m + 3.0 * r * r) / 12.0
	inertia = Vector3(transverse, mass * r * r * 0.5, transverse)
	gravity_scale = 0.0
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	collision_layer = 2
	collision_mask = 13
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.0
	physics_material_override.bounce = 0.0
	if _collision == null:
		_shape = CapsuleShape3D.new()
		_shape.radius = r
		_shape.height = _height_m
		_collision = CollisionShape3D.new()
		_collision.shape = _shape
		add_child(_collision)
		_build_diagnostic_suit()
	_configured = true

func _ready() -> void:
	if not _configured:
		configure(entity_id, position)
	if not has_canonical_simulation_host():
		set_physics_authority(false)

func has_canonical_simulation_host() -> bool:
	# Test the host itself, not two distant body positions with relative tolerance.
	# Detached construction is provisional; live public coordinates are sector-local.
	if not is_inside_tree():
		return get_parent() == null
	var host: Node = get_parent()
	if not host is Node3D:
		return true
	var frame: Transform3D = (host as Node3D).global_transform
	return frame.origin.length() <= 0.000001 and frame.basis.x.distance_to(Vector3.RIGHT) <= 0.000001 and frame.basis.y.distance_to(Vector3.UP) <= 0.000001 and frame.basis.z.distance_to(Vector3.BACK) <= 0.000001

func coordinate_frame_status() -> Dictionary:
	var accepted: bool = has_canonical_simulation_host()
	return {"accepted": accepted, "reason": "canonical_identity_host" if accepted else "nonidentity_simulation_host",
		"pose_frame": "sector_local_canonical", "sector_id": sector_id}

func set_gravity(value: Vector3) -> bool:
	if not has_canonical_simulation_host():
		return false
	if not value.is_finite():
		return false
	gravity_m_s2 = value
	return true

func submit_input(command: Dictionary) -> bool:
	if not has_canonical_simulation_host():
		session.rejected_commands += 1
		return false
	if not authority_active:
		session.rejected_commands += 1
		return false
	return session.submit(command, generation, Engine.get_physics_frames())

func set_physics_authority(active: bool) -> bool:
	var accepted: bool = not active or has_canonical_simulation_host()
	authority_active = active and accepted
	if not authority_active:
		_pending_support_exchange.clear()
	_refresh_participation()
	return accepted

func _refresh_participation() -> void:
	if collision_layer != 0 or collision_mask != 0:
		_saved_layer = collision_layer
		_saved_mask = collision_mask
	var seated: bool = not session.vehicle_id.is_empty()
	var participates: bool = authority_active and not seated
	freeze = not participates
	visible = participates
	collision_layer = _saved_layer if participates else 0
	collision_mask = _saved_mask if participates else 0
	set_physics_process(participates)
	if seated:
		session.mode = "seated"
		session.boots_armed = false
		magnetic = false
		grounded = false
		climbing = false
		_support.clear()
	elif session.mode == "seated":
		session.mode = "drift"

func set_authority_active(active: bool) -> bool:
	return set_physics_authority(active)

func has_active_constraints() -> bool:
	return magnetic or session.tether.active or _valid(_grabbed) != null or not session.vehicle_id.is_empty()

func can_transfer_domain(_destination_domain: String) -> bool:
	if not has_canonical_simulation_host():
		return false
	return not has_active_constraints()

func export_physical_state() -> Dictionary:
	return session.export_state()

func import_physical_state(value: Dictionary) -> bool:
	if not has_canonical_simulation_host():
		return false
	if not session.import_state(value):
		return false
	release_tether()
	release_object()
	_magnetic_hold_body = null
	_pending_support_exchange.clear()
	_refresh_participation()
	return true

func snapshot() -> Dictionary:
	if not has_canonical_simulation_host():
		return {}
	var q: Quaternion = transform.basis.orthonormalized().get_rotation_quaternion()
	return {"schema_version": 1, "entity_id": entity_id, "sector_id": sector_id, "kind": "astronaut",
		"physics_domain": "3d", "generation": generation,
		"pose_m": {"position_xyz": _array(position), "quaternion_xyzw": [q.x, q.y, q.z, q.w]},
		"linear_velocity_m_s": _array(linear_velocity), "angular_velocity_rad_s": _array(angular_velocity),
		"mass_kg": mass, "state": {"adapter": export_physical_state(), "pose_frame": "sector_local_canonical", "simulation_host": "identity", "physical_inertia_kg_m2": _array(inertia), "mode": session.mode,
		"grounded": grounded, "magnetic": magnetic, "climbing": climbing, "tether": session.tether.snapshot(), "grip": grip_state()}}

func import_snapshot(record: Dictionary) -> bool:
	if not has_canonical_simulation_host():
		return false
	var parsed: Dictionary = Session.read_record(record, "3d")
	if parsed.is_empty():
		return false
	var payload: Dictionary = record.get("state", {})
	var adapter: Variant = payload.get("adapter", payload)
	if not adapter is Dictionary or not import_physical_state(adapter):
		return false
	entity_id = str(record.entity_id)
	sector_id = str(record.sector_id)
	generation = int(record.generation)
	transform = Transform3D(Basis(parsed.orientation), parsed.position)
	linear_velocity = parsed.velocity
	angular_velocity = parsed.spin
	inertia *= float(parsed.mass) / mass
	mass = float(parsed.mass)
	return true

func enter_vehicle(id: String) -> bool:
	if not has_canonical_simulation_host():
		return false
	if not authority_active or id.is_empty() or not session.vehicle_id.is_empty() or session.tether.active or _valid(_grabbed) != null:
		return false
	session.vehicle_id = id
	_refresh_participation()
	return true

func can_exit_vehicle(position_m: Vector3, velocity_m_s: Vector3, departure: Dictionary = {}) -> bool:
	if not is_inside_tree() or not has_canonical_simulation_host():
		return false
	var spin: Variant = Session.read_vector(departure.get("angular_velocity_rad_s", Vector3.ZERO))
	var orientation: Variant = Session.read_orientation(departure.get("orientation", global_transform.basis.orthonormalized().get_rotation_quaternion()))
	if not authority_active or session.vehicle_id.is_empty() or not position_m.is_finite() or not velocity_m_s.is_finite() or spin == null or orientation == null or not is_inside_tree() or _shape == null:
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape
	query.transform = Transform3D(Basis(orientation), position_m) * _collision.transform
	query.margin = 0.015
	query.collision_mask = _saved_mask
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func exit_vehicle(position_m: Vector3, velocity_m_s: Vector3, departure: Dictionary = {}) -> bool:
	if not can_exit_vehicle(position_m, velocity_m_s, departure):
		return false
	var spin: Vector3 = Session.read_vector(departure.get("angular_velocity_rad_s", Vector3.ZERO))
	var orientation: Quaternion = Session.read_orientation(departure.get("orientation", global_transform.basis.orthonormalized().get_rotation_quaternion()))
	session.vehicle_id = ""
	global_transform = Transform3D(Basis(orientation), position_m)
	linear_velocity = velocity_m_s
	angular_velocity = spin
	_refresh_participation()
	return true

func attach_tether(anchor: Node3D, local_point_m: Vector3 = Vector3.ZERO, length_m: float = -1.0) -> bool:
	if not has_canonical_simulation_host():
		return false
	if not authority_active or not session.vehicle_id.is_empty() or session.tether.active or not is_instance_valid(anchor) or anchor == self or not local_point_m.is_finite():
		return false
	var point: Vector3 = anchor.to_global(local_point_m)
	var length: float = global_position.distance_to(point) if length_m < 0.0 else length_m
	if not session.tether.attach(str(anchor.get_meta("entity_id", anchor.name)), length):
		return false
	_tether_anchor = weakref(anchor)
	_tether_local_m = local_point_m
	return true

func tether_render_state() -> Dictionary:
	if not has_canonical_simulation_host():
		return {"active": false, "reason": "nonidentity_simulation_host"}
	var anchor: Object = _valid(_tether_anchor)
	if not session.tether.active or not anchor is Node3D:
		return {"active": false}
	return {"active": true, "start_m": global_position, "anchor_m": anchor.to_global(_tether_local_m),
		"rest_length_m": session.tether.rest_length_m, "tension_n": session.tether.tension_n}

func release_tether() -> void:
	session.tether.release()
	_tether_anchor = null

func grab_body(body: RigidBody3D, local_point_m: Vector3 = Vector3.ZERO) -> bool:
	if not has_canonical_simulation_host():
		return false
	if not authority_active or not session.vehicle_id.is_empty() or _valid(_grabbed) != null or not local_point_m.is_finite() or not is_instance_valid(body) or body == self or body.freeze or body.mass > float(session.profile.grab_max_mass_kg):
		return false
	var point: Vector3 = body.to_global(local_point_m)
	if point.distance_to(global_position) > float(session.profile.grab_reach_m):
		return false
	_grabbed = weakref(body)
	_grab_local_m = local_point_m
	add_collision_exception_with(body)
	return true

func grip_state() -> Dictionary:
	if not has_canonical_simulation_host():
		return {"active": false, "reason": "nonidentity_simulation_host"}
	var body: Object = _valid(_grabbed)
	if not body is RigidBody3D or body.freeze:
		return {"active": false}
	var point: Vector3 = body.to_global(_grab_local_m)
	return {"active": true, "entity_id": str(body.get_meta("entity_id", body.name)),
		"point_m": _array(point), "distance_m": point.distance_to(global_position)}

func release_object() -> void:
	var body: Object = _valid(_grabbed)
	if body is RigidBody3D:
		remove_collision_exception_with(body)
	_grabbed = null

func apply_hazard_force(force_n: Vector3, damage_amount: float = 0.0) -> bool:
	if not has_canonical_simulation_host():
		return false
	if not force_n.is_finite() or not is_finite(damage_amount) or damage_amount < 0.0:
		return false
	apply_central_force(force_n)
	session.damage += damage_amount
	return true

func _queue_support_exchange(force: Vector3, torque: Vector3, impulse: Vector3) -> void:
	var surface: Node3D = _support.collider
	_pending_support_exchange = {"surface": weakref(surface), "generation": generation, "prepared_tick": Engine.get_physics_frames(),
		"local_point_m": surface.to_local(Vector3(_support.position)),
		"force_n": force, "torque_nm": torque, "impulse_ns": impulse}

func _record_support_diagnostics(surface: Object, actor_point: Vector3, foot_point: Vector3, force: Vector3, torque: Vector3) -> void:
	if not surface is RigidBody3D or surface.freeze:
		return
	var a: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(get_rid())
	var b: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(surface.get_rid())
	if a == null or b == null or a.inverse_mass <= 0.0 or b.inverse_mass <= 0.0 or minf(a.inverse_inertia.x, minf(a.inverse_inertia.y, a.inverse_inertia.z)) <= 0.0 or minf(b.inverse_inertia.x, minf(b.inverse_inertia.y, b.inverse_inertia.z)) <= 0.0:
		support_exchange_missing_direct_states += 1
		return
	var actual_a: Vector3 = a.transform.origin
	var actual_b: Vector3 = b.transform.origin
	var node_b: Vector3 = surface.global_position
	var offset: Vector3 = foot_point - node_b
	var reaction: Vector3 = -torque - (actor_point - foot_point).cross(force)
	var com_a: Vector3 = actual_a + a.center_of_mass
	var com_b: Vector3 = actual_b + b.center_of_mass
	var predicted: Vector3 = (com_a - actual_b - offset).cross(force) + torque + reaction
	support_exchange_unclosed_angular_impulse += predicted / float(Engine.physics_ticks_per_second)
	support_exchange_node_lag_m = maxf(support_exchange_node_lag_m, maxf(actual_a.distance_to(actor_point), actual_b.distance_to(node_b)))
	var actual_i_a := Vector3(1.0 / a.inverse_inertia.x, 1.0 / a.inverse_inertia.y, 1.0 / a.inverse_inertia.z)
	var actual_i_b := Vector3(1.0 / b.inverse_inertia.x, 1.0 / b.inverse_inertia.y, 1.0 / b.inverse_inertia.z)
	var declared_i_a: Vector3 = inertia
	var declared_i_b: Vector3 = surface.inertia
	for axis: int in range(3):
		support_exchange_inertia_error = maxf(support_exchange_inertia_error, maxf(absf(actual_i_a[axis] - declared_i_a[axis]) / maxf(declared_i_a[axis], 0.000001), absf(actual_i_b[axis] - declared_i_b[axis]) / maxf(declared_i_b[axis], 0.000001)))
	if not _support_diagnostic_origin_valid:
		_support_diagnostic_origin = actual_b
		_support_diagnostic_origin_valid = true
	var pa: Vector3 = a.linear_velocity / a.inverse_mass
	var pb: Vector3 = b.linear_velocity / b.inverse_mass
	var momentum: Vector3 = pa + pb
	var angular: Vector3 = (com_a - _support_diagnostic_origin).cross(pa) + (com_b - _support_diagnostic_origin).cross(pb) + a.inverse_inertia_tensor.inverse() * a.angular_velocity + b.inverse_inertia_tensor.inverse() * b.angular_velocity
	if support_exchange_sample_count <= 3 or support_exchange_sample_count % 30 == 0:
		support_exchange_phase_trace.append({"sample": support_exchange_sample_count, "tick": Engine.get_physics_frames(),
			"phase_linear_momentum_kg_m_s": _array(momentum), "phase_angular_momentum_kg_m2_s": _array(angular),
			"declared_inertia_kg_m2": [_array(declared_i_a), _array(declared_i_b)], "server_inertia_kg_m2": [_array(actual_i_a), _array(actual_i_b)],
			"node_server_position_error_m": [actual_a.distance_to(actor_point), actual_b.distance_to(node_b)],
			"force_n": _array(force), "predicted_torque_residual_nm": _array(predicted),
			"server_com_offsets_m": [_array(com_a - actual_a), _array(com_b - actual_b)]})

func _physics_process(_delta: float) -> void:
	if authority_active and not has_canonical_simulation_host():
		set_physics_authority(false)
		return
	if _pending_support_exchange.is_empty():
		return
	var pending: Dictionary = _pending_support_exchange
	_pending_support_exchange = {}
	if not authority_active or not session.vehicle_id.is_empty() or int(pending.generation) != generation:
		return
	var surface: Object = pending.surface.get_ref()
	if not surface is CollisionObject3D or surface.is_queued_for_deletion() or surface.collision_layer == 0:
		return
	var point: Vector3 = surface.to_global(pending.local_point_m)
	var p: Vector3 = global_position
	var force: Vector3 = pending.force_n
	var torque: Vector3 = pending.torque_nm
	var impulse: Vector3 = pending.impulse_ns
	support_exchange_sample_count += 1
	support_exchange_max_delay_ticks = maxi(support_exchange_max_delay_ticks, Engine.get_physics_frames() - int(pending.prepared_tick))
	_record_support_diagnostics(surface, p, point, force, torque)
	# Both bodies receive the same Node phase/API before the next physics solve.
	apply_central_force(force)
	apply_torque(torque)
	if impulse.length_squared() > 0.0:
		apply_central_impulse(impulse)
	if surface is RigidBody3D and not surface.freeze:
		var offset: Vector3 = point - surface.global_position
		surface.apply_force(-force, offset)
		var reaction_torque: Vector3 = -torque - (p - point).cross(force)
		surface.apply_torque(reaction_torque)
		if impulse.length_squared() > 0.0:
			surface.apply_impulse(-impulse, offset)
			var reaction_spin: Vector3 = -(p - point).cross(impulse)
			surface.apply_torque_impulse(reaction_spin)

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not has_canonical_simulation_host():
		return
	if not authority_active or not session.vehicle_id.is_empty():
		return
	var dt: float = state.step
	var command: Dictionary = session.input_at(Engine.get_physics_frames())
	var p: Vector3 = state.transform.origin
	var basis: Basis = state.transform.basis.orthonormalized()
	var up: Vector3 = -gravity_m_s2.normalized() if gravity_m_s2.length_squared() > 0.01 else basis.y
	_sense(p, state.linear_velocity, up, basis, command)
	if magnetic or grounded:
		up = support_normal
	var forward: Vector3 = -basis.z + up * basis.z.dot(up)
	if forward.length_squared() < 0.01:
		forward = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK)
	forward = forward.normalized()
	var right: Vector3 = forward.cross(up).normalized()
	var view := {"planar": false, "velocity_m_s": state.linear_velocity,
		"gravity_m_s2": gravity_m_s2, "angular_velocity_rad_s": state.angular_velocity,
		"basis": basis, "up": up, "right": right, "forward": forward,
		"supported": grounded, "magnetic": magnetic, "climbing": climbing,
		"support_velocity_m_s": support_velocity_m_s, "support_distance_m": support_distance_m,
		"support_angular_velocity_rad_s": support_angular_velocity_rad_s,
		"magnetic_hold_error_m": _magnetic_hold_error(p, command),
		"standing_distance_m": float(session.profile.height_m) * 0.5,
		"translation_assist": session.translation_assist, "rotation_assist": session.rotation_assist,
		"can_thrust": session.propellant_ns > 0.0}
	var plan: Dictionary = session.motor.plan(view, command, session.profile, dt)
	var step_accel: Vector3 = _step_acceleration(p, up, right, forward, command.get("move", Vector3.ZERO))
	plan.acceleration_m_s2 += step_accel
	plan.support_accel_m_s2 += step_accel
	var alpha: Vector3 = plan.angular_accel_rad_s2
	var torque: Vector3 = basis * ((basis.inverse() * alpha) * inertia)
	var propulsion: Vector3 = plan.propulsion_accel_m_s2
	var thrust_cost: float = (propulsion.length() * mass + (torque.length() / 0.35 if not grounded and not magnetic and not climbing else 0.0)) * dt
	var scale: float = minf(1.0, session.propellant_ns / maxf(thrust_cost, 0.000001))
	plan.acceleration_m_s2 -= propulsion * (1.0 - scale)
	if not grounded and not magnetic and not climbing:
		torque *= scale
	session.propellant_ns = maxf(0.0, session.propellant_ns - thrust_cost * scale)
	var on_support: bool = (grounded or magnetic or climbing) and not _support.is_empty()
	var internal_acceleration: Vector3 = plan.support_accel_m_s2 if on_support else Vector3.ZERO
	state.apply_central_force((Vector3(plan.acceleration_m_s2) - internal_acceleration) * mass)
	if on_support:
		_queue_support_exchange(Vector3(plan.support_accel_m_s2) * mass, torque, Vector3(plan.jump_delta_m_s) * mass if bool(plan.jumped) else Vector3.ZERO)
	else:
		_pending_support_exchange.clear()
		state.apply_torque(torque)
		if bool(plan.jumped):
			state.apply_central_impulse(Vector3(plan.jump_delta_m_s) * mass)
	if bool(plan.jumped):
		session.boots_armed = false
		magnetic = false
		grounded = false
		climbing = false
	_apply_tether(state, p, float(command.get("reel", 0.0)), dt)
	_apply_grab(state, p, basis)
	_update_compact(bool(command.get("crouch", false)), state.transform)
	last_plan = plan
	session.mode = str(plan.mode)

func _sense(p: Vector3, velocity: Vector3, desired_up: Vector3, basis: Basis, command: Dictionary) -> void:
	_support = {}
	grounded = false
	magnetic = false
	climbing = false
	support_velocity_m_s = Vector3.ZERO
	support_angular_velocity_rad_s = Vector3.ZERO
	support_normal = desired_up
	support_distance_m = float(session.profile.height_m) * 0.5
	if session.motor.launch_lock > 0.0:
		return
	var reach: float = float(session.profile.height_m) * 0.5 + float(session.profile.support_probe_m)
	var floor_hit: Dictionary = _ray(p, p - desired_up * reach)
	if not floor_hit.is_empty():
		var normal: Vector3 = floor_hit.normal
		var speed: Vector3 = _point_velocity(floor_hit.collider, floor_hit.position)
		if gravity_m_s2.length_squared() > 0.01 and normal.dot(desired_up) >= cos(float(session.profile.max_slope_rad)) and (velocity - speed).dot(desired_up) < 1.0:
			_support = floor_hit
			grounded = true
	if session.boots_armed:
		var best_distance: float = float(session.profile.magnet_reach_m)
		var directions: Array[Vector3] = [basis.x, -basis.x, basis.y, -basis.y, basis.z, -basis.z,
			(basis.x + basis.y).normalized(), (-basis.x + basis.y).normalized(),
			(basis.x - basis.y).normalized(), (-basis.x - basis.y).normalized(),
			(basis.z + basis.y).normalized(), (-basis.z + basis.y).normalized(),
			(basis.z - basis.y).normalized(), (-basis.z - basis.y).normalized()]
		for direction: Vector3 in directions:
			var hit: Dictionary = _ray(p, p + direction * float(session.profile.magnet_reach_m))
			if hit.is_empty() or not bool(hit.collider.get_meta("es_magnetic", false)):
				continue
			var distance: float = p.distance_to(hit.position)
			var anchor_velocity: Vector3 = _point_velocity(hit.collider, hit.position)
			if distance <= best_distance and (velocity - anchor_velocity).length() <= float(session.profile.magnet_max_speed_m_s):
				best_distance = distance
				_support = hit
				magnetic = true
				grounded = false
	if not magnetic and bool(command.get("climb", false)):
		var hit: Dictionary = _ray(p, p - basis.z * (float(session.profile.radius_m) + 0.5))
		if not hit.is_empty() and bool(hit.collider.get_meta("es_climb", false)):
			_support = hit
			climbing = true
			grounded = false
	if not _support.is_empty():
		support_normal = _support.normal
		support_distance_m = p.distance_to(_support.position)
		support_velocity_m_s = _point_velocity(_support.collider, p)
		support_angular_velocity_rad_s = _point_angular_velocity(_support.collider)

func _step_acceleration(p: Vector3, up: Vector3, right: Vector3, forward: Vector3, move: Vector3) -> Vector3:
	if not grounded or magnetic:
		return Vector3.ZERO
	var movement: Vector3 = right * move.x - forward * move.z
	if movement.length() < 0.1:
		return Vector3.ZERO
	var direction: Vector3 = movement.normalized()
	var feet: Vector3 = p - up * (float(session.profile.height_m) * 0.5 - 0.04)
	var reach: float = float(session.profile.radius_m) + 0.22
	var low: Dictionary = _ray(feet, feet + direction * reach)
	var high: Dictionary = _ray(feet + up * float(session.profile.step_height_m), feet + up * float(session.profile.step_height_m) + direction * reach)
	if not low.is_empty() and high.is_empty():
		return up * float(session.profile.step_speed_m_s) * 7.0
	return Vector3.ZERO

func _magnetic_hold_error(p: Vector3, command: Dictionary) -> Vector3:
	var move: Vector3 = command.get("move", Vector3.ZERO)
	if not magnetic or _support.is_empty() or Vector2(move.x, move.z).length() > 0.08 or bool(command.get("jump", false)):
		_magnetic_hold_body = null
		return Vector3.ZERO
	var surface: Node3D = _support.collider
	if _valid(_magnetic_hold_body) != surface:
		_magnetic_hold_body = weakref(surface)
		_magnetic_hold_local_m = surface.to_local(p)
	var error: Vector3 = surface.to_global(_magnetic_hold_local_m) - p
	return error - support_normal * error.dot(support_normal)

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b, collision_mask, [get_rid()])
	var result: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return {}
	return {"position": result.position, "normal": result.normal, "collider": result.collider}

func _point_velocity(body: Object, point: Vector3) -> Vector3:
	if body is RigidBody3D:
		return body.linear_velocity + body.angular_velocity.cross(point - body.global_position)
	if body is AnimatableBody3D:
		var linear: Vector3 = body.get_meta("es_linear_velocity_m_s", Vector3.ZERO)
		var angular: Vector3 = body.get_meta("es_angular_velocity_rad_s", Vector3.ZERO)
		return linear + angular.cross(point - body.global_position)
	return Vector3.ZERO

func _point_angular_velocity(body: Object) -> Vector3:
	if body is RigidBody3D:
		return body.angular_velocity
	if body is AnimatableBody3D:
		return body.get_meta("es_angular_velocity_rad_s", Vector3.ZERO)
	return Vector3.ZERO

func _react(hit: Dictionary, force: Vector3, impulse: bool) -> void:
	if hit.is_empty() or not is_instance_valid(hit.get("collider")):
		return
	var body: Object = hit.collider
	if body is RigidBody3D and not body.freeze:
		var offset: Vector3 = Vector3(hit.position) - body.global_position
		if impulse:
			body.apply_impulse(force, offset)
		else:
			body.apply_force(force, offset)

func _apply_tether(state: PhysicsDirectBodyState3D, p: Vector3, reel: float, dt: float) -> void:
	if not session.tether.active:
		return
	var anchor: Object = _valid(_tether_anchor)
	if not anchor is Node3D:
		release_tether()
		return
	var point: Vector3 = anchor.to_global(_tether_local_m)
	last_tether = session.tether.evaluate(p, state.linear_velocity, point, _point_velocity(anchor, point), reel, dt)
	state.apply_central_force(last_tether.force_n)
	_react({"collider": anchor, "position": point}, last_tether.reaction_n, false)
	if bool(last_tether.broken):
		_tether_anchor = null

func _apply_grab(state: PhysicsDirectBodyState3D, p: Vector3, basis: Basis) -> void:
	var body: Object = _valid(_grabbed)
	if not body is RigidBody3D:
		_grabbed = null
		return
	if body.freeze:
		release_object()
		return
	var point: Vector3 = body.to_global(_grab_local_m)
	var arm: Vector3 = basis * Vector3(0.0, 0.05, -1.2)
	var target: Vector3 = p + arm
	if point.distance_to(target) > float(session.profile.grab_reach_m) * 2.0:
		release_object()
		return
	var hand_velocity: Vector3 = state.linear_velocity + state.angular_velocity.cross(arm)
	var force: Vector3 = ((target - point) * float(session.profile.grab_stiffness_n_m) + (hand_velocity - _point_velocity(body, point)) * float(session.profile.grab_damping_ns_m)).limit_length(float(session.profile.grab_max_force_n))
	body.apply_force(force, point - body.global_position)
	state.apply_force(-force, arm)

func _update_compact(compact: bool, transform_now: Transform3D) -> void:
	var height: float = float(session.profile.compact_height_m) if compact else float(session.profile.height_m)
	if is_equal_approx(height, _height_m):
		_standing_clear_ticks = 0
		return
	if height > _height_m:
		var probe := CapsuleShape3D.new()
		probe.radius = float(session.profile.radius_m) * 0.96
		probe.height = height - 0.05
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = probe
		query.transform = transform_now
		query.collision_mask = collision_mask
		query.exclude = [get_rid()]
		if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			_standing_clear_ticks = 0
			return
		_standing_clear_ticks += 1
		if _standing_clear_ticks < 2:
			return
	_standing_clear_ticks = 0
	_height_m = height
	_shape.set_deferred("height", height)
	_collision.set_deferred("position", Vector3(0.0, -(float(session.profile.height_m) - height) * 0.5, 0.0))
	_visual.scale.y = height / float(session.profile.height_m)
	_visual.position.y = -(float(session.profile.height_m) - height) * 0.5

func _build_diagnostic_suit() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var suit := StandardMaterial3D.new()
	suit.albedo_color = Color(0.72, 0.8, 0.83)
	suit.roughness = 0.8
	var visor := StandardMaterial3D.new()
	visor.albedo_color = Color(0.05, 0.19, 0.25)
	visor.metallic = 0.55
	visor.roughness = 0.2
	var pack := StandardMaterial3D.new()
	pack.albedo_color = Color(0.18, 0.25, 0.3)
	var torso := CapsuleMesh.new()
	torso.radius = 0.29
	torso.height = 1.0
	_mesh(torso, Vector3.ZERO, suit)
	var head := SphereMesh.new()
	head.radius = 0.29
	head.height = 0.58
	_mesh(head, Vector3(0.0, 0.62, 0.0), suit)
	var glass := SphereMesh.new()
	glass.radius = 0.22
	glass.height = 0.33
	_mesh(glass, Vector3(0.0, 0.64, -0.18), visor)
	var tank := BoxMesh.new()
	tank.size = Vector3(0.52, 0.7, 0.26)
	_mesh(tank, Vector3(0.0, 0.02, 0.27), pack)
	for side: float in [-1.0, 1.0]:
		var limb := CapsuleMesh.new()
		limb.radius = 0.12
		limb.height = 0.58
		_mesh(limb, Vector3(side * 0.15, -0.61, 0.0), suit)
		var arm := CapsuleMesh.new()
		arm.radius = 0.10
		arm.height = 0.60
		_mesh(arm, Vector3(side * 0.38, -0.05, 0.0), suit)

func _mesh(mesh: Mesh, local: Vector3, material: Material) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local
	_visual.add_child(instance)

static func _array(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

static func _valid(reference: WeakRef) -> Object:
	return reference.get_ref() if reference != null else null
