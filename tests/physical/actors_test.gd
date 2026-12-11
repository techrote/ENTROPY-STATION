extends SceneTree
## Numerical plans plus real backend bodies, forces, ground contact and attachments.
const Actor2 = preload("res://gameplay/actors/astronaut_2d.gd")
const Actor3 = preload("res://gameplay/actors/astronaut_3d.gd")
const Profiles = preload("res://gameplay/actors/control_profile.gd")
const Motor = preload("res://gameplay/actors/astronaut_motor.gd")
const Tether = preload("res://gameplay/equipment/physical_tether.gd")
const Session = preload("res://gameplay/actors/actor_session.gd")
const DomainCoordinator = preload("res://core/physics_domains/domain_coordinator.gd")
var checks: int = 0
var failures: int = 0
var sequence: int = 0
var metrics: Dictionary = {}
var retained_failures: Array[String] = []
var world: Node

func _initialize() -> void:
	_phase("initialize")
	call_deferred("_run")

func _phase(label: String) -> void:
	print("ES_ACTOR_PHASE " + JSON.stringify({"phase": label, "physics_tick": Engine.get_physics_frames(), "checks": checks, "failures": failures, "monotonic_ms": Time.get_ticks_msec()}))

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

func _coordinate_host_boundaries() -> void:
	var cases: Array[Dictionary] = []
	for planar: bool in [true, false]:
		var ancestor: Variant = Node2D.new() if planar else Node3D.new()
		var host: Variant = Node2D.new() if planar else Node3D.new()
		world.add_child(ancestor)
		ancestor.add_child(host)
		var suit: Variant = Actor2.new() if planar else Actor3.new()
		var domain: String = "2d" if planar else "3d"
		var location := Vector3(300.0, 40.0, 0.0)
		suit.configure("test:frame-boundary:" + domain, location, "inertial")
		suit.set_gravity(Vector3.ZERO)
		suit.session.inventory_ids = ["inventory:frame-boundary"]
		host.add_child(suit)
		if planar:
			suit.rotation = -0.3
		else:
			suit.quaternion = Quaternion(Vector3.UP, 0.3)
		var cargo: Variant = _cargo2(Vector3(350.0, 40.0, 0.0)) if planar else _cargo3(Vector3(350.0, 40.0, 0.0))
		await _step(2)
		var clean: Dictionary = suit.snapshot()
		_check(not clean.is_empty() and suit.has_canonical_simulation_host(), domain + " identity host admits displaced and rotated physical actor")
		if clean.is_empty():
			ancestor.queue_free()
			cargo.queue_free()
			continue
		_check(Vector3(clean.pose_m.position_xyz[0], clean.pose_m.position_xyz[1], clean.pose_m.position_xyz[2]).distance_to(location) < 0.0001, domain + " public pose remains sector-local SI")
		var transforms: Array
		if planar:
			transforms = [["translation", Transform2D(0.0, Vector2(8.0, -4.0) * 64.0)],
				["rotation", Transform2D(0.35, Vector2.ZERO)],
				["scale", Transform2D(Vector2(1.25, 0.0), Vector2(0.0, 0.8), Vector2.ZERO)],
				["distant_origin_translation", Transform2D(0.0, Vector2(0.01, 0.0) * 64.0)]]
		else:
			transforms = [["translation", Transform3D(Basis.IDENTITY, Vector3(8.0, 4.0, 2.0))],
				["rotation", Transform3D(Basis(Vector3.UP, 0.35), Vector3.ZERO)],
				["scale", Transform3D(Basis.from_scale(Vector3(1.25, 0.8, 1.0)), Vector3.ZERO)],
				["distant_origin_translation", Transform3D(Basis.IDENTITY, Vector3(0.01, 0.0, 0.0))]]
		for row: Array in transforms:
			var label: String = domain + " " + str(row[0]) + " ancestor"
			if str(row[0]) == "distant_origin_translation":
				location = Vector3(10000.0, 40.0, 0.0)
				clean.pose_m.position_xyz = [location.x, location.y, location.z]
				_check(suit.import_snapshot(clean), domain + " far-origin fixture uses an admitted sector-local pose")
			var before: Dictionary = suit.export_physical_state()
			var changed: Dictionary = before.duplicate(true)
			changed.damage = float(before.damage) + 0.5
			changed.inventory_ids = ["inventory:must-not-be-admitted"]
			ancestor.set("transform", row[1])
			if planar:
				cargo.global_position = suit.global_position + Vector2(64.0, 0.0)
			else:
				cargo.global_position = suit.global_position + Vector3.RIGHT
			_check(not suit.coordinate_frame_status().accepted and suit.snapshot().is_empty(), label + " cannot publish a mixed-frame entity record")
			_check(not suit.import_snapshot(clean), label + " rejects pose restoration before mutation")
			_check(not suit.import_physical_state(changed), label + " rejects physical-state restoration before mutation")
			sequence += 1
			_check(not suit.submit_input({"tick": Engine.get_physics_frames(), "sequence": sequence, "generation": suit.generation, "move": Vector3.RIGHT}), label + " rejects otherwise valid gameplay input")
			_check(not suit.apply_hazard_force(Vector3.RIGHT * 50.0, 0.25), label + " rejects force and damage together")
			_check(not suit.set_gravity(Vector3.DOWN), label + " rejects unrepresented gravity frame")
			_check(not suit.enter_vehicle("ship:frame-boundary"), label + " rejects boarding")
			_check(not suit.attach_tether(host, Vector3.ZERO, 1.0) and not suit.grab_body(cargo), label + " rejects equipment constraints")
			_check(not suit.can_transfer_domain("3d" if planar else "2d"), label + " rejects independent domain transfer")
			_check(suit.export_physical_state() == before and not suit.has_active_constraints(), label + " retains inventory, damage, fuel and occupancy")
			await _step(2)
			_check(not suit.authority_active and suit.freeze and not suit.visible and suit.collision_layer == 0 and suit.collision_mask == 0, label + " is fenced at an actual fixed boundary")
			_check(not suit.set_physics_authority(true), label + " cannot reactivate unsupported coordinates")
			ancestor.set("transform", Transform2D.IDENTITY if planar else Transform3D.IDENTITY)
			suit.release_tether()
			suit.release_object()
			_check(suit.import_snapshot(clean) and suit.set_physics_authority(true), label + " recovers explicitly after restoring the canonical host")
			suit.set_gravity(Vector3.ZERO)
			await _step(2)
			var recovered: Dictionary = suit.snapshot()
			_check(not recovered.is_empty() and recovered.state.adapter.inventory_ids == ["inventory:frame-boundary"] and suit.visible and not suit.freeze, label + " recovery preserves payload and participation")
			_check(suit.enter_vehicle("ship:frame-boundary"), label + " canonical host admits a real seat state")
			ancestor.set("transform", row[1])
			_check(not suit.can_exit_vehicle(location, Vector3.ZERO) and not suit.exit_vehicle(location, Vector3.ZERO) and suit.session.vehicle_id == "ship:frame-boundary", label + " obstructed frame cannot release seated authority")
			ancestor.set("transform", Transform2D.IDENTITY if planar else Transform3D.IDENTITY)
			_check(suit.set_physics_authority(true) and suit.exit_vehicle(location, Vector3.ZERO), label + " restored canonical frame admits departure")
			cases.append({"domain": domain, "ancestor_transform": str(row[0]), "generation": suit.generation, "snapshot_frame": recovered.get("state", {}).get("pose_frame", "")})
			await _step(2)
		ancestor.queue_free()
		cargo.queue_free()
		await _step(2)
	metrics.coordinate_host_cases = cases

