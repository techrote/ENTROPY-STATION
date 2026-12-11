extends SceneTree
## Numerical plans plus real backend bodies, forces, ground contact and attachments.
const Actor2 = preload("res://gameplay/actors/experimental/support_exchange_2d.gd")
const Actor3 = preload("res://gameplay/actors/experimental/support_exchange_3d.gd")
const Profiles = preload("res://gameplay/actors/control_profile.gd")
const Motor = preload("res://gameplay/actors/astronaut_motor.gd")
const Tether = preload("res://gameplay/equipment/physical_tether.gd")
const Session = preload("res://gameplay/actors/actor_session.gd")
var checks: int = 0
var failures: int = 0
var sequence: int = 0
var metrics: Dictionary = {}
var retained_failures: Array[String] = []
var world: Node

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		retained_failures.append(message)
		push_error("ACTORS: " + message)

func _near(actual: float, expected: float, tolerance: float, message: String) -> void:
	_check(absf(actual - expected) <= tolerance, message + ": " + str(actual) + " expected " + str(expected))

func _pure() -> void:
	var profile: Dictionary = Profiles.make()
	var motor = Motor.new()
	var view := {"velocity_m_s": Vector3.ZERO, "gravity_m_s2": Vector3.ZERO,
		"basis": Basis.IDENTITY, "angular_velocity_rad_s": Vector3.ZERO,
		"translation_assist": false, "rotation_assist": false}
	var out: Dictionary = motor.plan(view, {"move": Vector3.RIGHT}, profile, 1.0 / 60.0)
	_near(out.acceleration_m_s2.x, profile.eva_accel_m_s2, 0.000001, "suit linear force / mass")
	view.velocity_m_s = Vector3(3.0, -2.0, 4.0)
	out = motor.plan(view, {}, profile, 1.0 / 60.0)
	_check(out.acceleration_m_s2 == Vector3.ZERO, "inertial mode retains momentum with released controls")
	view.translation_assist = true
	out = motor.plan(view, {}, profile, 1.0 / 60.0)
	_check(out.acceleration_m_s2.dot(view.velocity_m_s) < 0.0, "translation assistance brakes against velocity")
	_near(out.acceleration_m_s2.length(), profile.eva_accel_m_s2, 0.00001, "assistance force bounded")
	view.rotation_assist = true
	view.angular_velocity_rad_s = Vector3(1.0, -2.0, 3.0)
	out = motor.plan(view, {"brake": true}, profile, 1.0 / 60.0)
	_check(out.angular_accel_rad_s2.dot(view.angular_velocity_rad_s) < 0.0, "tumble recovery dissipates angular motion")
	view.can_thrust = false
	out = motor.plan(view, {"move": Vector3.ONE, "rotate": Vector3.ONE}, profile, 1.0 / 60.0)
	_check(out.acceleration_m_s2 == Vector3.ZERO and out.angular_accel_rad_s2 == Vector3.ZERO, "depleted suit cannot create thrust")
	var walking := {"velocity_m_s": Vector3.ZERO, "gravity_m_s2": Vector3(0.0, -9.81, 0.0),
		"basis": Basis.IDENTITY, "up": Vector3.UP, "right": Vector3.RIGHT, "supported": true}
	var jumper = Motor.new()
	out = jumper.plan(walking, {"jump": true}, profile, 1.0 / 60.0)
	_near(out.jump_delta_m_s.y, profile.jump_speed_m_s, 0.000001, "contact-scoped jump")
	out = jumper.plan(walking, {"jump": true}, profile, 1.0 / 60.0)
	_check(not out.jumped, "holding jump does not mint repeated impulses")
	walking.supported = false
	for i: int in range(30):
		jumper.plan(walking, {"jump": false}, profile, 1.0 / 60.0)
	out = jumper.plan(walking, {"jump": true}, profile, 1.0 / 60.0)
	_check(not out.jumped, "uncontacted actor cannot double jump")
	var upside_down := {"velocity_m_s": Vector3.ZERO, "gravity_m_s2": Vector3(0.0, -9.81, 0.0),
		"basis": Basis(Vector3.BACK, PI), "up": Vector3.UP, "right": Vector3.RIGHT,
		"supported": true, "planar": true}
	out = Motor.new().plan(upside_down, {}, profile, 1.0 / 60.0)
	_check(out.angular_accel_rad_s2.length() > 0.1, "180-degree inversion has deterministic recovery axis")
	var wall := {"velocity_m_s": Vector3.ZERO, "gravity_m_s2": Vector3.ZERO,
		"basis": Basis(Vector3.BACK, -PI / 2.0), "up": Vector3.RIGHT,
		"right": Vector3.DOWN, "magnetic": true, "support_distance_m": 0.9, "standing_distance_m": 0.9}
	out = Motor.new().plan(wall, {"move": Vector3.RIGHT}, profile, 1.0 / 60.0)
	_check(out.acceleration_m_s2.x < 0.0 and out.acceleration_m_s2.y < 0.0, "magnetic locomotion uses surface orientation")
	var session = Session.new()
	session.configure("salvager")
	var current: int = Engine.get_physics_frames()
	_check(session.submit({"tick": current, "sequence": 1, "generation": 4, "move": Vector3.ONE}, 4, current), "generation-fenced input accepted")
	_check(not session.submit({"tick": current, "sequence": 1, "generation": 4}, 4, current), "duplicate input rejected")
	_check(not session.submit({"tick": current, "sequence": 2, "generation": 3}, 4, current), "stale input generation rejected")
	_check(not session.submit({"tick": current + 100, "sequence": 2, "generation": 4}, 4, current), "future input rejected")
	_check(not session.submit({"tick": current, "sequence": 2, "generation": 4, "move": Vector3(INF, 0.0, 0.0)}, 4, current), "nonfinite input rejected")
	_check(Vector3(session.input_at(current + 20).move) == Vector3.ZERO, "input lease expires")
	var rope = Tether.new()
	_check(rope.attach("anchor", 5.0), "tether admission")
	var r: Dictionary = rope.evaluate(Vector3.ZERO, Vector3.ZERO, Vector3(4.0, 0.0, 0.0), Vector3.ZERO, 0.0, 1.0 / 60.0)
	_check(r.force_n == Vector3.ZERO, "slack rope never pushes")
	r = rope.evaluate(Vector3.ZERO, Vector3.ZERO, Vector3(6.0, 0.0, 0.0), Vector3.ZERO, 0.0, 1.0 / 60.0)
	_near(r.tension_n, 1800.0, 0.00001, "tether stiffness")
	_check((Vector3(r.force_n) + Vector3(r.reaction_n)).length() < 0.000001, "tether action and reaction")
	r = rope.evaluate(Vector3.ZERO, Vector3.RIGHT, Vector3(6.0, 0.0, 0.0), Vector3.RIGHT, 0.0, 1.0 / 60.0)
	_near(r.tension_n, 1800.0, 0.00001, "tether moving-frame invariance")
	r = rope.evaluate(Vector3.ZERO, Vector3.ZERO, Vector3(6.0, 0.0, 0.0), Vector3.ZERO, 1.0, 1.0 / 60.0)
	_check(r.work_j <= rope.reel_power_w / 60.0 + 0.00001, "reel respects instantaneous motor work budget")
	r = rope.evaluate(Vector3.ZERO, Vector3.ZERO, Vector3(20.0, 0.0, 0.0), Vector3.ZERO, 0.0, 1.0 / 60.0)
	_check(r.broken and not rope.active, "excessive tension breaks tether without unbounded impulse")

