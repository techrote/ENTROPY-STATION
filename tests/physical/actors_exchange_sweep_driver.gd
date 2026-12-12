extends "res://tests/physical/actors_pair_force_driver.gd"
## Isolated equal-duration probe; never installed on a selected actor.
var target_ticks: int = 120
var warmup_ticks: int = 12
var flush_ticks: int = 6
var impulse_mode: bool = false
var origin_m := Vector3.ZERO
var sampler: Callable
var done: bool = false
var initial: Dictionary = {}
var loaded: Dictionary = {}
var flushed: Dictionary = {}
var loaded_tick: int = -1
var flushed_tick: int = -1
var force_started_tick: int = -1
var maximum_contacts: Array[int] = [0, 0]
var native_state_failures: int = 0
var maximum_immediate_pair_error: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _warmup_elapsed: int = 0

func _physics_process(delta: float) -> void:
	if done:
		return
	if _warmup_elapsed < warmup_ticks:
		_warmup_elapsed += 1
		return
	var tick: int = Engine.get_physics_frames()
	if initial.is_empty():
		initial = sampler.call()
		force_started_tick = tick
	if applied_ticks < target_ticks:
		_record_contacts()
		if impulse_mode:
			_publish_impulse_pair(delta)
		else:
			enabled = true
			super(delta)
			enabled = false
		return
	if loaded.is_empty():
		loaded = sampler.call()
		loaded_tick = tick
	if tick - loaded_tick >= flush_ticks:
		flushed = sampler.call()
		flushed_tick = tick
		done = true

func _record_contacts() -> void:
	var state2: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(actor_2d.get_rid())
	var state3: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(actor_3d.get_rid())
	if state2 == null or state3 == null:
		native_state_failures += 1
		return
	maximum_contacts[0] = maxi(maximum_contacts[0], state2.get_contact_count())
	maximum_contacts[1] = maxi(maximum_contacts[1], state3.get_contact_count())

func _native_momenta() -> Array[Vector3]:
	var p2 := Vector3.ZERO
	var p3 := Vector3.ZERO
	var h2: float = 0.0
	var h3 := Vector3.ZERO
	for body: RigidBody2D in [actor_2d, support_2d]:
		var state: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(body.get_rid())
		if state == null or state.inverse_mass <= 0.0 or state.inverse_inertia <= 0.0:
			native_state_failures += 1
			return []
		var com: Vector3 = canonical(state.transform.origin + state.center_of_mass)
		var momentum: Vector3 = canonical(state.linear_velocity) / state.inverse_mass
		p2 += momentum
		h2 += (com - origin_m).cross(momentum).z - state.angular_velocity / state.inverse_inertia / (PPM * PPM)
	for body: RigidBody3D in [actor_3d, support_3d]:
		var state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(body.get_rid())
		if state == null or state.inverse_mass <= 0.0:
			native_state_failures += 1
			return []
		var com: Vector3 = state.transform.origin + state.center_of_mass
		var momentum: Vector3 = state.linear_velocity / state.inverse_mass
		p3 += momentum
		h3 += (com - origin_m).cross(momentum) + state.inverse_inertia_tensor.inverse() * state.angular_velocity
	return [p2, p3, Vector3(0.0, 0.0, h2), h3]

func _publish_impulse_pair(delta: float) -> void:
	var before: Array[Vector3] = _native_momenta()
	var a2: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(actor_2d.get_rid())
	var b2: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(support_2d.get_rid())
	var a3: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(actor_3d.get_rid())
	var b3: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(support_3d.get_rid())
	if before.size() != 4 or a2 == null or b2 == null or a3 == null or b3 == null:
		native_state_failures += 1
		applied_ticks += 1
		applied_seconds += delta
		return
	var impulse: Vector3 = force_n * delta
	var angular_impulse: Vector3 = torque_nm * delta
	var com2: Vector3 = canonical(a2.transform.origin + a2.center_of_mass)
	var point2: Vector3 = canonical(b2.transform.origin) + Vector3(0.0, 0.5, 0.0)
	var reaction2: Vector3 = -angular_impulse - (com2 - point2).cross(impulse)
	actor_2d.apply_central_impulse(canvas(impulse))
	actor_2d.apply_torque_impulse(-angular_impulse.z * PPM * PPM)
	support_2d.apply_impulse(canvas(-impulse), canvas(point2) - b2.transform.origin)
	support_2d.apply_torque_impulse(-reaction2.z * PPM * PPM)
	var com3: Vector3 = a3.transform.origin + a3.center_of_mass
	var point3: Vector3 = b3.transform.origin + Vector3(0.0, 0.5, 0.0)
	var reaction3: Vector3 = -angular_impulse - (com3 - point3).cross(impulse)
	actor_3d.apply_central_impulse(impulse)
	actor_3d.apply_torque_impulse(angular_impulse)
	support_3d.apply_impulse(-impulse, point3 - b3.transform.origin)
	support_3d.apply_torque_impulse(reaction3)
	var after: Array[Vector3] = _native_momenta()
	if after.size() == 4:
		for index: int in range(4):
			maximum_immediate_pair_error[index] = maxf(maximum_immediate_pair_error[index], after[index].distance_to(before[index]))
	applied_ticks += 1
	applied_seconds += delta