func _run() -> void:
	_phase("run_entered")
	var backend2: String = PhysicsServer2D.get_class()
	var backend3: String = PhysicsServer3D.get_class()
	_check("Rapier" in backend2, "actual Rapier2D required, observed " + backend2)
	_check("Rapier" in backend3, "actual Rapier3D required, observed " + backend3)
	_pure()
	_phase("pure_complete")
	world = Node.new()
	root.add_child(world)
	_floor2(Vector3(-40.0, -0.5, 0.0), Vector2(24.0, 1.0))
	_floor3(Vector3(-40.0, -0.5, 0.0), Vector3(24.0, 1.0, 24.0))
	var walker2 = Actor2.new()
	walker2.configure("test:walker2", Vector3(-40.0, 1.0, 0.0))
	world.add_child(walker2)
	var walker3 = Actor3.new()
	walker3.configure("test:walker3", Vector3(-40.0, 1.0, 0.0))
	walker3.set_gravity(Vector3(0.0, -9.81, 0.0))
	world.add_child(walker3)
	var eva2 = Actor2.new()
	eva2.configure("test:eva2", Vector3(20.0, 10.0, 0.0))
	eva2.set_gravity(Vector3.ZERO)
	eva2.session.translation_assist = false
	eva2.session.rotation_assist = false
	world.add_child(eva2)
	var eva3 = Actor3.new()
	eva3.configure("test:eva3", Vector3(20.0, 10.0, 0.0))
	eva3.session.translation_assist = false
	eva3.session.rotation_assist = false
	world.add_child(eva3)
	_phase("force_integration_begin")
	var force_ticks: int = await _step(120, [[eva2, {"move": Vector3.RIGHT}], [eva3, {"move": Vector3.RIGHT}]])
	_phase("force_integration_complete")
	var v2: Vector3 = Actor2.canonical(eva2.linear_velocity)
	var v3: Vector3 = eva3.linear_velocity
	var force_seconds: float = float(force_ticks) / float(Engine.physics_ticks_per_second)
	metrics.force_integration_actual_ticks = force_ticks
	metrics.force_integration_seconds = force_seconds
	metrics.linear_acceleration_2d_m_s2 = v2.x / force_seconds
	metrics.linear_acceleration_3d_m_s2 = v3.x / force_seconds
	_near(v2.x, 2.8 * force_seconds, 0.16, "Rapier2D force integration in canonical units")
	_near(v3.x, 2.8 * force_seconds, 0.16, "Rapier3D force integration in canonical units")
	_near(v2.x, v3.x, 0.06, "dual-dimensional suit acceleration agrees")
	_check(walker2.grounded, "2D suit retains floor support")
	_check(walker3.grounded, "3D suit retains floor support")
	_near(Actor2.canonical(walker2.global_position).y, 0.9, 0.12, "2D resting capsule height")
	_near(walker3.global_position.y, 0.9, 0.12, "3D resting capsule height")
	_check(eva2.session.propellant_ns < 42000.0 and eva3.session.propellant_ns < 42000.0, "real thrust consumes finite impulse reserve")
	await _step(60, [[eva2, {}], [eva3, {}], [walker2, {"move": Vector3.RIGHT}], [walker3, {"move": Vector3.RIGHT}]])
	_near(Actor2.canonical(eva2.linear_velocity).x, v2.x, 0.03, "2D coast retains linear momentum")
	_near(eva3.linear_velocity.x, v3.x, 0.03, "3D coast retains linear momentum")
	_check(Actor2.canonical(walker2.global_position).x > -38.0, "2D grounded traversal")
	_check(walker3.global_position.x > -38.0, "3D grounded traversal")
	_phase("coast_and_walk_complete")
	var before2: float = Actor2.canonical(walker2.global_position).y
	var before3: float = walker3.global_position.y
	await _step(1, [[walker2, {"jump": true}], [walker3, {"jump": true}]])
	await _step(20)
	_check(Actor2.canonical(walker2.global_position).y > before2 + 0.45, "2D contact jump moves actual body")
	_check(walker3.global_position.y > before3 + 0.45, "3D contact jump moves actual body")
	await _step(60, [[eva2, {"brake": true}], [eva3, {"brake": true}]])
	_check(Actor2.canonical(eva2.linear_velocity).length() < v2.length() - 2.0, "2D emergency translation recovery")
	_check(eva3.linear_velocity.length() < v3.length() - 2.0, "3D emergency translation recovery")
	_phase("jump_and_brake_complete")
	var wall2: StaticBody2D = _floor2(Vector3(-0.2, 15.0, 0.0), Vector2(0.4, 15.0), true)
	var wall3: StaticBody3D = _floor3(Vector3(-0.2, 15.0, 0.0), Vector3(0.4, 15.0, 10.0), true)
	var magnet2 = Actor2.new()
	magnet2.configure("test:magnet2", Vector3(0.94, 15.0, 0.0))
	magnet2.rotation = PI / 2.0
	magnet2.set_gravity(Vector3.ZERO)
	magnet2.session.boots_armed = true
	world.add_child(magnet2)
	var magnet3 = Actor3.new()
	magnet3.configure("test:magnet3", Vector3(0.94, 15.0, 0.0))
	magnet3.quaternion = Quaternion(Vector3.BACK, -PI / 2.0)
	magnet3.session.boots_armed = true
	world.add_child(magnet3)
	await _step(60)
	_check(magnet2.magnetic, "2D magnetic boots attach to a vertical surface")
	_check(magnet3.magnetic, "3D magnetic boots attach to a vertical surface")
	await _step(60, [[magnet2, {"move": Vector3.RIGHT}], [magnet3, {"move": Vector3.RIGHT}]])
	_check(Actor2.canonical(magnet2.global_position).y < 14.0, "2D magnetic wall traversal")
	_check(magnet3.global_position.y < 14.0, "3D magnetic wall traversal")
	_phase("magnetic_traversal_complete")
	wall2.set_meta("es_magnetic", false)
	wall3.set_meta("es_magnetic", false)
	await _step(4)
	_check(not magnet2.magnetic and not magnet3.magnetic, "material eligibility disables magnetic attachment")
	var tow2 = Actor2.new()
	tow2.configure("test:tow2", Vector3(60.0, 10.0, 0.0))
	tow2.set_gravity(Vector3.ZERO)
	tow2.session.translation_assist = false
	tow2.session.rotation_assist = false
	world.add_child(tow2)
	var tow3 = Actor3.new()
	tow3.configure("test:tow3", Vector3(60.0, 10.0, 0.0))
	tow3.session.translation_assist = false
	tow3.session.rotation_assist = false
	world.add_child(tow3)
	var cargo2: RigidBody2D = _cargo2(Vector3(65.0, 10.0, 0.0))
	var cargo3: RigidBody3D = _cargo3(Vector3(65.0, 10.0, 0.0))
	await _step(2)
	_check(tow2.attach_tether(cargo2, Vector3.ZERO, 3.0), "2D moving-anchor tether admission")
	_check(tow3.attach_tether(cargo3, Vector3.ZERO, 3.0), "3D moving-anchor tether admission")
	await _step(120)
	var momentum2: Vector3 = Actor2.canonical(tow2.linear_velocity) * tow2.mass + Actor2.canonical(cargo2.linear_velocity) * cargo2.mass
	var momentum3: Vector3 = tow3.linear_velocity * tow3.mass + cargo3.linear_velocity * cargo3.mass
	metrics.tether_total_momentum_2d_kg_m_s = momentum2.length()
	metrics.tether_total_momentum_3d_kg_m_s = momentum3.length()
	_check(momentum2.length() < 5.0, "2D dynamic tether conserves pair linear momentum within 5 Ns")
	_check(momentum3.length() < 5.0, "3D dynamic tether conserves pair linear momentum within 5 Ns")
	_check(Actor2.canonical(tow2.global_position).x > 60.2, "2D rope pulls astronaut")
	_check(tow3.global_position.x > 60.2, "3D rope pulls astronaut")
	cargo2.queue_free()
	cargo3.queue_free()
	await _step(4)
	_check(not tow2.session.tether.active and not tow3.session.tether.active, "anchor retirement releases both dimensional tethers")
	_phase("dynamic_tether_complete")
	var record: Dictionary = eva2.export_physical_state()
	record.inventory_ids = ["salvage:relay"]
	record.equipment_ids = ["suit:test-boots", "tether:test"]
	eva3.import_physical_state(record)
	_check(eva3.export_physical_state().inventory_ids == record.inventory_ids, "inventory references survive adapter migration")
	_check(eva3.export_physical_state().equipment_ids == record.equipment_ids, "equipment references survive adapter migration")
	_check(eva2.enter_vehicle("ship:test"), "vehicle admission")
	_check(eva2.freeze and eva2.collision_layer == 0, "seated actor has no independent collision authority")
	_check(not eva2.enter_vehicle("ship:duplicate"), "duplicate vehicle occupancy rejected")
	_check(eva2.exit_vehicle(Vector3(25.0, 8.0, 0.0), Vector3(2.0, 0.0, 0.0)), "vehicle exit")
	_near(Actor2.canonical(eva2.linear_velocity).x, 2.0, 0.0001, "vehicle exit inherits supplied velocity")
	_check(eva2.collision_layer == 2 and not eva2.freeze, "vehicle exit restores actor collision authority")
	_check(eva3.enter_vehicle("ship:test3") and eva3.exit_vehicle(Vector3(25.0, 8.0, 0.0), Vector3(1.0, 2.0, 3.0)), "3D vehicle occupancy and exit")
	_check(eva3.linear_velocity == Vector3(1.0, 2.0, 3.0), "3D exit preserves all velocity components")
	_check(eva3.enter_vehicle("ship:spinning"), "spinning spacecraft reboarding")
	var departure := {"orientation": Quaternion(Vector3.UP, 0.4), "angular_velocity_rad_s": Vector3(0.1, 0.2, 0.3)}
	_check(eva3.exit_vehicle(Vector3(25.0, 8.0, 0.0), Vector3.ONE, departure), "3D disembark consumes complete departure receipt")
	_check(eva3.angular_velocity.is_equal_approx(departure.angular_velocity_rad_s), "3D disembark preserves inherited spin")
	_check(absf(eva3.quaternion.dot(departure.orientation)) > 0.99999, "3D disembark preserves inherited orientation")
	_check(eva2.enter_vehicle("ship:planar-spin"), "planar spacecraft reboarding")
	_check(not eva2.exit_vehicle(Vector3(25.0, 8.0, 0.0), Vector3.ZERO, departure), "planar disembark rejects unrepresented rotation")
	_check(eva2.session.vehicle_id == "ship:planar-spin", "rejected disembark leaves occupancy intact")
	var planar_departure := {"orientation": Quaternion(Vector3.BACK, 0.3), "angular_velocity_rad_s": Vector3(0.0, 0.0, 0.7)}
	_check(eva2.exit_vehicle(Vector3(25.0, 8.0, 0.0), Vector3.ZERO, planar_departure), "planar disembark accepts representable rotation")
	_near(-eva2.angular_velocity, 0.7, 0.00001, "planar disembark converts angular sign once")
	var invalid_planar: Dictionary = eva2.snapshot()
	invalid_planar.pose_m.position_xyz[2] = 1.0
	_check(not eva2.import_snapshot(invalid_planar), "planar snapshot rejects off-plane position instead of projecting")
	_check(eva2.snapshot().state.physical_inertia_kg_m2[2] > 0.0 and eva3.snapshot().state.physical_inertia_kg_m2[0] > 0.0, "crew snapshots carry physical inertia for boarding momentum")
	_check(eva2.snapshot().state.adapter.equipment_ids.size() == 3, "2D schema snapshot exposes persistent adapter payload")
	_check(eva3.snapshot().pose_m.quaternion_xyzw.size() == 4, "3D schema snapshot exposes full orientation")
	_phase("adversarial_traversal_begin")
	await _adversarial_traversal()
	_phase("adversarial_traversal_complete")
	_phase("adversarial_handles_begin")
	await _adversarial_handles()
	_phase("adversarial_handles_complete")
	_phase("ground_recovery_begin")
	await _ground_recovery()
	_phase("ground_recovery_complete")
	_phase("occupancy_restore_and_clearance_begin")
	await _occupancy_restore_and_clearance()
	_phase("occupancy_restore_and_clearance_complete")
	_phase("coordinate_host_boundaries_begin")
	await _coordinate_host_boundaries()
	_phase("coordinate_host_boundaries_complete")
	_phase("snapshot_pose_publication_begin")
	await _snapshot_pose_publication()
	_phase("snapshot_pose_publication_complete")
	_phase("compact_admission_boundaries_begin")
	await _compact_admission_boundaries()
	_phase("compact_admission_boundaries_complete")
	_phase("coordinator_physical_observations_begin")
	await _coordinator_physical_observations()
	_phase("coordinator_physical_observations_complete")
	metrics.test_physics_ticks = Engine.get_physics_frames()
	_phase("world_retirement_begin")
	world.queue_free()
	await process_frame
	_phase("world_retirement_complete")
	print("ES_PHYSICAL_RESULT " + JSON.stringify({"suite": "actors", "checks": checks, "failures": failures, "retained_failures": retained_failures, "backend_2d": backend2, "backend_3d": backend3, "metrics": metrics}))
	_phase("result_emitted_before_quit")
	quit(0 if failures == 0 else 1)

