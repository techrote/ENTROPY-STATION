extends RefCounted
## Optional ES-PHYSICAL-005 paired dynamic-support actuator.
## Publishes both wrenches in the same Node pre-solve phase. Its result does not
## claim that the native contact solver conserves angular momentum afterwards.
const PPM: float = 64.0
var pending: Dictionary = {}
var published_count: int = 0
var rejected_count: int = 0
var maximum_delay_ticks: int = 0
var last_rejection: String = ""

func clear() -> void:
	pending.clear()

static func _has_property(body: Object, property: String) -> bool:
	for item: Dictionary in body.get_property_list():
		if str(item.name) == property:
			return true
	return false

static func _generation(body: Object) -> int:
	return int(body.get("generation")) if _has_property(body, "generation") else 0

static func _authority(body: Object) -> bool:
	for property: String in ["authority_active", "authoritative"]:
		if _has_property(body, property) and not bool(body.get(property)):
			return false
	return true

static func dynamic_surface(surface: Object) -> bool:
	return is_instance_valid(surface) and (surface is RigidBody2D or surface is RigidBody3D) and not surface.freeze and _authority(surface)

func prepare(actor: Node, surface: Object, force_n: Vector3, torque_nm: Vector3, impulse_ns: Vector3, magnetic: bool) -> bool:
	pending.clear()
	if not dynamic_surface(surface) or not force_n.is_finite() or not torque_nm.is_finite() or not impulse_ns.is_finite():
		return false
	if (actor is RigidBody2D) != (surface is RigidBody2D):
		return false
	pending = {"surface": weakref(surface), "actor_generation": _generation(actor),
		"surface_generation": _generation(surface), "prepared_tick": Engine.get_physics_frames(),
		"force_n": force_n, "torque_nm": torque_nm, "impulse_ns": impulse_ns, "magnetic": magnetic}
	return true

func _reject(reason: String) -> bool:
	rejected_count += 1
	last_rejection = reason
	return false

func publish(actor: Node, delta: float) -> bool:
	if pending.is_empty():
		return false
	var command: Dictionary = pending
	pending = {}
	var delay: int = Engine.get_physics_frames() - int(command.prepared_tick)
	if delay < 0 or delay > 1 or not is_finite(delta) or delta <= 0.0 or delta > 0.1:
		return _reject("expired_exchange")
	if not is_instance_valid(actor) or not actor.is_inside_tree() or actor.is_queued_for_deletion() or actor.freeze or not _authority(actor) or _generation(actor) != int(command.actor_generation):
		return _reject("actor_authority_changed")
	var surface: Object = command.surface.get_ref()
	if not dynamic_surface(surface) or surface.is_queued_for_deletion() or not surface.is_inside_tree() or _generation(surface) != int(command.surface_generation):
		return _reject("support_authority_changed")
	if (int(actor.collision_mask) & int(surface.collision_layer)) == 0:
		return _reject("support_filter_changed")
	# A queued jump is an intentional release impulse. An ordinary boots-off
	# operation instead cancels an unconsumed magnetic actuator command.
	var impulse: Vector3 = command.impulse_ns
	if bool(command.magnetic) and not actor.session.boots_armed and impulse.length_squared() == 0.0:
		return _reject("magnetic_attachment_released")
	var force: Vector3 = command.force_n
	var torque: Vector3 = command.torque_nm
	if actor is RigidBody3D:
		var a: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(actor.get_rid())
		var b: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(surface.get_rid())
		if a == null or b == null or a.inverse_mass <= 0.0 or b.inverse_mass <= 0.0:
			return _reject("missing_dynamic_state")
		var arm: Vector3 = (a.transform.origin + a.center_of_mass) - (b.transform.origin + b.center_of_mass)
		# These central-force plus torque wrenches are algebraically equivalent
		# to a common contact-point action/reaction with the requested suit torque.
		# Their total P and H increments vanish about every reference origin.
		actor.apply_central_force(force)
		actor.apply_torque(torque)
		surface.apply_central_force(-force)
		surface.apply_torque(-torque - arm.cross(force))
		if impulse.length_squared() > 0.0:
			actor.apply_central_impulse(impulse)
			surface.apply_central_impulse(-impulse)
			surface.apply_torque_impulse(-arm.cross(impulse))
	else:
		var a: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(actor.get_rid())
		var b: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(surface.get_rid())
		if a == null or b == null or a.inverse_mass <= 0.0 or b.inverse_mass <= 0.0:
			return _reject("missing_dynamic_state")
		var offset: Vector2 = (a.transform.origin + a.center_of_mass) - (b.transform.origin + b.center_of_mass)
		var arm := Vector3(offset.x / PPM, -offset.y / PPM, 0.0)
		actor.apply_central_force(Vector2(force.x, -force.y) * PPM)
		actor.apply_torque(-torque.z * PPM * PPM)
		surface.apply_central_force(Vector2(-force.x, force.y) * PPM)
		surface.apply_torque((torque + arm.cross(force)).z * PPM * PPM)
		if impulse.length_squared() > 0.0:
			actor.apply_central_impulse(Vector2(impulse.x, -impulse.y) * PPM)
			surface.apply_central_impulse(Vector2(-impulse.x, impulse.y) * PPM)
			surface.apply_torque_impulse(arm.cross(impulse).z * PPM * PPM)
	maximum_delay_ticks = maxi(maximum_delay_ticks, delay)
	published_count += 1
	return true

func snapshot() -> Dictionary:
	return {"pending": not pending.is_empty(), "published": published_count,
		"rejected": rejected_count, "maximum_delay_ticks": maximum_delay_ticks,
		"last_rejection": last_rejection, "scope": "paired_application_wrench_only"}
