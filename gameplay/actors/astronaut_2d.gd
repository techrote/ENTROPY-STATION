extends RigidBody2D
## One planar authoritative suit body. All public kinematics and forces use SI.
const Session = preload("res://gameplay/actors/actor_session.gd")
const SupportExchange = preload("res://gameplay/actors/support_exchange.gd")
## Candidate C is opt-in; the selected predecessor remains the default reference.
@export var reciprocal_dynamic_support: bool = OS.get_cmdline_user_args().has("--es-reciprocal-support")
var support_exchange = SupportExchange.new()
const PPM: float = 64.0
var entity_id: String = "astronaut:unassigned"
var sector_id: String = "physical:interior"
var generation: int = 0
var authority_active: bool = true
var session = Session.new()
var gravity_m_s2 := Vector3(0.0, -9.81, 0.0)
var magnetic: bool = false
var grounded: bool = false
var climbing: bool = false
var support_normal := Vector3.UP
var support_distance_m: float = 0.0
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
var _shape: CapsuleShape2D
var _collision: CollisionShape2D
var _height_m: float = 1.8
var _facing: float = 1.0
var _configured: bool = false
var _gait: float = 0.0
var _saved_layer: int = 2
var _saved_mask: int = 13
var _standing_clear_ticks: int = 0

static func canvas(value: Vector3) -> Vector2:
	return Vector2(value.x, -value.y) * PPM

static func canonical(value: Vector2) -> Vector3:
	return Vector3(value.x / PPM, -value.y / PPM, 0.0)

func configure(id: String, position_m: Vector3 = Vector3.ZERO, profile_id: String = "salvager") -> void:
	support_exchange.clear()
	entity_id = id
	session.configure(profile_id)
	position = canvas(position_m)
	mass = float(session.profile.mass_kg)
	_height_m = float(session.profile.height_m)
	inertia = mass * (_height_m * _height_m + 4.0 * pow(float(session.profile.radius_m), 2)) / 12.0 * PPM * PPM
	gravity_scale = 0.0
	linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	can_sleep = false
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	contact_monitor = true
	max_contacts_reported = 8
	collision_layer = 2
	collision_mask = 13
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.0
	physics_material_override.bounce = 0.0
	if _collision == null:
		_shape = CapsuleShape2D.new()
		_shape.radius = float(session.profile.radius_m) * PPM
		_shape.height = _height_m * PPM
		_collision = CollisionShape2D.new()
		_collision.shape = _shape
		add_child(_collision)
	_configured = true

func _ready() -> void:
	if not _configured:
		configure(entity_id, canonical(position))
	if not has_canonical_simulation_host():
		set_physics_authority(false)

func has_canonical_simulation_host() -> bool:
	# Test the host itself, not two distant body positions with relative tolerance.
	# Detached construction is provisional; live public coordinates are sector-local.
	if not is_inside_tree():
		return get_parent() == null
	var host: Node = get_parent()
	if not host is CanvasItem:
		return true
	var frame: Transform2D = (host as CanvasItem).get_global_transform()
	return frame.origin.length() <= 0.000001 * PPM and frame.x.distance_to(Vector2.RIGHT) <= 0.000001 and frame.y.distance_to(Vector2.DOWN) <= 0.000001

func coordinate_frame_status() -> Dictionary:
	var accepted: bool = has_canonical_simulation_host()
	return {"accepted": accepted, "reason": "canonical_identity_host" if accepted else "nonidentity_simulation_host",
		"pose_frame": "sector_local_canonical", "sector_id": sector_id}

func set_gravity(value: Vector3) -> bool:
	if not has_canonical_simulation_host():
		return false
	if not value.is_finite() or absf(value.z) > 0.00001:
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
	var move: Variant = command.get("move", Vector3.ZERO)
	var turn: Variant = command.get("rotate", Vector3.ZERO)
	if (move is Vector3 and absf(move.z) > 0.00001) or (turn is Vector3 and (absf(turn.x) > 0.00001 or absf(turn.y) > 0.00001)):
		session.rejected_commands += 1
		return false
	return session.submit(command, generation, Engine.get_physics_frames())