func _native_actor_kinematics(body: Variant, planar: bool) -> Dictionary:
	if planar:
		var state: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(body.get_rid())
		if state != null:
			return {"available": true, "position": Actor2.canonical(state.transform.origin),
				"basis": Basis(Vector3.BACK, -state.transform.get_rotation()), "velocity": Actor2.canonical(state.linear_velocity),
				"spin": Vector3(0.0, 0.0, -state.angular_velocity), "com_local": Actor2.canonical(state.center_of_mass_local)}
	else:
		var state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(body.get_rid())
		if state != null:
			return {"available": true, "position": state.transform.origin, "basis": state.transform.basis,
				"velocity": state.linear_velocity, "spin": state.angular_velocity, "com_local": state.center_of_mass_local}
	return {"available": false, "position": Vector3.ZERO, "basis": Basis.IDENTITY, "velocity": Vector3.ZERO,
		"spin": Vector3.ZERO, "com_local": Vector3.ZERO}

func _snapshot_pose_publication() -> void:
	var observations: Array[Dictionary] = []
	for planar: bool in [true, false]:
		for stage: String in ["active", "inactive", "seated"]:
			var body: Variant = Actor2.new() if planar else Actor3.new()
			body.configure("test:published-pose:" + stage + (":2d" if planar else ":3d"), Vector3(340.0, 30.0, 0.0), "inertial")
			body.set_gravity(Vector3.ZERO)
			world.add_child(body)
			await _step(3)
			for changed_mass: float in [200.0, 60.0]:
				if stage == "inactive":
					body.set_physics_authority(false)
				elif stage == "seated":
					_check(body.enter_vehicle("ship:publication-probe"), stage + " native publication test seats actor")
				var record: Dictionary = body.snapshot()
				var point := Vector3(355.0, 32.0, 0.0 if planar else -4.0)
				var q: Quaternion = Quaternion(Vector3.BACK if planar else Vector3(1.0, 2.0, 3.0).normalized(), 0.65)
				var velocity := Vector3(2.0, -1.0, 0.0 if planar else 0.5)
				var spin: Vector3 = Vector3(0.0, 0.0, 0.3) if planar else Vector3(0.4, -0.2, 0.3)
				record.mass_kg = changed_mass
				record.pose_m.position_xyz = Actor3._array(point)
				record.pose_m.quaternion_xyzw = [q.x, q.y, q.z, q.w]
				record.linear_velocity_m_s = Actor3._array(velocity)
				record.angular_velocity_rad_s = Actor3._array(spin)
				var label: String = stage + ("_2d_" if planar else "_3d_") + str(changed_mass)
				_check(body.import_snapshot(record), label + " changed-mass/pose snapshot imported")
				if stage == "inactive":
					_check(body.freeze and body.collision_layer == 0 and not body.visible, label + " import preserves inactive exclusion")
					_check(body.set_physics_authority(true), label + " authority reactivation accepted")
				elif stage == "seated":
					_check(body.freeze and body.collision_layer == 0 and not body.visible and body.session.vehicle_id == "ship:publication-probe", label + " import preserves seated exclusion")
					_check(body.exit_vehicle(point, velocity, {"orientation": q, "angular_velocity_rad_s": spin}), label + " complete departure publishes actor participation")
				var before: Dictionary = _native_actor_kinematics(body, planar)
				_check(before.available, label + " direct state available without elapsed tick")
				var expected_basis := Basis(q)
				var axes_error: float = maxf(Vector3(before.basis.x).distance_to(expected_basis.x), maxf(Vector3(before.basis.y).distance_to(expected_basis.y), Vector3(before.basis.z).distance_to(expected_basis.z)))
				var pose_error: float = Vector3(before.position).distance_to(point)
				_check(pose_error < 0.00001 and axes_error < 0.00001, label + " same-tick native pose uses imported axes")
				_check(Vector3(before.velocity).distance_to(velocity) < 0.00001 and Vector3(before.spin).distance_to(spin) < 0.00001, label + " publication preserves declared velocity and spin")
				var angular_impulse: Vector3 = Vector3(0.0, 0.0, 3.0) if planar else Vector3(1.0, 2.0, 3.0)
				if planar:
					body.apply_central_impulse(Actor2.canvas(Vector3(changed_mass, 0.0, 0.0)))
					body.apply_torque_impulse(-angular_impulse.z * 64.0 * 64.0)
				else:
					body.apply_central_impulse(Vector3(changed_mass, 0.0, 0.0))
					body.apply_torque_impulse(angular_impulse)
				var after: Dictionary = _native_actor_kinematics(body, planar)
				var velocity_error: float = (Vector3(after.velocity) - Vector3(before.velocity)).distance_to(Vector3.RIGHT)
				var spin_change: Vector3 = Vector3(after.spin) - Vector3(before.spin)
				var measured_angular_impulse: Vector3
				if planar:
					measured_angular_impulse = Vector3(0.0, 0.0, spin_change.z * float(body.inertia) / (64.0 * 64.0))
				else:
					measured_angular_impulse = expected_basis * (Vector3(body.inertia) * (expected_basis.transposed() * spin_change))
				var angular_error: float = measured_angular_impulse.distance_to(angular_impulse)
				_check(after.available and velocity_error < 0.00001, label + " immediate impulse uses changed mass")
				_check(angular_error < 0.0002, label + " immediate torque impulse uses imported inertia axes")
				_check(int(body.center_of_mass_mode) == 0 and Vector3(after.com_local).length() < 0.00001, label + " automatic standing COM is preserved")
				observations.append({"label": label, "mass_kg": changed_mass, "pose_error_m": pose_error,
					"basis_axis_error": axes_error, "unit_velocity_increment_error_m_s": velocity_error,
					"angular_impulse_error_nms": angular_error, "com_local_m": Actor3._array(after.com_local)})
			body.queue_free()
			await _step(3)
	metrics.snapshot_pose_publication = observations

