extends "res://gameplay/actors/astronaut_2d.gd"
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
	var before: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(rid)
	var before_velocity: Vector2 = before.linear_velocity if before != null else Vector2.ZERO
	var before_spin: float = before.angular_velocity if before != null else 0.0
	# Reset marks native properties pending; setters bypass Node equal-value elision.
	# The centred capsule's authored COM is restored along with mass and inertia.
	PhysicsServer2D.body_reset_mass_properties(rid)
	PhysicsServer2D.body_set_param(rid, PhysicsServer2D.BODY_PARAM_MASS, mass)
	PhysicsServer2D.body_set_param(rid, PhysicsServer2D.BODY_PARAM_CENTER_OF_MASS, center_of_mass)
	PhysicsServer2D.body_set_param(rid, PhysicsServer2D.BODY_PARAM_INERTIA, inertia)
	PhysicsServer2D.body_apply_central_impulse(rid, Vector2.ZERO)
	var after: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(rid)
	publication_probe = {"native_available": before != null and after != null}
	if after != null:
		publication_probe.zero_impulse_velocity_delta = canonical(after.linear_velocity - before_velocity).length()
		publication_probe.zero_impulse_spin_delta = absf(after.angular_velocity - before_spin)