func set_physics_authority(active: bool) -> bool:
	var accepted: bool = not active or has_canonical_simulation_host()
	authority_active = active and accepted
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
	if not participates:
		support_exchange.clear()
	if seated:
		session.mode = "seated"
		session.boots_armed = false
		magnetic = false
		grounded = false
		climbing = false
		_support.clear()
	elif session.mode == "seated":
		session.mode = "drift"
	if participates and is_inside_tree():
		force_update_transform()

func set_authority_active(active: bool) -> bool:
	return set_physics_authority(active)

func has_active_constraints() -> bool:
	return magnetic or session.tether.active or _valid(_grabbed) != null or not session.vehicle_id.is_empty()

func physical_geometry_state() -> Dictionary:
	var standing_height: float = float(session.profile.height_m)
	var compact: bool = not is_equal_approx(_height_m, standing_height)
	var com := Vector3.ZERO
	if is_inside_tree():
		var direct: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(get_rid())
		if direct != null:
			com = canonical(direct.center_of_mass_local)
	var pending: bool = _shape == null or _collision == null
	if not pending:
		pending = absf(_shape.height / PPM - standing_height) > 0.00001 or canonical(_collision.position).length() > 0.00001 or com.length() > 0.00001
	var status: String = "compact_geometry_not_represented" if compact else ("physical_shape_not_settled" if pending else "standing_settled")
	return {"status": status, "height_m": _height_m, "standing_height_m": standing_height, "com_local_m": _array(com)}

func domain_transfer_admission(_destination_domain: String) -> Dictionary:
	if not has_canonical_simulation_host():
		return {"accepted": false, "reason": "nonidentity_simulation_host"}
	if not authority_active:
		return {"accepted": false, "reason": "inactive_physical_authority"}
	if has_active_constraints():
		return {"accepted": false, "reason": "physical_attachment_active"}
	var geometry: Dictionary = physical_geometry_state()
	return {"accepted": geometry.status == "standing_settled", "reason": geometry.status}

func can_transfer_domain(destination_domain: String) -> bool:
	return bool(domain_transfer_admission(destination_domain).accepted)

func vehicle_admission_status() -> Dictionary:
	if not has_canonical_simulation_host():
		return {"accepted": false, "reason": "nonidentity_simulation_host"}
	if not authority_active:
		return {"accepted": false, "reason": "inactive_physical_authority"}
	if not session.vehicle_id.is_empty():
		return {"accepted": false, "reason": "vehicle_occupancy_active"}
	if session.tether.active or _valid(_grabbed) != null:
		return {"accepted": false, "reason": "physical_attachment_active"}
	var geometry: Dictionary = physical_geometry_state()
	return {"accepted": geometry.status == "standing_settled", "reason": geometry.status}

func _snapshot_geometry_supported(state: Dictionary) -> bool:
	if not state.has("physical_geometry"):
		return true
	var geometry: Variant = state.physical_geometry
	if not geometry is Dictionary or str(geometry.get("status", "")) != "standing_settled":
		return false
	var recorded_height: Variant = geometry.get("height_m")
	var recorded_com: Variant = Session.read_vector(geometry.get("com_local_m"))
	return (recorded_height is int or recorded_height is float) and is_finite(float(recorded_height)) and absf(float(recorded_height) - float(session.profile.height_m)) <= 0.00001 and recorded_com != null and Vector3(recorded_com).length() <= 0.00001

func export_physical_state() -> Dictionary:
	return session.export_state()

func import_physical_state(value: Dictionary) -> bool:
	if not has_canonical_simulation_host():
		return false
	if not session.import_state(value):
		return false
	support_exchange.clear()
	release_tether()
	release_object()
	_magnetic_hold_body = null
	_refresh_participation()
	return true

func export_physical_observations() -> Dictionary:
	# These derived fields describe the live body; persistent references stay in Session.
	# Read explicit body inertia so a carried planar Izz survives domain conversion.
	return {"physical_geometry": physical_geometry_state(), "physical_inertia_kg_m2": [0.0, 0.0, inertia / (PPM * PPM)]}

