extends SceneTree
## Godot 4.8 ABI boundary, with real Rapier bodies and an existing 6DOF joint.
## This verifies the documented non-Jolt result; it does not claim quaternion drives.

var checks: int = 0
var failures: int = 0
var rows: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String, measured: Variant = null) -> void:
	checks += 1
	rows.append({"case": label, "pass": ok, "measured": measured})
	if not ok:
		failures += 1
		push_error("GODOT48_COMPATIBILITY: " + label + " measured=" + str(measured))

func body_at(point: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.position = point
	body.mass = 2.0
	body.gravity_scale = 0.0
	body.can_sleep = false
	body.collision_layer = 0
	body.collision_mask = 0
	var node := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.2
	node.shape = shape
	body.add_child(node)
	root.add_child(body)
	return body

func ticks(count: int) -> void:
	for _frame in range(count):
		await physics_frame
	await process_frame

func _run() -> void:
	check(PhysicsServer2D.get_class() == "RapierPhysicsServer2D", "actual_rapier_2d")
	check(PhysicsServer3D.get_class() == "RapierPhysicsServer3D", "actual_rapier_3d")
	var setter := "generic_6dof_joint_set_angular_target_rotation"
	var getter := "generic_6dof_joint_get_angular_target_rotation"
	check(PhysicsServer3D.has_method(setter) and PhysicsServer3D.has_method(getter), "godot48_required_methods_available")
	if not PhysicsServer3D.has_method(setter) or not PhysicsServer3D.has_method(getter):
		finish()
		return
	var a := body_at(Vector3(-1, 0, 0))
	var b := body_at(Vector3(1, 0, 0))
	await ticks(2)
	var joint := PhysicsServer3D.joint_create()
	PhysicsServer3D.joint_make_generic_6dof(joint, a.get_rid(), Transform3D(Basis.IDENTITY, Vector3.RIGHT),
		b.get_rid(), Transform3D(Basis.IDENTITY, Vector3.LEFT))
	check(joint.is_valid(), "real_native_6dof_joint_created")
	var parameters := {
		PhysicsServer3D.G6DOF_JOINT_ANGULAR_SPRING_STIFFNESS: 2.0,
		PhysicsServer3D.G6DOF_JOINT_ANGULAR_SPRING_DAMPING: 0.7,
		PhysicsServer3D.G6DOF_JOINT_ANGULAR_SPRING_EQUILIBRIUM_POINT: 0.02,
		PhysicsServer3D.G6DOF_JOINT_ANGULAR_MOTOR_TARGET_VELOCITY: 0.1,
		PhysicsServer3D.G6DOF_JOINT_ANGULAR_MOTOR_FORCE_LIMIT: 0.5,
	}
	for axis in [Vector3.AXIS_X, Vector3.AXIS_Y, Vector3.AXIS_Z]:
		PhysicsServer3D.generic_6dof_joint_set_flag(joint, axis, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_ANGULAR_LIMIT, false)
		PhysicsServer3D.generic_6dof_joint_set_flag(joint, axis, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_ANGULAR_SPRING, true)
		PhysicsServer3D.generic_6dof_joint_set_flag(joint, axis, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_MOTOR, false)
		for parameter in parameters:
			PhysicsServer3D.generic_6dof_joint_set_param(joint, axis, parameter, parameters[parameter])
			check(is_equal_approx(PhysicsServer3D.generic_6dof_joint_get_param(joint, axis, parameter), parameters[parameter]),
				"legacy_parameter_before_target_" + str(axis) + "_" + str(parameter))
	# The newly required setter must explicitly warn and leave the legacy axis
	# control state unchanged. Godot's own 4.8 docs specify identity for non-Jolt.
	PhysicsServer3D.call(setter, joint, Quaternion(Vector3.UP, 0.25))
	var observed: Quaternion = PhysicsServer3D.call(getter, joint)
	check(observed.is_equal_approx(Quaternion.IDENTITY), "documented_non_jolt_identity_result", observed)
	for axis in [Vector3.AXIS_X, Vector3.AXIS_Y, Vector3.AXIS_Z]:
		for parameter in parameters:
			check(is_equal_approx(PhysicsServer3D.generic_6dof_joint_get_param(joint, axis, parameter), parameters[parameter]),
				"legacy_parameter_preserved_" + str(axis) + "_" + str(parameter))
		check(PhysicsServer3D.generic_6dof_joint_get_flag(joint, axis, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_ANGULAR_SPRING),
			"legacy_spring_flag_preserved_" + str(axis))
		check(not PhysicsServer3D.generic_6dof_joint_get_flag(joint, axis, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_MOTOR),
			"legacy_motor_flag_preserved_" + str(axis))
	await ticks(60)
	check(a.global_transform.is_finite() and b.global_transform.is_finite(), "legacy_joint_steps_remain_finite")
	check(a.angular_velocity.is_finite() and b.angular_velocity.is_finite(), "legacy_joint_velocities_remain_finite")
	PhysicsServer3D.free_rid(joint)
	a.queue_free()
	b.queue_free()
	await ticks(2)
	finish()

func finish() -> void:
	print("ES_PHYSICAL_RESULT ", JSON.stringify({"suite": "godot48_compatibility", "checks": checks, "failures": failures,
		"backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(), "rows": rows,
		"new_quaternion_drive_supported": false, "scope": "Godot 4.8 documented non-Jolt ABI behavior and preserved legacy axis interface"}))
	quit(0 if failures == 0 else 1)
