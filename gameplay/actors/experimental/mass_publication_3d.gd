extends "res://gameplay/actors/astronaut_3d.gd"
## Isolated native-publication candidate; selected actor remains unchanged.
var publication_probe: Dictionary = {}

func import_snapshot(record: Dictionary) -> bool:
	if not super(record):
		return false
	_publish_native_mass_properties()
	return true

func _publish_native_mass_properties() -> void:
	if not is_inside_tree():
		return
	var rid: RID = get_rid()
	var before: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(rid)
	var before_velocity: Vector3 = before.linear_velocity if before != null else Vector3.ZERO
	var before_spin: Vector3 = before.angular_velocity if before != null else Vector3.ZERO
	force_update_transform()
	# Reset marks native properties pending; setters bypass Node equal-value elision.
	# The centred capsule's authored COM is restored along with mass and inertia.
	PhysicsServer3D.body_reset_mass_properties(rid)
	PhysicsServer3D.body_set_param(rid, PhysicsServer3D.BODY_PARAM_MASS, mass)
	PhysicsServer3D.body_set_param(rid, PhysicsServer3D.BODY_PARAM_CENTER_OF_MASS, center_of_mass)
	PhysicsServer3D.body_set_param(rid, PhysicsServer3D.BODY_PARAM_INERTIA, inertia)
	PhysicsServer3D.body_apply_central_impulse(rid, Vector3.ZERO)
	var after: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(rid)
	publication_probe = {"native_available": before != null and after != null}
	if after != null:
		publication_probe.zero_impulse_velocity_delta = after.linear_velocity.distance_to(before_velocity)
		publication_probe.zero_impulse_spin_delta = after.angular_velocity.distance_to(before_spin)