func snapshot() -> Dictionary:
	if not has_canonical_simulation_host():
		return {}
	var physical: Dictionary = export_physical_observations()
	var q := Quaternion(Vector3.BACK, -rotation)
	var v: Vector3 = canonical(linear_velocity)
	return {"schema_version": 1, "entity_id": entity_id, "sector_id": sector_id, "kind": "astronaut",
		"physics_domain": "2d", "generation": generation,
		"pose_m": {"position_xyz": _array(canonical(position)), "quaternion_xyzw": [q.x, q.y, q.z, q.w]},
		"linear_velocity_m_s": _array(v), "angular_velocity_rad_s": [0.0, 0.0, -angular_velocity],
		"mass_kg": mass, "state": {"adapter": export_physical_state(), "pose_frame": "sector_local_canonical", "simulation_host": "identity", "physical_geometry": physical.physical_geometry, "physical_inertia_kg_m2": physical.physical_inertia_kg_m2, "mode": session.mode,
		"grounded": grounded, "magnetic": magnetic, "climbing": climbing, "tether": session.tether.snapshot(), "grip": grip_state()}}

func import_snapshot(record: Dictionary) -> bool:
	if not has_canonical_simulation_host():
		return false
	if physical_geometry_state().status != "standing_settled":
		return false
	var parsed: Dictionary = Session.read_record(record, "2d")
	if parsed.is_empty():
		return false
	var payload: Dictionary = record.get("state", {})
	if not _snapshot_geometry_supported(payload):
		return false
	var adapter: Variant = payload.get("adapter", payload)
	if not adapter is Dictionary or not import_physical_state(adapter):
		return false
	entity_id = str(record.entity_id)
	sector_id = str(record.sector_id)
	generation = int(record.generation)
	position = canvas(parsed.position)
	var q: Quaternion = parsed.orientation
	rotation = -2.0 * atan2(q.z, q.w)
	linear_velocity = canvas(parsed.velocity)
	angular_velocity = -parsed.spin.z
	inertia *= float(parsed.mass) / mass
	mass = float(parsed.mass)
	if is_inside_tree():
		force_update_transform()
	return true

func enter_vehicle(id: String) -> bool:
	if id.is_empty() or not bool(vehicle_admission_status().accepted):
		return false
	session.vehicle_id = id
	_refresh_participation()
	return true

