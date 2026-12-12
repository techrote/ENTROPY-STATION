extends SceneTree
## Actual fixed-tick soak. --fixed-fps 60 removes wall-clock throttling only.
const Actor2 = preload("res://gameplay/actors/astronaut_2d.gd")
const Actor3 = preload("res://gameplay/actors/astronaut_3d.gd")
var checks: int = 0
var failures: int = 0
var retained_failures: Array[String] = []
var metrics: Dictionary = {}
var world: Node
var support_ticks: int = 36000

class MovingSupportDriver extends Node:
	var pad2: AnimatableBody2D
	var pad3: AnimatableBody3D
	var actor2: RigidBody2D
	var actor3: RigidBody3D
	var elapsed: float = 0.0
	var ticks: int = 0
	var sampled: int = 0
	var attached: Array[int] = [0, 0]
	var max_offset_m: Array[float] = [0.0, 0.0]
	var max_tilt_rad: Array[float] = [0.0, 0.0]
	var maximum_published_pose_error_m: float = 0.0
	var observations: Array = []
	var finite: bool = true
	var origin := Vector3(300.0, 0.0, 0.0)
	var omega: float = 0.08
	func _physics_process(delta: float) -> void:
		ticks += 1
		var expected: Vector3 = origin + Vector3(sin(elapsed * 0.3) * 2.0, 0.0, 0.0)
		var actual2 := Vector3(pad2.global_position.x / 64.0, -pad2.global_position.y / 64.0, 0.0)
		maximum_published_pose_error_m = maxf(maximum_published_pose_error_m, maxf(actual2.distance_to(expected), pad3.global_position.distance_to(expected)))
		if ticks > 120:
			sampled += 1
			var local2: Vector2 = pad2.to_local(actor2.global_position) / 64.0
			var local3: Vector3 = pad3.to_local(actor3.global_position)
			max_offset_m[0] = maxf(max_offset_m[0], Vector2(local2.x, -local2.y - 1.4).length())
			max_offset_m[1] = maxf(max_offset_m[1], (local3 - Vector3(0.0, 1.4, 0.0)).length())
			var relative2: float = wrapf(actor2.global_rotation - pad2.global_rotation, -PI, PI)
			var relative3: float = acos(clampf(actor3.global_basis.y.dot(pad3.global_basis.y), -1.0, 1.0))
			max_tilt_rad[0] = maxf(max_tilt_rad[0], absf(relative2))
			max_tilt_rad[1] = maxf(max_tilt_rad[1], relative3)
			attached[0] += 1 if actor2.magnetic else 0
			attached[1] += 1 if actor3.magnetic else 0
			finite = finite and actor2.global_position.is_finite() and actor3.global_position.is_finite() and actor2.linear_velocity.is_finite() and actor3.linear_velocity.is_finite()
			if ticks % 600 == 0:
				var frame_right: Vector3 = pad3.global_basis.x
				observations.append({"tick": ticks, "local_x_m": [local2.x, local3.x],
					"relative_tangent_speed_3d_m_s": (actor3.linear_velocity - actor3.support_velocity_m_s).dot(frame_right),
					"support_force_tangent_3d_n": Vector3(actor3.last_plan.get("support_accel_m_s2", Vector3.ZERO)).dot(frame_right) * actor3.mass})
		elapsed += delta
		var p: Vector3 = origin + Vector3(sin(elapsed * 0.3) * 2.0, 0.0, 0.0)
		var velocity := Vector3(cos(elapsed * 0.3) * 0.6, 0.0, 0.0)
		# With sync_to_physics, one complete transform preserves pending translation.
		pad2.transform = Transform2D(-omega * elapsed, Vector2(p.x, -p.y) * 64.0)
		pad2.set_meta("es_linear_velocity_m_s", velocity)
		pad2.set_meta("es_angular_velocity_rad_s", omega)
		pad3.transform = Transform3D(Basis(Vector3.BACK, omega * elapsed), p)
		pad3.set_meta("es_linear_velocity_m_s", velocity)
		pad3.set_meta("es_angular_velocity_rad_s", Vector3.BACK * omega)

