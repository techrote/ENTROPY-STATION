extends "res://tests/physical/actors_test.gd"
## Immediate actuator and lifecycle oracle. Later native-contact drift is tested
## by the unmodified actors_support_momentum suite, which remains a separate gate.
const Exchange = preload("res://gameplay/actors/support_exchange.gd")

func _run() -> void:
	_check(PhysicsServer2D.get_class() == "RapierPhysicsServer2D", "actual planar Rapier backend")
	_check(PhysicsServer3D.get_class() == "RapierPhysicsServer3D", "actual volumetric Rapier backend")
	world = Node.new()
	root.add_child(world)
	for dimension: int in [2, 3]:
		await _paired_wrench(dimension, Vector3.ZERO)
		await _paired_wrench(dimension, Vector3(500.0, 0.0, 0.0))
		await _force_step(dimension)
		await _authority_fences(dimension)
	print("ES_PHYSICAL_RESULT " + JSON.stringify({"suite": "support_exchange_005", "checks": checks,
		"failures": failures, "retained_failures": retained_failures, "metrics": metrics,
		"backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(),
		"scope": "immediate_native_wrench_response_and_authority_fences_not_later_contact_conservation"}))
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)

func _body(dimension: int, id: String, p: Vector3) -> Node:
	var actor: Node = Actor2.new() if dimension == 2 else Actor3.new()
	actor.configure(id, p, "inertial")
	actor.set_gravity(Vector3.ZERO)
	actor.reciprocal_dynamic_support = false
	actor.collision_mask = 15
	world.add_child(actor)
	return actor

func _momenta(bodies: Array, origin: Vector3) -> Array[Vector3]:
	var linear := Vector3.ZERO
	var angular := Vector3.ZERO
	for body: Node in bodies:
		if body is RigidBody2D:
			var state: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(body.get_rid())
			var p: Vector3 = Actor2.canonical(state.linear_velocity) / state.inverse_mass
			var com: Vector3 = Actor2.canonical(state.transform.origin + state.center_of_mass)
			linear += p
			angular += (com - origin).cross(p) + Vector3(0.0, 0.0, -state.angular_velocity / state.inverse_inertia / (64.0 * 64.0))
		else:
			var state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(body.get_rid())
			var p: Vector3 = state.linear_velocity / state.inverse_mass
			var com: Vector3 = state.transform.origin + state.center_of_mass
			linear += p
			angular += (com - origin).cross(p) + state.inverse_inertia_tensor.inverse() * state.angular_velocity
	return [linear, angular]

func _paired_wrench(dimension: int, origin: Vector3) -> void:
	var actor: Node = _body(dimension, "wrench:actor", origin + Vector3(0.0, 2.0, 0.0))
	var support: Node = _body(dimension, "wrench:support", origin + Vector3(2.0, 0.0, 0.0))
	await _step(3)
	var exchange = Exchange.new()
	var before: Array[Vector3] = _momenta([actor, support], origin)
	_check(exchange.prepare(actor, support, Vector3(400.0, -1400.0, 0.0), Vector3(0.0, 0.0, 13.0), Vector3(0.3, 0.4, 0.0), false), str(dimension) + " finite support admits bounded wrench")
	_check(exchange.publish(actor, 1.0 / 60.0), str(dimension) + " paired wrench published")
	var after: Array[Vector3] = _momenta([actor, support], origin)
	var errors: Array[float] = [before[0].distance_to(after[0]), before[1].distance_to(after[1])]
	_check(errors[0] < 0.05, str(dimension) + " immediate pair linear momentum within original impulse-control bound")
	_check(errors[1] < 0.05, str(dimension) + " immediate pair angular momentum within original impulse-control bound")
	_check(not exchange.publish(actor, 1.0 / 60.0), str(dimension) + " consumed exchange cannot apply twice")
	var repeated: Array[Vector3] = _momenta([actor, support], origin)
	_check(repeated == after, str(dimension) + " duplicate publication has no physical effect")
	metrics[str(dimension) + "d_origin_" + str(origin.x)] = {"immediate_errors": errors, "receipt": exchange.snapshot()}
	actor.queue_free()
	support.queue_free()
	await _step(2)

func _force_step(dimension: int) -> void:
	var actor: Node = _body(dimension, "force:actor", Vector3(0.0, 2.0, 0.0))
	var support: Node = _body(dimension, "force:support", Vector3(2.0, 0.0, 0.0))
	await _step(3)
	var exchange = Exchange.new()
	var before: Array[Vector3] = _momenta([actor, support], Vector3.ZERO)
	_check(exchange.prepare(actor, support, Vector3(400.0, -1400.0, 0.0), Vector3(0.0, 0.0, 13.0), Vector3.ZERO, false), str(dimension) + " force-only command admitted")
	_check(exchange.publish(actor, 1.0 / 60.0), str(dimension) + " force-only command published")
	# Applied forces affect the next native pipeline. No collision or post-step
	# state repair participates in this independent force/torque response check.
	await _step(2)
	var after: Array[Vector3] = _momenta([actor, support], Vector3.ZERO)
	var errors: Array[float] = [before[0].distance_to(after[0]), before[1].distance_to(after[1])]
	_check(actor.linear_velocity.length() > 0.01 and support.linear_velocity.length() > 0.01, str(dimension) + " both finite bodies respond to paired force")
	_check(errors[0] < 0.05, str(dimension) + " force-only native step conserves pair linear momentum")
	_check(errors[1] < 0.05, str(dimension) + " force-only native step conserves pair angular momentum")
	metrics[str(dimension) + "d_force_native_step"] = {"momentum_errors": errors, "receipt": exchange.snapshot()}
	actor.queue_free()
	support.queue_free()
	await _step(2)

func _authority_fences(dimension: int) -> void:
	var actor: Node = _body(dimension, "fence:actor", Vector3(0.0, 2.0, 0.0))
	var support: Node = _body(dimension, "fence:support", Vector3(2.0, 0.0, 0.0))
	await _step(3)
	var exchange = Exchange.new()
	var force := Vector3(100.0, 200.0, 0.0)
	for fence: String in ["actor_generation", "support_generation", "inactive_actor", "inactive_support", "frozen_actor", "frozen_support", "collision_filter", "boots_off", "expired", "invalid_delta", "retired_support"]:
		var before: Array[Vector3] = _momenta([actor, support], Vector3.ZERO)
		_check(exchange.prepare(actor, support, force, Vector3.ZERO, Vector3.ZERO, fence == "boots_off"), str(dimension) + " prepare before " + fence)
		match fence:
			"actor_generation": actor.generation += 1
			"support_generation": support.generation += 1
			"inactive_actor": actor.authority_active = false
			"inactive_support": support.authority_active = false
			"frozen_actor": actor.freeze = true
			"frozen_support": support.freeze = true
			"collision_filter": support.collision_layer = 0
			"boots_off": actor.session.boots_armed = false
			"expired": await _step(3)
			"retired_support": support.queue_free()
		_check(not exchange.publish(actor, INF if fence == "invalid_delta" else 1.0 / 60.0), str(dimension) + " rejects " + fence)
		var after: Array[Vector3] = _momenta([actor, support], Vector3.ZERO)
		_check(before == after, str(dimension) + " rejection applies neither half of wrench: " + fence)
		if fence == "inactive_actor": actor.authority_active = true
		if fence == "inactive_support": support.authority_active = true
		if fence == "frozen_actor": actor.freeze = false
		if fence == "frozen_support": support.freeze = false
		if fence == "collision_filter": support.collision_layer = 2
	actor.queue_free()
	await _step(2)