func _compact_admission_boundaries() -> void:
	var observations: Array[Dictionary] = []
	for planar: bool in [true, false]:
		var body: Variant = Actor2.new() if planar else Actor3.new()
		body.configure("test:compact-admission:" + ("2d" if planar else "3d"), Vector3(380.0, 40.0, 0.0), "inertial")
		body.set_gravity(Vector3.ZERO)
		world.add_child(body)
		_check(body.vehicle_admission_status().accepted and body.domain_transfer_admission("3d" if planar else "2d").accepted, "fresh standing capsule admitted without an extra physics tick")
		await _step(3)
		var standing_record: Dictionary = body.snapshot()
		await _step(8, [[body, {"crouch": true}]])
		var compact_record: Dictionary = body.snapshot()
		var geometry: Dictionary = compact_record.state.physical_geometry
		var before_state: Dictionary = body.export_physical_state()
		var before_pose: Dictionary = _native_actor_kinematics(body, planar)
		_check(geometry.status == "compact_geometry_not_represented" and absf(float(geometry.height_m) - 1.15) < 0.00001, "actual compact capsule remains available in presentation snapshot")
		var transfer: Dictionary = body.domain_transfer_admission("3d" if planar else "2d")
		var boarding: Dictionary = body.vehicle_admission_status()
		_check(not transfer.accepted and transfer.reason == "compact_geometry_not_represented" and not body.can_transfer_domain("3d" if planar else "2d"), "compact transfer rejected with explicit geometry reason")
		_check(not boarding.accepted and boarding.reason == "compact_geometry_not_represented" and not body.enter_vehicle("ship:blocked-compact"), "compact boarding rejected before occupancy")
		_check(not body.import_snapshot(compact_record), "compact presentation record cannot silently restore as standing")
		_check(not body.import_snapshot(standing_record), "full snapshot cannot overwrite an unsettled compact target")
		_check(body.export_physical_state() == before_state and body.session.vehicle_id.is_empty() and Vector3(_native_actor_kinematics(body, planar).position).distance_to(before_pose.position) < 0.00001, "compact admission refusals preserve authoritative state")
		_check(int(body.center_of_mass_mode) == 0 and Vector3(before_pose.com_local).distance_to(Vector3(0.0, -0.325, 0.0)) < 0.00001, "compact geometry retains its actual automatic COM")
		var clone: Variant = Actor2.new() if planar else Actor3.new()
		clone.configure("test:compact-clone:" + ("2d" if planar else "3d"), Vector3(390.0, 40.0, 0.0), "inertial")
		clone.set_gravity(Vector3.ZERO)
		world.add_child(clone)
		var clone_before: Dictionary = clone.export_physical_state()
		var clone_identity: String = clone.entity_id
		var clone_position: Variant = clone.position
		_check(not clone.import_snapshot(compact_record) and clone.export_physical_state() == clone_before and clone.entity_id == clone_identity and clone.position == clone_position and absf(float(clone._height_m) - 1.8) < 0.00001, "new standing target rejects unsupported compact source without mutation")
		_feed(body, {"crouch": false})
		# Exercise the real two-query stand-up path before its deferred shape writes run.
		if planar:
			body._update_compact(false, Actor2.canonical(body.global_position), body.global_transform)
			body._update_compact(false, Actor2.canonical(body.global_position), body.global_transform)
		else:
			body._update_compact(false, body.global_transform)
			body._update_compact(false, body.global_transform)
		var pending: Dictionary = body.physical_geometry_state()
		_check(pending.status == "physical_shape_not_settled" and not body.vehicle_admission_status().accepted and not body.can_transfer_domain("3d" if planar else "2d"), "deferred stand-up shape remains fenced until publication")
		await _step(6, [[body, {"crouch": false}]])
		var settled: Dictionary = body.physical_geometry_state()
		_check(settled.status == "standing_settled" and Vector3(Session.read_vector(settled.com_local_m)).length() < 0.00001, "standing geometry and automatic COM settle physically")
		_check(body.vehicle_admission_status().accepted and body.can_transfer_domain("3d" if planar else "2d"), "standing actor becomes admissible again")
		_check(body.enter_vehicle("ship:standing-ready"), "settled standing actor can board")
		_check(body.exit_vehicle(Vector3(382.0, 40.0, 0.0), Vector3.ZERO), "settled actor can disembark after geometry recovery")
		observations.append({"domain": "2d" if planar else "3d", "compact": geometry, "pending": pending, "settled": settled})
		body.queue_free()
		clone.queue_free()
		await _step(3)
	metrics.compact_admission = observations