func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--support-ticks="):
			support_ticks = maxi(240, argument.trim_prefix("--support-ticks=").to_int())
	call_deferred("_run")

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		retained_failures.append(label)
		push_error("ACTOR SOAK: " + label)

func _step(ticks: int) -> int:
	var start: int = Engine.get_physics_frames()
	while Engine.get_physics_frames() - start < ticks:
		await physics_frame
		await process_frame
	return Engine.get_physics_frames() - start

func _actor2(id: String, p: Vector3) -> RigidBody2D:
	var body = Actor2.new()
	body.configure(id, p, "inertial")
	body.set_gravity(Vector3.ZERO)
	world.add_child(body)
	return body

func _actor3(id: String, p: Vector3) -> RigidBody3D:
	var body = Actor3.new()
	body.configure(id, p, "inertial")
	world.add_child(body)
	return body

func _cargo2(p: Vector3) -> RigidBody2D:
	var body := RigidBody2D.new()
	body.position = Actor2.canvas(p)
	body.mass = 40.0
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.can_sleep = false
	body.collision_layer = 4
	var collision := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 0.25 * 64.0
	collision.shape = shape
	body.add_child(collision)
	world.add_child(body)
	return body

func _cargo3(p: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.position = p
	body.mass = 40.0
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.can_sleep = false
	body.collision_layer = 4
	var collision := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.25
	collision.shape = shape
	body.add_child(collision)
	world.add_child(body)
	return body

func _repeat_tethers() -> void:
	var suit2 := _actor2("soak:rope2", Vector3(0.0, 20.0, 0.0))
	var suit3 := _actor3("soak:rope3", Vector3(0.0, 20.0, 0.0))
	var cargo2 := _cargo2(Vector3(4.0, 20.0, 0.0))
	var cargo3 := _cargo3(Vector3(4.0, 20.0, 0.0))
	await _step(3)
	var start: int = Engine.get_physics_frames()
	var max_momentum: Array[float] = [0.0, 0.0]
	var max_energy: Array[float] = [0.0, 0.0]
	var max_tension: Array[float] = [0.0, 0.0]
	var admissions: int = 0
	var detachments: int = 0
	var finite: bool = true
	var reserves: Array[float] = [suit2.session.propellant_ns, suit3.session.propellant_ns]
	for cycle: int in range(120):
		var delta2: Vector3 = Actor2.canonical(cargo2.global_position - suit2.global_position)
		var delta3: Vector3 = cargo3.global_position - suit3.global_position
		admissions += 1 if suit2.attach_tether(cargo2, Vector3.ZERO, maxf(0.8, delta2.length() + 0.01)) else 0
		admissions += 1 if suit3.attach_tether(cargo3, Vector3.ZERO, maxf(0.8, delta3.length() + 0.01)) else 0
		var impulse2: Vector3 = delta2.normalized() * 3.0
		var impulse3: Vector3 = delta3.normalized() * 3.0
		suit2.apply_central_impulse(Actor2.canvas(-impulse2))
		cargo2.apply_central_impulse(Actor2.canvas(impulse2))
		suit3.apply_central_impulse(-impulse3)
		cargo3.apply_central_impulse(impulse3)
		var hold: int = Engine.get_physics_frames()
		while Engine.get_physics_frames() - hold < 30:
			await _step(1)
			var v2: Vector3 = Actor2.canonical(suit2.linear_velocity)
			var c2: Vector3 = Actor2.canonical(cargo2.linear_velocity)
			var v3: Vector3 = suit3.linear_velocity
			var c3: Vector3 = cargo3.linear_velocity
			max_momentum[0] = maxf(max_momentum[0], (v2 * suit2.mass + c2 * cargo2.mass).length())
			max_momentum[1] = maxf(max_momentum[1], (v3 * suit3.mass + c3 * cargo3.mass).length())
			max_energy[0] = maxf(max_energy[0], 0.5 * (suit2.mass * v2.length_squared() + cargo2.mass * c2.length_squared()))
			max_energy[1] = maxf(max_energy[1], 0.5 * (suit3.mass * v3.length_squared() + cargo3.mass * c3.length_squared()))
			max_tension[0] = maxf(max_tension[0], suit2.session.tether.tension_n)
			max_tension[1] = maxf(max_tension[1], suit3.session.tether.tension_n)
			finite = finite and v2.is_finite() and c2.is_finite() and v3.is_finite() and c3.is_finite()
		suit2.release_tether()
		suit3.release_tether()
		detachments += 1 if not suit2.session.tether.active else 0
		detachments += 1 if not suit3.session.tether.active else 0
		await _step(15)
	_check(admissions == 240 and detachments == 240, "120 real tether admission/detachment cycles in both domains")
	_check(finite, "repeated rope forces remain finite")
	_check(max_momentum[0] < 0.05 and max_momentum[1] < 0.05, "repeated rope conserves pair momentum within 0.05 N s")
	_check(max_tension[0] > 1.0 and max_tension[1] > 1.0, "repeated tether fixture actually loaded both ropes")
	_check(max_energy[0] < 2.0 and max_energy[1] < 2.0, "damped tether cycles do not accumulate runaway kinetic energy")
	_check(suit2.session.propellant_ns == reserves[0] and suit3.session.propellant_ns == reserves[1], "inertial tether soak consumes no hidden corrective thrust")
	_check(suit2.get_collision_exceptions().is_empty() and suit3.get_collision_exceptions().is_empty(), "rope lifecycle leaves no collision exclusions")
	suit2.attach_tether(cargo2)
	suit3.attach_tether(cargo3)
	cargo2.queue_free()
	cargo3.queue_free()
	await _step(3)
	_check(not suit2.session.tether.active and not suit3.session.tether.active, "retired anchors release after repeated attachment history")
	metrics.repeated_tethers = {"cycles_per_domain": 120, "actual_ticks": Engine.get_physics_frames() - start,
		"max_pair_momentum_kg_m_s": max_momentum, "max_kinetic_energy_j": max_energy, "max_tension_n": max_tension}
	suit2.queue_free()
	suit3.queue_free()
	await _step(2)

func _moving_supports() -> void:
	var pad2 := AnimatableBody2D.new()
	pad2.position = Actor2.canvas(Vector3(300.0, 0.0, 0.0))
	pad2.collision_layer = 1
	pad2.set_meta("es_magnetic", true)
	var collision2 := CollisionShape2D.new()
	var shape2 := RectangleShape2D.new()
	shape2.size = Vector2(16.0, 1.0) * 64.0
	collision2.shape = shape2
	pad2.add_child(collision2)
	world.add_child(pad2)
	var pad3 := AnimatableBody3D.new()
	pad3.position = Vector3(300.0, 0.0, 0.0)
	pad3.collision_layer = 1
	pad3.set_meta("es_magnetic", true)
	var collision3 := CollisionShape3D.new()
	var shape3 := BoxShape3D.new()
	shape3.size = Vector3(16.0, 1.0, 8.0)
	collision3.shape = shape3
	pad3.add_child(collision3)
	world.add_child(pad3)
	var suit2 := _actor2("soak:moving2", Vector3(300.0, 1.4, 0.0))
	var suit3 := _actor3("soak:moving3", Vector3(300.0, 1.4, 0.0))
	suit2.session.boots_armed = true
	suit3.session.boots_armed = true
	await _step(120)
	var driver := MovingSupportDriver.new()
	driver.pad2 = pad2
	driver.pad3 = pad3
	driver.actor2 = suit2
	driver.actor3 = suit3
	world.add_child(driver)
	var start: int = Engine.get_physics_frames()
	await _step(support_ticks)
	_check(driver.finite, "translating and rotating magnetic support remains finite")
	_check(driver.maximum_published_pose_error_m < 0.025, "fixture publishes translation and rotation in one completed support transform")
	_check(driver.attached[0] >= driver.sampled * 0.99 and driver.attached[1] >= driver.sampled * 0.99, "moving support magnetic attachment uptime at least 99 percent")
	_check(driver.max_offset_m[0] < 0.6, "2D moving reference frame limits accumulated sole drift to 0.6 m")
	_check(driver.max_offset_m[1] < 0.6, "3D moving reference frame limits accumulated sole drift to 0.6 m")
	_check(driver.max_tilt_rad[0] < deg_to_rad(12.0) and driver.max_tilt_rad[1] < deg_to_rad(12.0), "suit posture tracks rotating support within 12 degrees")
	metrics.moving_support = {"actual_ticks": Engine.get_physics_frames() - start, "sampled_fixed_ticks": driver.sampled,
		"simulated_seconds": driver.elapsed, "angular_rate_rad_s": driver.omega, "linear_amplitude_m": 2.0,
		"attached_samples": driver.attached, "maximum_relative_offset_m": driver.max_offset_m,
		"maximum_relative_tilt_rad": driver.max_tilt_rad, "observations": driver.observations,
		"maximum_published_support_pose_error_m": driver.maximum_published_pose_error_m}
	driver.queue_free()
	suit2.queue_free()
	suit3.queue_free()
	pad2.queue_free()
	pad3.queue_free()
	await _step(3)

func _scaling() -> void:
	var results: Array = []
	for count: int in [4, 16, 64]:
		var actors: Array = []
		for index: int in range(count):
			var p := Vector3(1000.0 + index * 4.0, 40.0, 0.0)
			actors.append(_actor2("soak:scale2:" + str(index), p))
			actors.append(_actor3("soak:scale3:" + str(index), p))
		await _step(30)
		var start: int = Engine.get_physics_frames()
		var started_us: int = Time.get_ticks_usec()
		var actual_ticks: int = await _step(600)
		var elapsed_us: int = Time.get_ticks_usec() - started_us
		var finite: bool = true
		for actor: Node in actors:
			finite = finite and actor.global_position.is_finite() and actor.linear_velocity.length() < 0.0001
			actor.queue_free()
		_check(finite, "coasting active suit population remains finite and at rest " + str(count) + " per domain")
		results.append({"suits_per_domain": count, "total_active_suits": count * 2,
			"actual_ticks": actual_ticks, "start_tick": start, "elapsed_wall_us": elapsed_us,
			"headless_whole_loop_wall_us_per_tick": float(elapsed_us) / actual_ticks})
		await _step(3)
	metrics.scaling = results

func _run() -> void:
	var backend2: String = PhysicsServer2D.get_class()
	var backend3: String = PhysicsServer3D.get_class()
	_check("Rapier" in backend2 and "Rapier" in backend3, "actual simultaneous Rapier backends required")
	world = Node.new()
	root.add_child(world)
	var baseline_nodes: int = get_node_count()
	var start: int = Engine.get_physics_frames()
	await _repeat_tethers()
	_check(get_node_count() == baseline_nodes, "tether cohort frees all body and visual nodes")
	await _moving_supports()
	_check(get_node_count() == baseline_nodes, "moving-support cohort frees all body and driver nodes")
	await _scaling()
	_check(get_node_count() == baseline_nodes, "active-body cohorts return node count to baseline")
	metrics.actual_total_ticks = Engine.get_physics_frames() - start
	metrics.simulated_seconds = float(metrics.actual_total_ticks) / Engine.physics_ticks_per_second
	metrics.fixed_rate_hz = Engine.physics_ticks_per_second
	metrics.evidence_class = "headless_functional_and_host_loop_cost_only_not_hardware_rendered_throughput"
	print("ES_PHYSICAL_RESULT " + JSON.stringify({"suite": "actors_soak", "checks": checks,
		"failures": failures, "retained_failures": retained_failures,
		"backend_2d": backend2, "backend_3d": backend3, "metrics": metrics}))
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