func _feed(actor: Node, command: Dictionary) -> void:
	sequence += 1
	var value: Dictionary = command.duplicate()
	value.tick = Engine.get_physics_frames()
	value.sequence = sequence
	value.generation = actor.generation
	actor.submit_input(value)

func _step(frames: int, controls: Array = []) -> int:
	var start_tick: int = Engine.get_physics_frames()
	for frame: int in range(frames):
		for pair: Array in controls:
			_feed(pair[0], pair[1])
		await physics_frame
		await process_frame
	return Engine.get_physics_frames() - start_tick

func _floor2(position_m: Vector3, size_m: Vector2, magnetic_surface: bool = false) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = Actor2.canvas(position_m)
	body.collision_layer = 1
	body.set_meta("es_magnetic", magnetic_surface)
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size_m * 64.0
	collision.shape = shape
	body.add_child(collision)
	world.add_child(body)
	return body

func _floor3(position_m: Vector3, size_m: Vector3, magnetic_surface: bool = false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position_m
	body.collision_layer = 1
	body.set_meta("es_magnetic", magnetic_surface)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size_m
	collision.shape = shape
	body.add_child(collision)
	world.add_child(body)
	return body

func _cargo2(position_m: Vector3) -> RigidBody2D:
	var body := RigidBody2D.new()
	body.position = Actor2.canvas(position_m)
	body.mass = 100.0
	body.gravity_scale = 0.0
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.collision_layer = 4
	var shape := CircleShape2D.new()
	shape.radius = 0.3 * 64.0
	var collision := CollisionShape2D.new()
	collision.shape = shape
	body.add_child(collision)
	world.add_child(body)
	return body

func _cargo3(position_m: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.position = position_m
	body.mass = 100.0
	body.gravity_scale = 0.0
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.collision_layer = 4
	var shape := SphereShape3D.new()
	shape.radius = 0.3
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	world.add_child(body)
	return body

func _ground_recovery() -> void:
	_floor2(Vector3(-123.0, -0.5, 0.0), Vector2(22.0, 1.0), true)
	_floor3(Vector3(-123.0, -0.5, 0.0), Vector3(22.0, 1.0, 10.0), true)
	var suits: Array = []
	for index: int in range(2):
		var angle: float = PI / 2.0 if index == 0 else PI
		var p := Vector3(-120.0 - index * 6.0, 0.35 if index == 0 else 0.95, 0.0)
		var suit2 = Actor2.new()
		suit2.configure("test:righting2:" + str(index), p)
		suit2.rotation = -angle
		world.add_child(suit2)
		var suit3 = Actor3.new()
		suit3.configure("test:righting3:" + str(index), p)
		suit3.quaternion = Quaternion(Vector3.BACK, angle)
		suit3.set_gravity(Vector3(0.0, -9.81, 0.0))
		world.add_child(suit3)
		suits.append([suit2, suit3])
	await _step(180)
	var errors: Array = []
	for index: int in range(suits.size()):
		var suit2 = suits[index][0]
		var suit3 = suits[index][1]
		var dot2: float = Basis(Vector3.BACK, -suit2.global_rotation).y.dot(Vector3.UP)
		var dot3: float = suit3.global_transform.basis.y.dot(Vector3.UP)
		errors.append([rad_to_deg(acos(clampf(dot2, -1.0, 1.0))), rad_to_deg(acos(clampf(dot3, -1.0, 1.0)))])
		_check(dot2 > cos(0.1), "2D real ground self-righting from " + ("horizontal" if index == 0 else "inverted"))
		_check(dot3 > cos(0.1), "3D real ground self-righting from " + ("horizontal" if index == 0 else "inverted"))
		_check(Actor2.canonical(suit2.global_position).y > 0.84 and suit3.global_position.y > 0.84, "recovered suit stands on its feet " + str(index))
		suit2.queue_free()
		suit3.queue_free()
	metrics.ground_recovery_error_degrees = errors
	await process_frame

func _occupancy_restore_and_clearance() -> void:
	var seat2 = Actor2.new()
	seat2.configure("test:restored-seat2", Vector3(200.0, 8.0, 0.0))
	seat2.set_gravity(Vector3.ZERO)
	world.add_child(seat2)
	var seat3 = Actor3.new()
	seat3.configure("test:restored-seat3", Vector3(200.0, 8.0, 0.0))
	world.add_child(seat3)
	var hatch2 := _floor2(Vector3(210.0, 8.0, 0.0), Vector2(1.0, 1.0))
	var hatch3 := _floor3(Vector3(210.0, 8.0, 0.0), Vector3.ONE)
	await _step(3)
	for seat: Node in [seat2, seat3]:
		var record: Dictionary = seat.export_physical_state()
		record.vehicle_id = "ship:restored"
		_check(seat.import_physical_state(record), "seated persistent state admitted " + seat.entity_id)
		_check(seat.freeze and not seat.visible and seat.collision_layer == 0 and seat.collision_mask == 0, "restored seat has no independent physical participation " + seat.entity_id)
		seat.freeze = false
		seat.visible = true
		seat.collision_layer = 2
		seat.collision_mask = 13
		seat.set_physics_authority(true)
		_check(seat.freeze and not seat.visible and seat.collision_layer == 0 and seat.collision_mask == 0, "domain reactivation preserves seated exclusion " + seat.entity_id)
		var snapshot: Dictionary = seat.snapshot()
		var json_record: Dictionary = JSON.parse_string(JSON.stringify(snapshot))
		_check(seat.import_snapshot(json_record), "actor JSON snapshot roundtrip preserves schema and generation " + seat.entity_id)
		_check(seat.import_snapshot(snapshot) and seat.freeze and not seat.visible and seat.collision_layer == 0, "full seated snapshot restoration preserves exclusion " + seat.entity_id)
		_check(not seat.attach_tether(hatch2 if seat == seat2 else hatch3), "seated astronaut cannot create an independent tether " + seat.entity_id)
		var before: Dictionary = seat.export_physical_state()
		_check(not seat.import_physical_state({"vehicle_id": {"invalid": true}}), "malformed seat identity rejected " + seat.entity_id)
		_check(seat.export_physical_state() == before, "rejected seat restore is atomic " + seat.entity_id)
		_check(not seat.can_exit_vehicle(Vector3(210.0, 8.0, 0.0), Vector3.ZERO), "actual blocked hatch refuses departure " + seat.entity_id)
		_check(not seat.exit_vehicle(Vector3(210.0, 8.0, 0.0), Vector3.ZERO), "blocked departure cannot remove actor occupancy " + seat.entity_id)
		_check(seat.session.vehicle_id == "ship:restored" and seat.freeze, "blocked departure retains seat transaction " + seat.entity_id)
		_check(seat.can_exit_vehicle(Vector3(215.0, 8.0, 0.0), Vector3.RIGHT), "clear hatch admits projected departure " + seat.entity_id)
		_check(seat.exit_vehicle(Vector3(215.0, 8.0, 0.0), Vector3.RIGHT), "clear departure commits actor participation " + seat.entity_id)
		_check(not seat.freeze and seat.visible and seat.collision_layer == 2 and seat.collision_mask == 13, "departure restores original collision channels " + seat.entity_id)
		seat.set_physics_authority(false)
		_check(seat.freeze and not seat.visible and seat.collision_layer == 0, "inactive actor cannot participate independently " + seat.entity_id)
		seat.set_physics_authority(true)
		_check(not seat.freeze and seat.visible and seat.collision_layer == 2, "unseated reactivation restores participation " + seat.entity_id)
		seat.queue_free()
	await process_frame

func _adversarial_traversal() -> void:
	_floor2(Vector3(-80.0, -0.5, 0.0), Vector2(12.0, 1.0))
	_floor3(Vector3(-80.0, -0.5, 0.0), Vector3(12.0, 1.0, 12.0))
	var suit2 = Actor2.new()
	suit2.configure("test:compact2", Vector3(-80.0, 0.95, 0.0))
	world.add_child(suit2)
	var suit3 = Actor3.new()
	suit3.configure("test:compact3", Vector3(-80.0, 0.95, 0.0))
	suit3.set_gravity(Vector3(0.0, -9.81, 0.0))
	world.add_child(suit3)
	await _step(40)
	await _step(8, [[suit2, {"crouch": true}], [suit3, {"crouch": true}]])
	_check(is_equal_approx(suit2._height_m, 1.15) and is_equal_approx(suit3._height_m, 1.15), "compact traversal changes both actual capsules")
	var roof2 := _floor2(Vector3(-80.0, 1.48, 0.0), Vector2(3.0, 0.25))
	var roof3 := _floor3(Vector3(-80.0, 1.48, 0.0), Vector3(3.0, 0.25, 3.0))
	await _step(1, [[suit2, {}], [suit3, {}]])
	_check(is_equal_approx(suit2._height_m, 1.15) and is_equal_approx(suit3._height_m, 1.15), "immediately published hatch blocks premature standing")
	await _step(30)
	_check(is_equal_approx(suit2._height_m, 1.15) and is_equal_approx(suit3._height_m, 1.15), "established hatch volume blocks standing")
	roof2.queue_free()
	roof3.queue_free()
	await _step(6)
	_check(is_equal_approx(suit2._height_m, 1.8) and is_equal_approx(suit3._height_m, 1.8), "clear hatch restores full capsule after two observations")
	suit2.queue_free()
	suit3.queue_free()
	var wall2 := _floor2(Vector3(-100.0, 2.0, 0.0), Vector2(0.4, 4.0))
	wall2.set_meta("es_climb", true)
	var wall3 := _floor3(Vector3(-100.0, 2.0, 0.0), Vector3(4.0, 4.0, 0.4))
	wall3.set_meta("es_climb", true)
	var climb2 = Actor2.new()
	climb2.configure("test:climb2", Vector3(-99.18, 0.9, 0.0))
	world.add_child(climb2)
	var climb3 = Actor3.new()
	climb3.configure("test:climb3", Vector3(-100.0, 0.9, 0.95))
	climb3.set_gravity(Vector3(0.0, -9.81, 0.0))
	world.add_child(climb3)
	await _step(60, [[climb2, {"move": Vector3.UP, "climb": true}], [climb3, {"move": Vector3.FORWARD, "climb": true}]])
	_check(climb2.climbing and climb3.climbing, "marked handholds enable both dimensional climbing modes")
	_check(Actor2.canonical(climb2.global_position).y > 1.8 and climb3.global_position.y > 1.8, "climbing physically lifts both suits against gravity")
	metrics.climb_2d_m = Actor2.canonical(climb2.global_position).y - 0.9
	metrics.climb_3d_m = climb3.global_position.y - 0.9
	for body: Node in [climb2, climb3, wall2, wall3]:
		body.queue_free()
	await process_frame

func _adversarial_handles() -> void:
	var suit2 = Actor2.new()
	suit2.configure("test:handle2", Vector3(100.0, 8.0, 0.0), "inertial")
	suit2.set_gravity(Vector3.ZERO)
	world.add_child(suit2)
	var suit3 = Actor3.new()
	suit3.configure("test:handle3", Vector3(100.0, 8.0, 0.0), "inertial")
	world.add_child(suit3)
	var box2 := _cargo2(Vector3(102.0, 8.0, 0.0))
	var box3 := _cargo3(Vector3(100.0, 8.0, -2.0))
	await _step(2)
	_check(not suit2.grab_body(box2, Vector3(NAN, 0.0, 0.0)) and not suit3.grab_body(box3, Vector3(NAN, 0.0, 0.0)), "nonfinite handle points rejected")
	_check(suit2.grab_body(box2) and suit3.grab_body(box3), "physical handle admission in both dimensions")
	_check(suit2.grip_state().active and suit3.grip_state().active, "grip telemetry reports actual admitted handles")
	_check(suit2.snapshot().state.grip.point_m.size() == 3 and suit3.snapshot().state.grip.point_m.size() == 3, "grip telemetry uses serializable canonical points")
	_check(not suit2.grab_body(box2) and not suit3.grab_body(box3), "duplicate grip cannot leak collision exceptions")
	_check(not suit2.can_transfer_domain("3d") and not suit3.can_transfer_domain("2d"), "gripped object blocks independent suit ownership transfer")
	await _step(90)
	var momentum2: Vector3 = Actor2.canonical(suit2.linear_velocity) * suit2.mass + Actor2.canonical(box2.linear_velocity) * box2.mass
	var momentum3: Vector3 = suit3.linear_velocity * suit3.mass + box3.linear_velocity * box3.mass
	metrics.grip_pair_momentum_2d_kg_m_s = momentum2.length()
	metrics.grip_pair_momentum_3d_kg_m_s = momentum3.length()
	_check(momentum2.length() < 5.0 and momentum3.length() < 5.0, "handle force retains action and reaction on both masses")
	_check(Actor2.canonical(suit2.global_position).x > 100.05 and suit3.global_position.z < -0.05, "heavy cargo manipulation reacts on the astronaut")
	box2.freeze = true
	box3.freeze = true
	await _step(4)
	_check(not suit2.has_active_constraints() and not suit3.has_active_constraints(), "retiring cargo authority releases grips")
	_check(not suit2.grip_state().active and not suit3.grip_state().active, "grip telemetry clears when cargo authority retires")
	_check(not box2 in suit2.get_collision_exceptions() and not box3 in suit3.get_collision_exceptions(), "grip retirement removes collision exceptions")
	box2.freeze = false
	box3.freeze = false
	for iteration: int in range(16):
		_check(suit2.grab_body(box2) and suit3.grab_body(box3), "repeat handle admission " + str(iteration))
		suit2.release_object()
		suit3.release_object()
	_check(suit2.get_collision_exceptions().is_empty() and suit3.get_collision_exceptions().is_empty(), "repeated detach has no remaining exclusions")
	var before: Dictionary = suit2.export_physical_state()
	_check(not suit2.import_physical_state({"propellant_ns": {"invalid": true}}), "malformed resource state rejected without coercion")
	_check(not suit2.import_physical_state({"equipment_ids": [""]}), "invalid stable equipment reference rejected")
	_check(suit2.export_physical_state() == before, "rejected state import is atomic")
	_check(not suit2.apply_hazard_force(Vector3(0.0, 0.0, 10.0)), "planar hazard adapter rejects unrepresented force component")
	sequence += 1
	_check(not suit2.submit_input({"tick": Engine.get_physics_frames(), "sequence": sequence, "generation": 0, "move": Vector3.BACK}), "planar input rejects unrepresented direction")
	suit2.set_physics_authority(false)
	sequence += 1
	_check(not suit2.submit_input({"tick": Engine.get_physics_frames(), "sequence": sequence, "generation": 0}), "inactive source cannot accept gameplay commands")
	for body: Node in [suit2, suit3, box2, box3]:
		body.queue_free()
	await process_frame

func _contact_free_exchange(actor_first: bool) -> void:
	var origin := Vector3(600.0, 0.0, 0.0)
	var a2: RigidBody2D
	var a3: RigidBody3D
	if actor_first:
		a2 = _cargo2(origin + Vector3(0.0, 1.4, 0.0))
		a3 = _cargo3(origin + Vector3(0.0, 1.4, 0.0))
	var b2: RigidBody2D = _cargo2(origin)
	var b3: RigidBody3D = _cargo3(origin)
	if not actor_first:
		a2 = _cargo2(origin + Vector3(0.0, 1.4, 0.0))
		a3 = _cargo3(origin + Vector3(0.0, 1.4, 0.0))
	a2.inertia = 30.4133333333333 * 64.0 * 64.0
	a3.inertia = Vector3(29.56, 5.12, 29.56)
	b2.mass = 1000.0
	b3.mass = 1000.0
	b2.inertia = b2.mass * 401.0 / 12.0 * 64.0 * 64.0
	b3.inertia = Vector3(17.0, 416.0, 401.0) * b3.mass / 12.0
	for body: Node in [a2, a3, b2, b3]:
		body.set("collision_layer", 0)
		body.set("collision_mask", 0)
		body.set("can_sleep", false)
	var drive = preload("res://tests/physical/actors_pair_force_driver.gd").new()
	drive.actor_2d = a2
	drive.actor_3d = a3
	drive.support_2d = b2
	drive.support_3d = b3
	world.add_child(drive)
	await _step(4)
	var initial: Dictionary = _measure_pair(a2, b2, a3, b3, origin)
	drive.enabled = true
	await _step(120)
	drive.enabled = false
	var loaded: Dictionary = _measure_pair(a2, b2, a3, b3, origin)
	await _step(6)
	var flushed: Dictionary = _measure_pair(a2, b2, a3, b3, origin)
	var label: String = "contact_free_actor_first" if actor_first else "contact_free_support_first"
	_check(drive.applied_ticks > 0 and absf(drive.applied_seconds - float(drive.applied_ticks) / float(Engine.physics_ticks_per_second)) < 0.000001, label + " actual pair-force callback duration is measured")
	_check(loaded.linear_momentum_kg_m_s[0] < 0.05 and loaded.linear_momentum_kg_m_s[1] < 0.05, label + " loaded linear momentum closes within 0.05 Ns")
	_check(loaded.angular_momentum_kg_m2_s[0] < 0.05 and loaded.angular_momentum_kg_m2_s[1] < 0.05, label + " loaded torque closes within 0.05 kg m2/s")
	_check(flushed.linear_momentum_kg_m_s[0] < 0.05 and flushed.linear_momentum_kg_m_s[1] < 0.05, label + " no-force linear momentum remains closed")
	_check(flushed.angular_momentum_kg_m2_s[0] < 0.05 and flushed.angular_momentum_kg_m2_s[1] < 0.05, label + " no-force angular momentum remains closed")
	var impulse_x: float = drive.force_n.x * drive.applied_seconds
	_check(absf(Actor2.canonical(a2.linear_velocity).x - impulse_x / a2.mass) < 0.002 and absf(a3.linear_velocity.x - impulse_x / a3.mass) < 0.002, label + " both actors receive the measured force impulse")
	_check(absf(Actor2.canonical(b2.linear_velocity).x + impulse_x / b2.mass) < 0.002 and absf(b3.linear_velocity.x + impulse_x / b3.mass) < 0.002, label + " both supports receive the opposite measured impulse")
	metrics[label] = {"initial": initial, "loaded": loaded, "flushed": flushed, "applied_ticks": drive.applied_ticks,
		"applied_seconds": drive.applied_seconds, "force_n": Actor3._array(drive.force_n), "own_torque_nm": Actor3._array(drive.torque_nm),
		"contacts_enabled": false, "actor_callbacks_present": false}
	for body: Node in [drive, a2, a3, b2, b3]:
		body.queue_free()
	await _step(3)

func _rotation_state(body2: RigidBody2D, body3: RigidBody3D) -> Dictionary:
	var angular2: float = -body2.angular_velocity * body2.inertia / (64.0 * 64.0)
	var basis: Basis = body3.global_basis.orthonormalized()
	var angular3: Vector3 = basis * (body3.inertia * (basis.transposed() * body3.angular_velocity))
	var direct: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(body3.get_rid())
	var server_angular := Vector3.ZERO
	if direct != null:
		server_angular = direct.inverse_inertia_tensor.inverse() * direct.angular_velocity
	return {"angular_2d_kg_m2_s": angular2, "angular_3d_kg_m2_s": Actor3._array(angular3),
		"angular_3d_vector": angular3, "kinetic_3d_j": 0.5 * body3.angular_velocity.dot(angular3),
		"server_angular_3d_kg_m2_s": Actor3._array(server_angular), "server_available": direct != null}

func _free_rotation_controls() -> void:
	var rotor2: RigidBody2D = _cargo2(Vector3(700.0, 30.0, 0.0))
	var rotor3: RigidBody3D = _cargo3(Vector3(700.0, 30.0, 0.0))
	rotor2.inertia = 30.4133333333333 * 64.0 * 64.0
	rotor3.inertia = Vector3(29.56, 5.12, 29.56)
	for body: Node in [rotor2, rotor3]:
		body.set("collision_layer", 0)
		body.set("collision_mask", 0)
		body.set("can_sleep", false)
	await _step(3)
	rotor2.angular_velocity = -0.7
	rotor3.angular_velocity = Vector3(0.4, 0.7, 0.2)
	await _step(1)
	var first: Dictionary = _rotation_state(rotor2, rotor3)
	var start: int = Engine.get_physics_frames()
	await _step(600)
	var last: Dictionary = _rotation_state(rotor2, rotor3)
	var actual_ticks: int = Engine.get_physics_frames() - start
	var drift2: float = absf(float(last.angular_2d_kg_m2_s) - float(first.angular_2d_kg_m2_s))
	var drift3: float = Vector3(last.angular_3d_vector).distance_to(first.angular_3d_vector)
	var energy_drift: float = absf(float(last.kinetic_3d_j) - float(first.kinetic_3d_j)) / maxf(float(first.kinetic_3d_j), 0.000001)
	_check(actual_ticks >= 600, "free rotation samples at least 600 actual physics ticks")
	_check(drift2 < 0.0001, "torque-free planar body preserves scalar angular momentum")
	_check(drift3 < 0.05, "torque-free anisotropic volumetric body preserves world angular momentum")
	_check(energy_drift < 0.005, "torque-free anisotropic kinetic energy changes by less than 0.5 percent")
	first.erase("angular_3d_vector")
	last.erase("angular_3d_vector")
	metrics.free_rotation = {"initial": first, "final": last, "actual_ticks": actual_ticks,
		"seconds": float(actual_ticks) / float(Engine.physics_ticks_per_second), "angular_momentum_drift_kg_m2_s": [drift2, drift3],
		"kinetic_energy_relative_change": energy_drift, "contacts_enabled": false, "external_torques": false}
	rotor2.queue_free()
	rotor3.queue_free()
	await _step(3)

func _run() -> void:
	var backend2: String = PhysicsServer2D.get_class()
	var backend3: String = PhysicsServer3D.get_class()
	_check(backend2 == "RapierPhysicsServer2D" and backend3 == "RapierPhysicsServer3D", "actual simultaneous Rapier required")
	world = Node.new()
	root.add_child(world)
	var before: int = get_node_count()
	await _case(false)
	await _case(true)
	await _contact_free_exchange(false)
	await _contact_free_exchange(true)
	await _free_rotation_controls()
	await _fixed_duration_sweep()
	await _mass_publication_controls()
	_check(get_node_count() == before, "both creation orders retire all bodies")
	print("ES_PHYSICAL_RESULT " + JSON.stringify({"suite": "actors_support_exchange_experiment",
		"checks": checks, "failures": failures, "retained_failures": retained_failures,
		"backend_2d": backend2, "backend_3d": backend3, "metrics": metrics,
		"status": "isolated_candidate_not_selected_actor"}))
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)

func _spawn_suit2(origin: Vector3) -> RigidBody2D:
	var body = Actor2.new()
	body.configure("experiment:suit2", origin + Vector3(0.0, 1.4, 0.0), "inertial")
	body.set_gravity(Vector3.ZERO)
	body.session.boots_armed = true
	world.add_child(body)
	return body

func _spawn_suit3(origin: Vector3) -> RigidBody3D:
	var body = Actor3.new()
	body.configure("experiment:suit3", origin + Vector3(0.0, 1.4, 0.0), "inertial")
	body.session.boots_armed = true
	world.add_child(body)
	return body

func _measure_pair(suit2: RigidBody2D, pad2: RigidBody2D, suit3: RigidBody3D, pad3: RigidBody3D, origin: Vector3) -> Dictionary:
	var p2: Vector3 = Actor2.canonical(suit2.linear_velocity) * suit2.mass + Actor2.canonical(pad2.linear_velocity) * pad2.mass
	var p3: Vector3 = suit3.linear_velocity * suit3.mass + pad3.linear_velocity * pad3.mass
	var l2: float = 0.0
	for body: RigidBody2D in [suit2, pad2]:
		l2 += (Actor2.canonical(body.global_position) - origin).cross(Actor2.canonical(body.linear_velocity) * body.mass).z - body.angular_velocity * body.inertia / (64.0 * 64.0)
	var l3 := Vector3.ZERO
	for body: RigidBody3D in [suit3, pad3]:
		var basis: Basis = body.global_basis.orthonormalized()
		l3 += (body.global_position - origin).cross(body.linear_velocity * body.mass) + basis * (body.inertia * (basis.inverse() * body.angular_velocity))
	var raw_p2 := Vector3.ZERO
	var raw_p3 := Vector3.ZERO
	var raw_l2: float = 0.0
	var raw_l3 := Vector3.ZERO
	var raw_available: bool = true
	for body: RigidBody2D in [suit2, pad2]:
		var state: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(body.get_rid())
		if state == null or state.inverse_mass <= 0.0 or state.inverse_inertia <= 0.0:
			raw_available = false
			continue
		var com: Vector3 = Actor2.canonical(state.transform.origin + state.center_of_mass)
		var momentum: Vector3 = Actor2.canonical(state.linear_velocity) / state.inverse_mass
		raw_p2 += momentum
		raw_l2 += (com - origin).cross(momentum).z - state.angular_velocity / state.inverse_inertia / (64.0 * 64.0)
	for body: RigidBody3D in [suit3, pad3]:
		var state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(body.get_rid())
		if state == null or state.inverse_mass <= 0.0:
			raw_available = false
			continue
		var com: Vector3 = state.transform.origin + state.center_of_mass
		var momentum: Vector3 = state.linear_velocity / state.inverse_mass
		raw_p3 += momentum
		raw_l3 += (com - origin).cross(momentum) + state.inverse_inertia_tensor.inverse() * state.angular_velocity
	return {"linear_momentum_kg_m_s": [p2.length(), p3.length()], "angular_momentum_kg_m2_s": [absf(l2), l3.length()],
		"direct_server_available": raw_available, "direct_server_linear_momentum_kg_m_s": [raw_p2.length(), raw_p3.length()],
		"direct_server_angular_momentum_kg_m2_s": [absf(raw_l2), raw_l3.length()]}

func _case(actor_first: bool) -> void:
	var origin := Vector3(500.0, 0.0, 0.0)
	var suit2: RigidBody2D
	var suit3: RigidBody3D
	if actor_first:
		suit2 = _spawn_suit2(origin)
		suit3 = _spawn_suit3(origin)
	var pad2 := _cargo2(origin)
	pad2.mass = 1000.0
	pad2.inertia = pad2.mass * 401.0 / 12.0 * 64.0 * 64.0
	pad2.set_meta("es_magnetic", true)
	var shape2 := RectangleShape2D.new()
	shape2.size = Vector2(20.0, 1.0) * 64.0
	pad2.get_child(0).shape = shape2
	var pad3 := _cargo3(origin)
	pad3.mass = 1000.0
	pad3.inertia = Vector3(17.0, 416.0, 401.0) * pad3.mass / 12.0
	pad3.set_meta("es_magnetic", true)
	var shape3 := BoxShape3D.new()
	shape3.size = Vector3(20.0, 1.0, 4.0)
	pad3.get_child(0).shape = shape3
	if not actor_first:
		suit2 = _spawn_suit2(origin)
		suit3 = _spawn_suit3(origin)
	var order: String = "actor_first" if actor_first else "support_first"
	var started: int = Engine.get_physics_frames()
	await _step(12)
	var initial: Dictionary = _measure_pair(suit2, pad2, suit3, pad3, origin)
	await _step(120, [[suit2, {"move": Vector3.RIGHT}], [suit3, {"move": Vector3.RIGHT}]])
	var loaded: Dictionary = _measure_pair(suit2, pad2, suit3, pad3, origin)
	_check(suit2.magnetic and suit3.magnetic, order + " fixture retains actual contact")
	_check(Actor2.canonical(suit2.global_position).x > 503.0 and suit3.global_position.x > 503.0, order + " fixture traverses")
	_check(loaded.linear_momentum_kg_m_s[0] < 0.05 and loaded.linear_momentum_kg_m_s[1] < 0.05, order + " pair linear exchange within 0.05 Ns")
	_check(loaded.angular_momentum_kg_m2_s[0] < 2.0 and loaded.angular_momentum_kg_m2_s[1] < 2.0, order + " pair force/torque closure within 2 kg m2/s")
	suit2.session.boots_armed = false
	suit3.session.boots_armed = false
	await _step(6, [[suit2, {}], [suit3, {}]])
	var flushed: Dictionary = _measure_pair(suit2, pad2, suit3, pad3, origin)
	_check(flushed.linear_momentum_kg_m_s[0] < 0.05 and flushed.linear_momentum_kg_m_s[1] < 0.05, order + " no-force flush retains linear closure")
	_check(flushed.angular_momentum_kg_m2_s[0] < 2.0 and flushed.angular_momentum_kg_m2_s[1] < 2.0, order + " no-force flush retains angular closure")
	_check(not suit2.magnetic and not suit3.magnetic, order + " no-force control actually detached")
	_check(suit2.support_exchange_sample_count > 0 and suit3.support_exchange_sample_count > 0 and suit2.support_exchange_max_delay_ticks <= 1 and suit3.support_exchange_max_delay_ticks <= 1, order + " support publication delay at most one fixed tick")
	metrics[order] = {"initial": initial, "loaded": loaded, "flushed": flushed, "actual_ticks": Engine.get_physics_frames() - started,
		"support_exchange_samples": [suit2.support_exchange_sample_count, suit3.support_exchange_sample_count],
		"max_publication_delay_ticks": [suit2.support_exchange_max_delay_ticks, suit3.support_exchange_max_delay_ticks],
		"diagnostics": {"max_node_server_position_error_m": [suit2.support_exchange_node_lag_m, suit3.support_exchange_node_lag_m],
			"max_declared_server_inertia_relative_error": [suit2.support_exchange_inertia_error, suit3.support_exchange_inertia_error],
			"predicted_unclosed_angular_impulse_nms": [Actor2._array(suit2.support_exchange_unclosed_angular_impulse), Actor3._array(suit3.support_exchange_unclosed_angular_impulse)],
			"missing_direct_states": [suit2.support_exchange_missing_direct_states, suit3.support_exchange_missing_direct_states],
			"phase_trace_2d": suit2.support_exchange_phase_trace.duplicate(true), "phase_trace_3d": suit3.support_exchange_phase_trace.duplicate(true)}}
	for body: Node in [suit2, suit3, pad2, pad3]:
		body.queue_free()
	await _step(3)

func _sweep_case(tick_rate: int, contact_enabled: bool, impulses: bool) -> Dictionary:
	var origin := Vector3.ZERO
	var a2: RigidBody2D = _cargo2(origin + Vector3(0.0, 1.405, 0.0))
	var a3: RigidBody3D = _cargo3(origin + Vector3(0.0, 1.405, 0.0))
	var b2: RigidBody2D = _cargo2(origin)
	var b3: RigidBody3D = _cargo3(origin)
	var capsule2 := CapsuleShape2D.new()
	capsule2.radius = 0.32 * 64.0
	capsule2.height = 1.8 * 64.0
	a2.get_child(0).shape = capsule2
	var capsule3 := CapsuleShape3D.new()
	capsule3.radius = 0.32
	capsule3.height = 1.8
	a3.get_child(0).shape = capsule3
	var pad2 := RectangleShape2D.new()
	pad2.size = Vector2(20.0, 1.0) * 64.0
	b2.get_child(0).shape = pad2
	var pad3 := BoxShape3D.new()
	pad3.size = Vector3(20.0, 1.0, 4.0)
	b3.get_child(0).shape = pad3
	a2.inertia = 30.4133333333333 * 64.0 * 64.0
	a3.inertia = Vector3(29.56, 5.12, 29.56)
	b2.mass = 1000.0
	b3.mass = 1000.0
	b2.inertia = b2.mass * 401.0 / 12.0 * 64.0 * 64.0
	b3.inertia = Vector3(17.0, 416.0, 401.0) * b3.mass / 12.0
	for body: Node in [a2, a3, b2, b3]:
		body.set("collision_layer", 1 if contact_enabled else 0)
		body.set("collision_mask", 1 if contact_enabled else 0)
		body.set("can_sleep", false)
		body.set("contact_monitor", true)
		body.set("max_contacts_reported", 8)
		var material := PhysicsMaterial.new()
		material.friction = 0.0
		material.bounce = 0.0
		body.set("physics_material_override", material)
	var drive = preload("res://tests/physical/actors_exchange_sweep_driver.gd").new()
	drive.actor_2d = a2
	drive.actor_3d = a3
	drive.support_2d = b2
	drive.support_3d = b3
	drive.origin_m = origin
	drive.target_ticks = 2 * tick_rate
	drive.warmup_ticks = int(tick_rate / 5.0)
	drive.flush_ticks = int(tick_rate / 10.0)
	drive.impulse_mode = impulses
	drive.force_n = Vector3(400.0, -1400.0, 0.0)
	drive.torque_nm = Vector3.ZERO
	drive.sampler = Callable(self, "_measure_pair").bind(a2, b2, a3, b3, origin)
	world.add_child(drive)
	var deadline: int = Engine.get_physics_frames() + 10 * tick_rate
	while not drive.done and Engine.get_physics_frames() < deadline:
		await process_frame
	var label: String = ("impulse_" if impulses else "force_") + str(tick_rate) + "hz_contact_" + ("on" if contact_enabled else "off")
	_check(drive.done and drive.applied_ticks == 2 * tick_rate and absf(drive.applied_seconds - 2.0) < 0.000001 and drive.loaded_tick - drive.force_started_tick == 2 * tick_rate, label + " equal two-second physical force window")
	_check(drive.done and drive.flushed_tick - drive.loaded_tick == int(tick_rate / 10.0), label + " equal 0.1-second no-force flush")
	_check(drive.native_state_failures == 0, label + " native states available throughout")
	if contact_enabled:
		_check(drive.maximum_contacts[0] > 0 and drive.maximum_contacts[1] > 0, label + " both backends actually solve contacts")
	else:
		_check(drive.maximum_contacts == [0, 0], label + " contact-disabled control has no reported contacts")
	var loaded: Dictionary = drive.loaded.duplicate(true)
	var flushed: Dictionary = drive.flushed.duplicate(true)
	if drive.done:
		var angular_limit: float = 2.0 if contact_enabled else 0.05
		_check(loaded.linear_momentum_kg_m_s[0] < 0.05 and loaded.linear_momentum_kg_m_s[1] < 0.05, label + " loaded linear closure within unchanged 0.05 Ns")
		_check(loaded.angular_momentum_kg_m2_s[0] < angular_limit and loaded.angular_momentum_kg_m2_s[1] < angular_limit, label + " loaded angular closure within unchanged limit")
		_check(flushed.linear_momentum_kg_m_s[0] < 0.05 and flushed.linear_momentum_kg_m_s[1] < 0.05, label + " flushed linear closure within unchanged 0.05 Ns")
		_check(flushed.angular_momentum_kg_m2_s[0] < angular_limit and flushed.angular_momentum_kg_m2_s[1] < angular_limit, label + " flushed angular closure within unchanged limit")
	if impulses:
		_check(drive.maximum_immediate_pair_error[0] < 0.05 and drive.maximum_immediate_pair_error[1] < 0.05, label + " native immediate impulse-pair linear closure within 0.05 Ns")
		_check(drive.maximum_immediate_pair_error[2] < 0.05 and drive.maximum_immediate_pair_error[3] < 0.05, label + " native immediate impulse-pair angular closure within 0.05 kg m2/s")
	var result: Dictionary = {"label": label, "tick_rate_hz": tick_rate, "contacts_enabled": contact_enabled, "publication": "impulse" if impulses else "force",
		"actor_callbacks_present": false, "origin_m": Actor3._array(origin), "force_n": Actor3._array(drive.force_n), "own_torque_nm": Actor3._array(drive.torque_nm),
		"applied_ticks": drive.applied_ticks, "applied_seconds": drive.applied_seconds,
		"flush_ticks": drive.flushed_tick - drive.loaded_tick, "initial": drive.initial.duplicate(true), "loaded": loaded, "flushed": flushed,
		"maximum_reported_contacts": drive.maximum_contacts.duplicate(), "native_state_failures": drive.native_state_failures,
		"maximum_immediate_pair_error_p2_p3_h2_h3": drive.maximum_immediate_pair_error.duplicate()}
	for body: Node in [drive, a2, a3, b2, b3]:
		body.queue_free()
	await _step(3)
	return result

func _fixed_duration_sweep() -> void:
	var saved_rate: int = Engine.physics_ticks_per_second
	var observations: Array[Dictionary] = []
	for tick_rate: int in [30, 60, 120]:
		Engine.physics_ticks_per_second = tick_rate
		await _step(2)
		for contact_enabled: bool in [false, true]:
			observations.append(await _sweep_case(tick_rate, contact_enabled, false))
	Engine.physics_ticks_per_second = 60
	await _step(2)
	for contact_enabled: bool in [false, true]:
		observations.append(await _sweep_case(60, contact_enabled, true))
	Engine.physics_ticks_per_second = saved_rate
	await _step(2)
	metrics.equal_duration_contact_sweep = observations


func _mass_publication_controls() -> void:
	var observations: Array[Dictionary] = []
	var candidates: Array = [
		{"domain": "2d", "candidate": false, "script": preload("res://gameplay/actors/astronaut_2d.gd")},
		{"domain": "3d", "candidate": false, "script": preload("res://gameplay/actors/astronaut_3d.gd")},
		{"domain": "2d", "candidate": true, "script": preload("res://gameplay/actors/experimental/mass_publication_2d.gd")},
		{"domain": "3d", "candidate": true, "script": preload("res://gameplay/actors/experimental/mass_publication_3d.gd")}]
	for entry: Dictionary in candidates:
		var body: Variant = entry.script.new()
		body.configure("probe:mass-publication:" + entry.domain, Vector3(300.0, 10.0, 0.0), "inertial")
		body.set_gravity(Vector3.ZERO)
		world.add_child(body)
		await _step(3)
		for changed_mass: float in [200.0, 60.0]:
			var record: Dictionary = body.snapshot()
			var planar: bool = entry.domain == "2d"
			var point := Vector3(305.0, 12.0, 0.0 if planar else -4.0)
			var q: Quaternion = Quaternion(Vector3.BACK if planar else Vector3(1.0, 2.0, 3.0).normalized(), 0.65)
			record.mass_kg = changed_mass
			record.pose_m.position_xyz = Actor3._array(point)
			record.pose_m.quaternion_xyzw = [q.x, q.y, q.z, q.w]
			record.linear_velocity_m_s = [2.0, -1.0, 0.0 if planar else 0.5]
			record.angular_velocity_rad_s = [0.0, 0.0, 0.3] if planar else [0.4, -0.2, 0.3]
			var label: String = ("candidate" if entry.candidate else "selected_baseline") + "_snapshot_mass_" + entry.domain + "_" + str(changed_mass)
			var admitted: bool = body.import_snapshot(record)
			_check(admitted, label + " changed-mass snapshot admitted")
			var velocity_error: float = INF
			var angular_error: float = INF
			var pose_error: float = INF
			var axes_error: float = INF
			var native_available: bool = false
			if planar:
				var before: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(body.get_rid())
				if before != null:
					native_available = true
					pose_error = Actor2.canonical(before.transform.origin).distance_to(point)
					axes_error = absf(wrapf(before.transform.get_rotation() + 0.65, -PI, PI))
					var initial_velocity: Vector3 = Actor2.canonical(before.linear_velocity)
					var initial_spin: float = -before.angular_velocity
					body.apply_central_impulse(Actor2.canvas(Vector3(changed_mass, 0.0, 0.0)))
					body.apply_torque_impulse(-3.0 * 64.0 * 64.0)
					var after: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(body.get_rid())
					if after != null:
						velocity_error = (Actor2.canonical(after.linear_velocity) - initial_velocity).distance_to(Vector3.RIGHT)
						angular_error = absf((-after.angular_velocity - initial_spin) * body.inertia / (64.0 * 64.0) - 3.0)
			else:
				var before: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(body.get_rid())
				if before != null:
					native_available = true
					pose_error = before.transform.origin.distance_to(point)
					var expected_basis := Basis(q)
					axes_error = maxf(before.transform.basis.x.distance_to(expected_basis.x), maxf(before.transform.basis.y.distance_to(expected_basis.y), before.transform.basis.z.distance_to(expected_basis.z)))
					var initial_velocity: Vector3 = before.linear_velocity
					var initial_spin: Vector3 = before.angular_velocity
					body.apply_central_impulse(Vector3(changed_mass, 0.0, 0.0))
					var impulse := Vector3(1.0, 2.0, 3.0)
					body.apply_torque_impulse(impulse)
					var after: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(body.get_rid())
					if after != null:
						velocity_error = (after.linear_velocity - initial_velocity).distance_to(Vector3.RIGHT)
						var expected_world_delta: Vector3 = expected_basis * (body.inertia * (expected_basis.transposed() * (after.angular_velocity - initial_spin)))
						angular_error = expected_world_delta.distance_to(impulse)
			_check(native_available, label + " native state available without elapsed solve")
			_check(pose_error < 0.00001 and axes_error < 0.00001, label + " native imported pose published in the same tick")
			_check(velocity_error < 0.00001, label + " native impulse uses the newly imported mass")
			_check(angular_error < 0.0002, label + " native angular impulse uses imported inertia and axes")
			var publication: Dictionary = {}
			if entry.candidate:
				publication = body.publication_probe.duplicate(true)
				_check(bool(publication.get("native_available", false)) and float(publication.get("zero_impulse_velocity_delta", INF)) < 0.000001 and float(publication.get("zero_impulse_spin_delta", INF)) < 0.000001, label + " zero-impulse publication adds no velocity or spin")
			observations.append({"label": label, "candidate": entry.candidate, "domain": entry.domain, "mass_kg": changed_mass,
				"native_available": native_available, "pose_error_m": pose_error, "axes_error": axes_error,
				"unit_velocity_increment_error_m_s": velocity_error, "angular_impulse_error_nms": angular_error, "publication": publication})
		body.queue_free()
		await _step(3)
	metrics.snapshot_mass_publication = observations