func _observation_factory2(record: Dictionary) -> Node:
	var body = Actor2.new()
	body.configure(str(record.entity_id), Vector3(Session.read_vector(record.pose_m.position_xyz)), "inertial")
	body.sector_id = str(record.sector_id)
	body.set_gravity(Vector3.ZERO)
	return body

func _observation_factory3(record: Dictionary) -> Node:
	var body = Actor3.new()
	body.configure(str(record.entity_id), Vector3(Session.read_vector(record.pose_m.position_xyz)), "inertial")
	body.sector_id = str(record.sector_id)
	body.set_gravity(Vector3.ZERO)
	return body

func _coordinator_physical_observations() -> void:
	var coordinator = DomainCoordinator.new()
	var host2 := Node2D.new()
	var host3 := Node3D.new()
	world.add_child(coordinator)
	world.add_child(host2)
	world.add_child(host3)
	var sector2: String = "sector:actor-observations-planar"
	var sector3: String = "sector:actor-observations-volume"
	_check(coordinator.register_frame(sector2, Transform3D.IDENTITY).accepted, "actor metadata planar frame registered")
	_check(coordinator.register_frame(sector3, Transform3D.IDENTITY).accepted, "actor metadata volume frame registered")
	_check(coordinator.register_domain("2d", host2, _observation_factory2).accepted, "actor metadata planar factory registered")
	_check(coordinator.register_domain("3d", host3, _observation_factory3).accepted, "actor metadata volume factory registered")
	var source = Actor2.new()
	source.configure("actor:coordinator-observations", Vector3(430.0, 50.0, 0.0), "inertial")
	source.sector_id = sector2
	source.set_gravity(Vector3.ZERO)
	source.session.equipment_ids = ["suit:observation-boots", "tether:observation"]
	source.session.inventory_ids = ["salvage:observation-relay"]
	source.session.damage = 0.25
	host2.add_child(source)
	await _step(3)
	var initial: Dictionary = source.snapshot()
	var reference_fields := {"inventory_ref": "inventory:observation", "equipment_ref": "equipment:observation", "damage_ref": "damage:observation"}
	for key: String in reference_fields:
		initial.state[key] = reference_fields[key]
	_phase("metadata_source_registration_begin")
	var registration: Dictionary = coordinator.register_entity(initial, source)
	_check(registration.get("accepted", false), "actor metadata actual body registered")
	if not registration.get("accepted", false):
		coordinator.queue_free()
		host2.queue_free()
		host3.queue_free()
		await _step(2)
		return
	var id: String = source.entity_id
	var registered: Dictionary = coordinator.snapshot(id)
	var planar_before: Vector3 = Session.read_vector(registered.state.physical_inertia_kg_m2)
	_check(planar_before.x == 0.0 and planar_before.y == 0.0 and planar_before.z > 0.0, "planar alias contains only simulated Izz")
	_check(registered.state.physical_geometry == source.snapshot().state.physical_geometry, "registered actor geometry is a live observation")
	var queued: Dictionary = coordinator.request_transfer({"request_id": "actor-observation-to-volume", "entity_id": id,
		"expected_generation": source.generation, "source_domain": "2d", "destination_domain": "3d",
		"target_sector_id": sector3, "requested_tick": Engine.get_physics_frames() + 1, "capture_policy": "reject"})
	_check(queued.get("accepted", false), "actor metadata 2D to 3D request queued")
	await _step(1)
	_phase("metadata_volume_commit_begin")
	var receipts: Array = coordinator.advance_fixed_tick(Engine.get_physics_frames())
	_phase("metadata_volume_commit_returned")
	_check(receipts.size() == 1 and receipts[0].get("status", "") == "committed", "actor metadata real ownership transfer commits")
	if receipts.size() != 1 or receipts[0].get("status", "") != "committed":
		coordinator.retire_entity(id, source.generation)
		coordinator.queue_free()
		host2.queue_free()
		host3.queue_free()
		await _step(2)
		return
	var receipt: Dictionary = receipts[0]
	var destination: Variant = coordinator.current_body(id)
	_check(destination is RigidBody3D and destination.generation == 1 and coordinator.active_authorities(id) == 1, "actor metadata destination has one volumetric owner")
	var captured: Dictionary = coordinator.snapshot(id)
	var actor_record: Dictionary = destination.snapshot()
	var alias: Vector3 = Session.read_vector(captured.state.physical_inertia_kg_m2)
	var canonical_inertia: Vector3 = Session.read_vector(captured.state.physical_inertia.diagonal_kg_m2)
	var actual_inertia: Vector3 = destination.inertia
	_check(alias.x > 0.0 and alias.y > 0.0, "3D capture replaces obsolete zero planar inertia axes")
	_check(alias.distance_to(actual_inertia) < 0.00001 and alias.distance_to(canonical_inertia) < 0.00001, "3D alias agrees with actual and canonical inertia")
	_near(alias.z, planar_before.z, 0.00001, "3D actor reports transferred Izz instead of recomputing its profile")
	_check(receipt.destination_state.state.physical_inertia_kg_m2 == captured.state.physical_inertia_kg_m2 and actor_record.state.physical_inertia_kg_m2 == captured.state.physical_inertia_kg_m2, "receipt coordinator and actor agree on destination inertia")
	_check(receipt.destination_state.state.physical_geometry == captured.state.physical_geometry and actor_record.state.physical_geometry == captured.state.physical_geometry, "receipt coordinator and actor agree on standing geometry")
	_check(captured.state.physical_geometry.status == "standing_settled" and destination.vehicle_admission_status().accepted, "freshly transferred standing body is immediately admissible")
	_check(captured.state.adapter.equipment_ids == initial.state.adapter.equipment_ids and captured.state.adapter.inventory_ids == initial.state.adapter.inventory_ids and captured.state.adapter.damage == initial.state.adapter.damage, "real domain transfer preserves actor equipment inventory and damage")
	for key: String in reference_fields:
		_check(captured.state[key] == reference_fields[key], "actor observation hook preserves outer " + key)
	destination.session.inventory_ids.append("salvage:observation-recovered")
	destination.session.damage = 0.4
	await _step(8, [[destination, {"crouch": true}]])
	_phase("metadata_compact_snapshot_begin")
	var compact: Dictionary = coordinator.snapshot(id)
	var live_compact: Dictionary = destination.snapshot()
	_check(not compact.is_empty() and compact.state.physical_geometry.status == "compact_geometry_not_represented", "coordinator observes real compact geometry instead of prior standing metadata")
	_check(compact.state.physical_geometry == live_compact.state.physical_geometry, "compact coordinator geometry matches the live adapter")
	var compact_com: Vector3 = Session.read_vector(compact.state.physical_geometry.com_local_m)
	_check(compact_com.distance_to(Vector3(0.0, -0.325, 0.0)) < 0.00001, "coordinator reports actual compact automatic COM")
	_check(compact.state.adapter.inventory_ids == destination.session.inventory_ids and compact.state.adapter.damage == destination.session.damage, "live observations retain refreshed persistent adapter state")
	_check(compact.state.physical_inertia_kg_m2 == live_compact.state.physical_inertia_kg_m2 and Session.read_vector(compact.state.physical_inertia_kg_m2).distance_to(canonical_inertia) < 0.00001, "compact observation retains actual explicit inertia without a synthetic mass model")
	var compact_generation: int = destination.generation
	var refused_request: Dictionary = coordinator.request_transfer({"request_id": "actor-observation-compact-refusal", "entity_id": id,
		"expected_generation": compact_generation, "source_domain": "3d", "destination_domain": "2d",
		"target_sector_id": sector2, "requested_tick": Engine.get_physics_frames() + 1, "capture_policy": "reject"})
	_check(refused_request.get("accepted", false), "compact transfer enters the fixed-tick admission queue")
	await _step(1, [[destination, {"crouch": true}]])
	_phase("metadata_compact_refusal_begin")
	var refused: Array = coordinator.advance_fixed_tick(Engine.get_physics_frames())
	_phase("metadata_compact_refusal_returned")
	_check(refused.size() == 1 and refused[0].get("status", "") == "rejected" and refused[0].get("reason", "") == "compact_geometry_not_represented", "coordinator propagates the actual compact admission reason")
	_check(coordinator.current_body(id) == destination and destination.generation == compact_generation and coordinator.active_authorities(id) == 1, "compact refusal preserves body generation and singular ownership")
	var after_refusal: Dictionary = coordinator.snapshot(id)
	_check(after_refusal.state.adapter == compact.state.adapter and after_refusal.state.physical_geometry == compact.state.physical_geometry, "compact refusal leaves adapter state and shape unchanged")
	await _step(6, [[destination, {"crouch": false}]])
	_phase("metadata_standing_snapshot_begin")
	var standing: Dictionary = coordinator.snapshot(id)
	_check(standing.state.physical_geometry.status == "standing_settled" and Session.read_vector(standing.state.physical_geometry.com_local_m).length() < 0.00001, "coordinator standing observation refreshes after the actual shape settles")
	_check(standing.state.physical_geometry == destination.snapshot().state.physical_geometry and destination.can_transfer_domain("2d"), "standing metadata and transfer re-admission agree")
	_check(standing.state.adapter.inventory_ids == compact.state.adapter.inventory_ids and standing.state.adapter.damage == compact.state.adapter.damage, "shape recovery preserves the latest persistent references and damage")
	var return_request: Dictionary = coordinator.request_transfer({"request_id": "actor-observation-planar-return", "entity_id": id,
		"expected_generation": destination.generation, "source_domain": "3d", "destination_domain": "2d",
		"target_sector_id": sector2, "requested_tick": Engine.get_physics_frames() + 1, "capture_policy": "reject"})
	_check(return_request.get("accepted", false), "standing actor queues a physical planar return")
	await _step(1, [[destination, {"crouch": false}]])
	_phase("metadata_planar_return_begin")
	var returned: Array = coordinator.advance_fixed_tick(Engine.get_physics_frames())
	_phase("metadata_planar_return_finished")
	_check(returned.size() == 1 and returned[0].get("status", "") == "committed", "standing actor returns to a real planar body")
	if returned.size() == 1 and returned[0].get("status", "") == "committed":
		var planar: Variant = coordinator.current_body(id)
		var returned_record: Dictionary = coordinator.snapshot(id)
		var planar_alias: Vector3 = Session.read_vector(returned_record.state.physical_inertia_kg_m2)
		var carried: Vector3 = Session.read_vector(returned_record.state.physical_inertia.diagonal_kg_m2)
		_check(planar is RigidBody2D and planar.generation == 2 and coordinator.active_authorities(id) == 1, "return transfer advances generation with exactly one planar body")
		_check(planar_alias.x == 0.0 and planar_alias.y == 0.0 and absf(planar_alias.z - carried.z) < 0.00001, "returned planar alias excludes unrepresented rotation axes")
		_check(carried.x > 0.0 and carried.y > 0.0 and carried.distance_to(canonical_inertia) < 0.00001, "canonical record independently preserves carried volumetric mass model")
		_check(returned_record.state.physical_inertia_kg_m2 == planar.snapshot().state.physical_inertia_kg_m2 and returned[0].destination_state.state.physical_inertia_kg_m2 == returned_record.state.physical_inertia_kg_m2, "planar return receipt coordinator and actor metadata agree")
		_check(returned_record.state.physical_geometry == planar.snapshot().state.physical_geometry and returned_record.state.adapter.inventory_ids == compact.state.adapter.inventory_ids and returned_record.state.adapter.damage == compact.state.adapter.damage, "planar return preserves live geometry and updated persistent payload")
		for key: String in reference_fields:
			_check(returned_record.state[key] == reference_fields[key], "round-trip observation preserves outer " + key)
		metrics.coordinator_physical_observations = {"initial_planar": registered.state.physical_inertia_kg_m2,
			"transferred_volume": captured.state.physical_inertia_kg_m2, "compact": compact.state.physical_geometry,
			"standing": standing.state.physical_geometry, "returned_planar": returned_record.state.physical_inertia_kg_m2,
			"carried_volume": returned_record.state.physical_inertia.diagonal_kg_m2,
			"transfer_generations": [receipt.generation, returned[0].generation], "compact_reason": refused[0].get("reason", "")}
	var current: Variant = coordinator.current_body(id)
	if current != null:
		_check(coordinator.retire_entity(id, current.generation).get("accepted", false), "observation cohort retires the last physical authority")
	_check(coordinator.active_authorities(id) == 0 and coordinator.snapshot(id).is_empty(), "retired metadata owner has no live snapshot")
	coordinator.queue_free()
	host2.queue_free()
	host3.queue_free()
	await _step(3)
