extends "res://tests/physical/actors_test.gd"
## Retained open qualification case. A free support must not mint pair momentum.
func _run() -> void:
	var backend2: String = PhysicsServer2D.get_class()
	var backend3: String = PhysicsServer3D.get_class()
	_check(backend2 == "RapierPhysicsServer2D" and backend3 == "RapierPhysicsServer3D", "actual simultaneous Rapier required")
	world = Node.new()
	root.add_child(world)
	await _support_momentum()
	print("ES_PHYSICAL_RESULT " + JSON.stringify({"suite": "actors_support_momentum", "checks": checks,
		"failures": failures, "retained_failures": retained_failures,
		"backend_2d": backend2, "backend_3d": backend3, "metrics": metrics}))
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)

func _support_momentum() -> void:
	var origin := Vector3(500.0, 0.0, 0.0)
	var pad2 := _cargo2(origin)
	pad2.mass = 1000.0
	pad2.inertia = pad2.mass * (20.0 * 20.0 + 1.0) / 12.0 * 64.0 * 64.0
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
	var suit2 = Actor2.new()
	suit2.configure("test:momentum2", origin + Vector3(0.0, 1.4, 0.0), "inertial")
	suit2.set_gravity(Vector3.ZERO)
	suit2.session.boots_armed = true
	world.add_child(suit2)
	var suit3 = Actor3.new()
	suit3.configure("test:momentum3", origin + Vector3(0.0, 1.4, 0.0), "inertial")
	suit3.session.boots_armed = true
	world.add_child(suit3)
	await _step(12)
	await _step(120, [[suit2, {"move": Vector3.RIGHT}], [suit3, {"move": Vector3.RIGHT}]])
	var p2: Vector3 = Actor2.canonical(suit2.linear_velocity) * suit2.mass + Actor2.canonical(pad2.linear_velocity) * pad2.mass
	var p3: Vector3 = suit3.linear_velocity * suit3.mass + pad3.linear_velocity * pad3.mass
	var l2: float = 0.0
	for body: RigidBody2D in [suit2, pad2]:
		l2 += (Actor2.canonical(body.global_position) - origin).cross(Actor2.canonical(body.linear_velocity) * body.mass).z - body.angular_velocity * body.inertia / (64.0 * 64.0)
	var l3 := Vector3.ZERO
	for body: RigidBody3D in [suit3, pad3]:
		var basis: Basis = body.global_basis.orthonormalized()
		l3 += (body.global_position - origin).cross(body.linear_velocity * body.mass) + basis * (body.inertia * (basis.inverse() * body.angular_velocity))
	metrics.dynamic_support_momentum_kg_m_s = [p2.length(), p3.length()]
	metrics.dynamic_support_angular_momentum_kg_m2_s = [absf(l2), l3.length()]
	_check(suit2.magnetic and suit3.magnetic, "dynamic support momentum fixture retains real boot contact")
	_check(Actor2.canonical(suit2.global_position).x > 503.0 and suit3.global_position.x > 503.0, "dynamic support momentum fixture actually traverses")
	_check(p2.length() < 0.05 and p3.length() < 0.05, "locomotion exchanges linear momentum with dynamic support")
	_check(absf(l2) < 2.0, "planar support motor closes force and torque couple within 2 kg m2/s")
	_check(l3.length() < 2.0, "volumetric support motor closes force and torque couple within 2 kg m2/s")
	for body: Node in [suit2, suit3, pad2, pad3]:
		body.queue_free()
	await process_frame