func can_exit_vehicle(position_m: Vector3, velocity_m_s: Vector3, departure: Dictionary = {}) -> bool:
	if not is_inside_tree() or not has_canonical_simulation_host():
		return false
	var spin: Variant = Session.read_vector(departure.get("angular_velocity_rad_s", Vector3.ZERO))
	var orientation: Variant = Session.read_orientation(departure.get("orientation", Quaternion(Vector3.BACK, -global_rotation)))
	if not authority_active or session.vehicle_id.is_empty() or not position_m.is_finite() or not velocity_m_s.is_finite() or spin == null or orientation == null or not is_inside_tree() or _shape == null:
		return false
	if absf(position_m.z) + absf(velocity_m_s.z) + absf(spin.x) + absf(spin.y) + absf(orientation.x) + absf(orientation.y) > 0.00001:
		return false
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _shape
	query.transform = Transform2D(-2.0 * atan2(orientation.z, orientation.w), canvas(position_m)) * _collision.transform
	query.margin = 0.015 * PPM
	query.collision_mask = _saved_mask
	query.exclude = [get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

func exit_vehicle(position_m: Vector3, velocity_m_s: Vector3, departure: Dictionary = {}) -> bool:
	if not can_exit_vehicle(position_m, velocity_m_s, departure):
		return false
	var spin: Vector3 = Session.read_vector(departure.get("angular_velocity_rad_s", Vector3.ZERO))
	var orientation: Quaternion = Session.read_orientation(departure.get("orientation", Quaternion(Vector3.BACK, -global_rotation)))
	session.vehicle_id = ""
	global_position = canvas(position_m)
	global_rotation = -2.0 * atan2(orientation.z, orientation.w)
	linear_velocity = canvas(velocity_m_s)
	angular_velocity = -spin.z
	_refresh_participation()
	return true

func attach_tether(anchor: Node2D, local_point_m: Vector3 = Vector3.ZERO, length_m: float = -1.0) -> bool:
	if not has_canonical_simulation_host():
		return false
	if not authority_active or not session.vehicle_id.is_empty() or session.tether.active or not is_instance_valid(anchor) or anchor == self or not local_point_m.is_finite() or absf(local_point_m.z) > 0.00001:
		return false
	var point: Vector3 = canonical(anchor.to_global(canvas(local_point_m)))
	var length: float = canonical(global_position).distance_to(point) if length_m < 0.0 else length_m
	if not session.tether.attach(str(anchor.get_meta("entity_id", anchor.name)), length):
		return false
	_tether_anchor = weakref(anchor)
	_tether_local_m = local_point_m
	return true

func tether_render_state() -> Dictionary:
	if not has_canonical_simulation_host():
		return {"active": false, "reason": "nonidentity_simulation_host"}
	var anchor: Object = _valid(_tether_anchor)
	if not session.tether.active or not anchor is Node2D:
		return {"active": false}
	return {"active": true, "start_m": canonical(global_position), "anchor_m": canonical(anchor.to_global(canvas(_tether_local_m))),
		"rest_length_m": session.tether.rest_length_m, "tension_n": session.tether.tension_n}

func release_tether() -> void:
	session.tether.release()
	_tether_anchor = null

func grab_body(body: RigidBody2D, local_point_m: Vector3 = Vector3.ZERO) -> bool:
	if not has_canonical_simulation_host():
		return false
	if not authority_active or not session.vehicle_id.is_empty() or _valid(_grabbed) != null or not local_point_m.is_finite() or absf(local_point_m.z) > 0.00001 or not is_instance_valid(body) or body == self or body.freeze or body.mass > float(session.profile.grab_max_mass_kg):
		return false
	var point: Vector3 = canonical(body.to_global(canvas(local_point_m)))
	if point.distance_to(canonical(global_position)) > float(session.profile.grab_reach_m):
		return false
	_grabbed = weakref(body)
	_grab_local_m = local_point_m
	add_collision_exception_with(body)
	return true

func grip_state() -> Dictionary:
	if not has_canonical_simulation_host():
		return {"active": false, "reason": "nonidentity_simulation_host"}
	var body: Object = _valid(_grabbed)
	if not body is RigidBody2D or body.freeze:
		return {"active": false}
	var point: Vector3 = canonical(body.to_global(canvas(_grab_local_m)))
	return {"active": true, "entity_id": str(body.get_meta("entity_id", body.name)),
		"point_m": _array(point), "distance_m": point.distance_to(canonical(global_position))}

func release_object() -> void:
	var body: Object = _valid(_grabbed)
	if body is RigidBody2D:
		remove_collision_exception_with(body)
	_grabbed = null

func apply_hazard_force(force_n: Vector3, damage_amount: float = 0.0) -> bool:
	if not has_canonical_simulation_host():
		return false
	if not force_n.is_finite() or absf(force_n.z) > 0.00001 or not is_finite(damage_amount) or damage_amount < 0.0:
		return false
	apply_central_force(canvas(force_n))
	session.damage += damage_amount
	return true

func _physics_process(delta: float) -> void:
	if authority_active and not has_canonical_simulation_host():
		set_physics_authority(false)
	if reciprocal_dynamic_support:
		support_exchange.publish(self, delta)
	else:
		support_exchange.clear()

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if not has_canonical_simulation_host():
		return
	if not authority_active or not session.vehicle_id.is_empty():
		return
	var dt: float = state.step
	var command: Dictionary = session.input_at(Engine.get_physics_frames())
	var move: Vector3 = command.get("move", Vector3.ZERO)
	if absf(move.x) > 0.08:
		_facing = signf(move.x)
	var p: Vector3 = canonical(state.transform.origin)
	var velocity: Vector3 = canonical(state.linear_velocity)
	var angle: float = -state.transform.get_rotation()
	var basis := Basis(Vector3.BACK, angle)
	var up: Vector3 = -gravity_m_s2.normalized() if gravity_m_s2.length_squared() > 0.01 else basis.y
	_sense(p, velocity, up, command)
	if magnetic or grounded:
		up = support_normal
	var right := Vector3(up.y, -up.x, 0.0)
	var view := {"planar": true, "velocity_m_s": velocity, "gravity_m_s2": gravity_m_s2,
		"angular_velocity_rad_s": Vector3(0.0, 0.0, -state.angular_velocity), "basis": basis,
		"up": up, "right": right, "forward": Vector3.FORWARD,
		"supported": grounded, "magnetic": magnetic, "climbing": climbing,
		"support_velocity_m_s": support_velocity_m_s, "support_distance_m": support_distance_m,
		"support_angular_velocity_rad_s": support_angular_velocity_rad_s,
		"magnetic_hold_error_m": _magnetic_hold_error(p, command),
		"standing_distance_m": float(session.profile.height_m) * 0.5, "translation_assist": session.translation_assist,
		"rotation_assist": session.rotation_assist, "can_thrust": session.propellant_ns > 0.0}
	var plan: Dictionary = session.motor.plan(view, command, session.profile, dt)
	var step_accel: Vector3 = _step_acceleration(p, up, right, move)
	plan.acceleration_m_s2 += step_accel
	plan.support_accel_m_s2 += step_accel
	var angular_accel: Vector3 = plan.angular_accel_rad_s2
	var propulsion: Vector3 = plan.propulsion_accel_m_s2
	var thrust_cost: float = (propulsion.length() * mass + (absf(angular_accel.z) * inertia / (PPM * PPM) / 0.35 if not grounded and not magnetic and not climbing else 0.0)) * dt
	var scale: float = minf(1.0, session.propellant_ns / maxf(thrust_cost, 0.000001))
	plan.acceleration_m_s2 -= propulsion * (1.0 - scale)
	if not grounded and not magnetic and not climbing:
		angular_accel *= scale
	session.propellant_ns = maxf(0.0, session.propellant_ns - thrust_cost * scale)
	var paired_support: bool = reciprocal_dynamic_support and (grounded or magnetic or climbing) and not _support.is_empty() and SupportExchange.dynamic_surface(_support.collider)
	if paired_support:
		var support_force: Vector3 = Vector3(plan.support_accel_m_s2) * mass
		var jump_impulse: Vector3 = Vector3(plan.jump_delta_m_s) * mass if bool(plan.jumped) else Vector3.ZERO
		var canonical_torque := Vector3(0.0, 0.0, angular_accel.z * inertia / (PPM * PPM))
		support_exchange.prepare(self, _support.collider, support_force, canonical_torque, jump_impulse, magnetic)
		state.apply_central_force(canvas((Vector3(plan.acceleration_m_s2) * mass) - support_force))
	else:
		support_exchange.clear()
		state.apply_central_force(canvas(plan.acceleration_m_s2 * mass))
		state.apply_torque(-angular_accel.z * inertia)
		_react(_support, -Vector3(plan.support_accel_m_s2) * mass, false)
		if grounded or magnetic or climbing:
			_react_torque(_support, angular_accel.z * inertia)
		if bool(plan.jumped):
			var impulse: Vector3 = plan.jump_delta_m_s * mass
			state.apply_central_impulse(canvas(impulse))
			_react(_support, -impulse, true)
	if bool(plan.jumped):
		session.boots_armed = false
		magnetic = false
		grounded = false
		climbing = false
	_apply_tether(state, p, velocity, float(command.get("reel", 0.0)), dt)
	_apply_grab(state, p, velocity, basis)
	_update_compact(bool(command.get("crouch", false)), p, state.transform)
	last_plan = plan
	session.mode = str(plan.mode)
	_gait += absf(velocity.dot(right)) * dt * 5.0
	queue_redraw()

func _sense(p: Vector3, velocity: Vector3, desired_up: Vector3, command: Dictionary) -> void:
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
		for i: int in range(12):
			var direction := Vector3(cos(float(i) * TAU / 12.0), sin(float(i) * TAU / 12.0), 0.0)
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
		var right := Vector3(desired_up.y, -desired_up.x, 0.0)
		for direction: Vector3 in [right * _facing, -right * _facing]:
			var hit: Dictionary = _ray(p, p + direction * (float(session.profile.radius_m) + 0.45))
			if not hit.is_empty() and bool(hit.collider.get_meta("es_climb", false)):
				_support = hit
				climbing = true
				grounded = false
				break
	if not _support.is_empty():
		support_normal = _support.normal
		support_distance_m = p.distance_to(_support.position)
		support_velocity_m_s = _point_velocity(_support.collider, p)
		support_angular_velocity_rad_s = _point_angular_velocity(_support.collider)

func _step_acceleration(p: Vector3, up: Vector3, right: Vector3, move: Vector3) -> Vector3:
	if not grounded or magnetic or absf(move.x) < 0.1:
		return Vector3.ZERO
	var direction: Vector3 = right * signf(move.x)
	var feet: Vector3 = p - up * (float(session.profile.height_m) * 0.5 - 0.04)
	var reach: float = float(session.profile.radius_m) + 0.22
	var low: Dictionary = _ray(feet, feet + direction * reach)
	var high: Dictionary = _ray(feet + up * float(session.profile.step_height_m), feet + up * float(session.profile.step_height_m) + direction * reach)
	if not low.is_empty() and high.is_empty():
		return up * float(session.profile.step_speed_m_s) * 7.0
	return Vector3.ZERO

func _magnetic_hold_error(p: Vector3, command: Dictionary) -> Vector3:
	var move: Vector3 = command.get("move", Vector3.ZERO)
	if not magnetic or _support.is_empty() or absf(move.x) > 0.08 or bool(command.get("jump", false)):
		_magnetic_hold_body = null
		return Vector3.ZERO
	var surface: Node2D = _support.collider
	if _valid(_magnetic_hold_body) != surface:
		_magnetic_hold_body = weakref(surface)
		_magnetic_hold_local_m = canonical(surface.to_local(canvas(p)))
	var error: Vector3 = canonical(surface.to_global(canvas(_magnetic_hold_local_m))) - p
	return error - support_normal * error.dot(support_normal)

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(canvas(a), canvas(b), collision_mask, [get_rid()])
	var result: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return {}
	return {"position": canonical(result.position), "normal": Vector3(result.normal.x, -result.normal.y, 0.0).normalized(), "collider": result.collider}

func _point_velocity(body: Object, point_m: Vector3) -> Vector3:
	if body is RigidBody2D:
		var r: Vector3 = point_m - canonical(body.global_position)
		return canonical(body.linear_velocity) + Vector3(0.0, 0.0, -body.angular_velocity).cross(r)
	if body is AnimatableBody2D:
		var linear: Variant = body.get_meta("es_linear_velocity_m_s", Vector3.ZERO)
		var angular: float = float(body.get_meta("es_angular_velocity_rad_s", 0.0))
		return Vector3(linear) + Vector3(0.0, 0.0, angular).cross(point_m - canonical(body.global_position))
	return Vector3.ZERO

func _point_angular_velocity(body: Object) -> Vector3:
	if body is RigidBody2D:
		return Vector3(0.0, 0.0, -body.angular_velocity)
	if body is AnimatableBody2D:
		return Vector3(0.0, 0.0, float(body.get_meta("es_angular_velocity_rad_s", 0.0)))
	return Vector3.ZERO

func _react(hit: Dictionary, force: Vector3, impulse: bool) -> void:
	if hit.is_empty() or not is_instance_valid(hit.get("collider")):
		return
	var body: Object = hit.collider
	if body is RigidBody2D and not body.freeze:
		var offset: Vector2 = canvas(hit.position) - body.global_position
		if impulse:
			body.apply_impulse(canvas(force), offset)
		else:
			body.apply_force(canvas(force), offset)

func _react_torque(hit: Dictionary, torque_canvas: float) -> void:
	if not hit.is_empty() and is_instance_valid(hit.get("collider")) and hit.collider is RigidBody2D and not hit.collider.freeze:
		hit.collider.apply_torque(torque_canvas)

func _apply_tether(state: PhysicsDirectBodyState2D, p: Vector3, velocity: Vector3, reel: float, dt: float) -> void:
	if not session.tether.active:
		return
	var anchor: Object = _valid(_tether_anchor)
	if not anchor is Node2D:
		release_tether()
		return
	var point: Vector3 = canonical(anchor.to_global(canvas(_tether_local_m)))
	last_tether = session.tether.evaluate(p, velocity, point, _point_velocity(anchor, point), reel, dt)
	state.apply_central_force(canvas(last_tether.force_n))
	_react({"collider": anchor, "position": point}, last_tether.reaction_n, false)
	if bool(last_tether.broken):
		_tether_anchor = null

func _apply_grab(state: PhysicsDirectBodyState2D, p: Vector3, velocity: Vector3, basis: Basis) -> void:
	var body: Object = _valid(_grabbed)
	if not body is RigidBody2D:
		_grabbed = null
		return
	if body.freeze:
		release_object()
		return
	var point: Vector3 = canonical(body.to_global(canvas(_grab_local_m)))
	var arm: Vector3 = basis * Vector3(_facing * 1.0, 0.05, 0.0)
	var target: Vector3 = p + arm
	if point.distance_to(target) > float(session.profile.grab_reach_m) * 2.0:
		release_object()
		return
	var hand_velocity: Vector3 = velocity + Vector3(0.0, 0.0, -state.angular_velocity).cross(arm)
	var force: Vector3 = ((target - point) * float(session.profile.grab_stiffness_n_m) + (hand_velocity - _point_velocity(body, point)) * float(session.profile.grab_damping_ns_m)).limit_length(float(session.profile.grab_max_force_n))
	body.apply_force(canvas(force), canvas(point) - body.global_position)
	state.apply_force(canvas(-force), canvas(arm))

func _update_compact(compact: bool, p: Vector3, transform_now: Transform2D) -> void:
	var height: float = float(session.profile.compact_height_m) if compact else float(session.profile.height_m)
	if is_equal_approx(height, _height_m):
		_standing_clear_ticks = 0
		return
	if height > _height_m:
		var probe := CapsuleShape2D.new()
		probe.radius = float(session.profile.radius_m) * PPM * 0.96
		probe.height = (height - 0.05) * PPM
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = probe
		query.transform = transform_now
		query.collision_mask = collision_mask
		query.exclude = [get_rid()]
		if not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
			_standing_clear_ticks = 0
			return
		_standing_clear_ticks += 1
		if _standing_clear_ticks < 2:
			return
	_standing_clear_ticks = 0
	_height_m = height
	_shape.set_deferred("height", height * PPM)
	_collision.set_deferred("position", Vector2(0.0, (float(session.profile.height_m) - height) * PPM * 0.5))

func _draw() -> void:
	var h: float = _height_m * PPM
	var color := Color(0.72, 0.8, 0.83)
	var sway: float = sin(_gait) * 7.0 if grounded or magnetic else 2.0
	draw_style_box(_suit_box(color), Rect2(Vector2(-17, -h * 0.34), Vector2(34, h * 0.56)))
	draw_circle(Vector2(0, -h * 0.36), 18, color)
	draw_circle(Vector2(_facing * 4.0, -h * 0.37), 12, Color(0.10, 0.32, 0.4))
	draw_line(Vector2(-9, h * 0.2), Vector2(-12 + sway, h * 0.48), color, 9, true)
	draw_line(Vector2(9, h * 0.2), Vector2(12 - sway, h * 0.48), color, 9, true)
	draw_line(Vector2(-17, -h * 0.19), Vector2(-27 - sway * 0.4, h * 0.1), color, 7, true)
	draw_line(Vector2(17, -h * 0.19), Vector2(27 + sway * 0.4, h * 0.1), color, 7, true)
	var boot := Color(0.15, 0.9, 0.8) if session.boots_armed else Color(0.25, 0.3, 0.35)
	draw_line(Vector2(-18 + sway, h * 0.48), Vector2(-4 + sway, h * 0.48), boot, 7, true)
	draw_line(Vector2(4 - sway, h * 0.48), Vector2(18 - sway, h * 0.48), boot, 7, true)
	var thrust: Vector3 = last_plan.get("propulsion_accel_m_s2", Vector3.ZERO)
	if thrust.length() > 0.05:
		var local_thrust: Vector2 = canvas(thrust).rotated(-global_rotation).normalized()
		draw_line(Vector2.ZERO - local_thrust * 22, -local_thrust * (34.0 + thrust.length() * 7.0), Color(0.45, 0.8, 1.0), 5, true)
	var anchor: Object = _valid(_tether_anchor)
	if session.tether.active and anchor is Node2D:
		var endpoint: Vector2 = to_local(anchor.to_global(canvas(_tether_local_m)))
		var mid: Vector2 = endpoint * 0.5 + Vector2(0, maxf(0.0, session.tether.rest_length_m * PPM - endpoint.length()) * 0.25)
		draw_polyline(PackedVector2Array([Vector2.ZERO, mid, endpoint]), Color(0.9, 0.65, 0.3), 2.0, true)

func _suit_box(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 7
	style.corner_radius_bottom_right = 7
	return style

static func _array(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

static func _valid(reference: WeakRef) -> Object:
	return reference.get_ref() if reference != null else null
