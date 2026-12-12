extends SceneTree
## Real server qualification. No mocked integrator and no automatic fallback pass.

const BACKEND = preload("res://core/physics_domains/backend_identity.gd")
const PPM: float = 64.0
var checks: int = 0
var failures: int = 0
var rows: Array[Dictionary] = []
var metrics: Dictionary = {}
var began_usec: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String, measured: Variant = null, expected: Variant = null) -> void:
	checks += 1
	rows.append({"case": label, "pass": ok, "measured": measured, "expected": expected})
	if not ok:
		failures += 1
		push_error("ES physics: " + label + " measured=" + str(measured))

func ticks(count: int) -> void:
	for _i in range(count):
		await physics_frame
	await process_frame

func body2(pos: Vector2, radius: float = 0.5, layer: int = 1) -> RigidBody2D:
	var body := RigidBody2D.new()
	body.position = pos * PPM
	body.mass = 2.0
	body.inertia = 2.0 * PPM * PPM
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.can_sleep = false
	body.collision_layer = layer
	body.collision_mask = layer
	body.max_contacts_reported = 8
	body.contact_monitor = true
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius * PPM
	shape.shape = circle
	body.add_child(shape)
	root.add_child(body)
	return body

func body3(pos: Vector3, radius: float = 0.5, layer: int = 1) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.position = pos
	body.mass = 2.0
	body.inertia = Vector3.ONE * 2.0
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.can_sleep = false
	body.collision_layer = layer
	body.collision_mask = layer
	body.max_contacts_reported = 8
	body.contact_monitor = true
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	shape.shape = sphere
	body.add_child(shape)
	root.add_child(body)
	return body

func wall2(pos: Vector2, size_m: Vector2, layer: int) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = pos * PPM
	body.collision_layer = layer
	body.collision_mask = layer
	var node := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size_m * PPM
	node.shape = shape
	body.add_child(node)
	root.add_child(body)
	return body

func wall3(pos: Vector3, size_m: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = layer
	body.collision_mask = layer
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size_m
	node.shape = shape
	body.add_child(node)
	root.add_child(body)
	return body

func _run() -> void:
	began_usec = Time.get_ticks_usec()
	var identity: Dictionary = BACKEND.inspect()
	metrics["identity"] = identity
	check(identity["backend_2d"] == "RapierPhysicsServer2D", "actual_rapier2d_authority", identity["backend_2d"])
	check(identity["backend_3d"] == "RapierPhysicsServer3D", "actual_rapier3d_authority", identity["backend_3d"])
	check(identity["registered_2d"] and identity["registered_3d"], "both_extension_classes_registered")
	check(identity["rapier_pair_active"], "simultaneous_pair_qualified_for_tests")
	check(Engine.physics_ticks_per_second == 60, "fixed_step_60_hz")
	if not identity["rapier_pair_active"]:
		finish(identity)
		return
	# Backend-independent force equations witnessed by real server state.
	var two := body2(Vector2(-20, -20), 0.5, 1)
	var three := body3(Vector3(-20, 20, 0), 0.5, 1)
	await ticks(3)
	two.apply_central_impulse(Vector2(2.0 * PPM, 0))
	three.apply_central_impulse(Vector3(2.0, 0, 0))
	two.apply_torque_impulse(-2.0 * PPM * PPM)
	three.apply_torque_impulse(Vector3(0, 0, 2.0))
	await ticks(3)
	check(absf(two.linear_velocity.x / PPM - 1.0) < 0.005, "2d_impulse_over_mass", two.linear_velocity.x / PPM, 1.0)
	check(absf(three.linear_velocity.x - 1.0) < 0.005, "3d_impulse_over_mass", three.linear_velocity.x, 1.0)
	check(absf(-two.angular_velocity - 1.0) < 0.005, "2d_torque_and_canvas_handedness", -two.angular_velocity, 1.0)
	check(absf(three.angular_velocity.z - 1.0) < 0.005, "3d_angular_impulse", three.angular_velocity.z, 1.0)
	var initial2: float = two.linear_velocity.x / PPM
	var initial3: float = three.linear_velocity.x
	var start_tick: int = Engine.get_physics_frames()
	two.constant_force = Vector2(4.0 * PPM, 0)
	three.constant_force = Vector3(4.0, 0, 0)
	await ticks(60)
	var duration: float = float(Engine.get_physics_frames() - start_tick) / 60.0
	check(absf(two.linear_velocity.x / PPM - initial2 - 2.0 * duration) < 0.075,
		"2d_force_over_mass", two.linear_velocity.x / PPM - initial2, 2.0 * duration)
	check(absf(three.linear_velocity.x - initial3 - 2.0 * duration) < 0.075,
		"3d_force_over_mass", three.linear_velocity.x - initial3, 2.0 * duration)
	two.constant_force = Vector2.ZERO
	three.constant_force = Vector3.ZERO
	two.mass = 4.0
	three.mass = 4.0
	await ticks(2)
	initial2 = two.linear_velocity.x / PPM
	initial3 = three.linear_velocity.x
	two.apply_central_impulse(Vector2(4.0 * PPM, 0))
	three.apply_central_impulse(Vector3(4.0, 0, 0))
	await ticks(2)
	check(absf(two.linear_velocity.x / PPM - initial2 - 1.0) < 0.01, "2d_mass_update_changes_acceleration")
	check(absf(three.linear_velocity.x - initial3 - 1.0) < 0.01, "3d_mass_update_changes_acceleration")
	two.queue_free()
	three.queue_free()
	await ticks(2)
	# Settled contacts and measured maximum penetration in metres.
	var floor2 := wall2(Vector2(0, 3), Vector2(10, 0.2), 2)
	var floor3 := wall3(Vector3(0, -3, 0), Vector3(10, 0.2, 10), 2)
	var resting2 := body2(Vector2.ZERO, 0.5, 2)
	var resting3 := body3(Vector3.ZERO, 0.5, 2)
	resting2.constant_force = Vector2(0, resting2.mass * 9.81 * PPM)
	resting3.constant_force = Vector3(0, -resting3.mass * 9.81, 0)
	await ticks(180)
	var penetration2: float = maxf(0.0, resting2.position.y / PPM + 0.5 - 2.9)
	var penetration3: float = maxf(0.0, -2.9 - (resting3.position.y - 0.5))
	check(penetration2 < 0.035, "2d_resting_penetration", penetration2, "<0.035 m")
	check(penetration3 < 0.035, "3d_resting_penetration", penetration3, "<0.035 m")
	check(resting2.get_contact_count() > 0, "2d_contact_reported")
	check(resting3.get_contact_count() > 0, "3d_contact_reported")
	check(absf(resting2.linear_velocity.y / PPM) < 0.1, "2d_resting_contact_stability")
	check(absf(resting3.linear_velocity.y) < 0.1, "3d_resting_contact_stability")
	# Requested 300 m/s stays below the stock normalized 400 m/s solver cap.
	# The historical 600 m/s request was capped; it did not witness 600 m/s impact.
	metrics["wall_ccd_requested_speed_m_s"] = 300.0
	metrics["normalized_solver_speed_cap_m_s"] = ProjectSettings.get_setting("physics/rapier/solver/normalized_max_linear_velocity", 400.0)
	var thin2 := wall2(Vector2(0, 30), Vector2(0.04, 4.0), 4)
	var thin3 := wall3(Vector3(0, 30, 0), Vector3(0.04, 4.0, 4.0), 4)
	var fast2 := body2(Vector2(-4, 30), 0.05, 4)
	var fast3 := body3(Vector3(-4, 30, 0), 0.05, 4)
	fast2.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	fast3.continuous_cd = true
	await ticks(2)
	fast2.linear_velocity = Vector2(300.0 * PPM, 0)
	fast3.linear_velocity = Vector3(300.0, 0, 0)
	await ticks(5)
	check(fast2.position.x / PPM <= 0.02, "2d_ccd_requested_300m_s_4cm_wall", fast2.position.x / PPM, "<=0.02m")
	check(fast3.position.x <= 0.02, "3d_ccd_requested_300m_s_4cm_wall", fast3.position.x, "<=0.02m")
	var ray2 := PhysicsRayQueryParameters2D.create(Vector2(-2, 30) * PPM, Vector2(2, 30) * PPM, 4)
	ray2.exclude = [fast2.get_rid()]
	var ray3 := PhysicsRayQueryParameters3D.create(Vector3(-2, 30, 0), Vector3(2, 30, 0), 4)
	ray3.exclude = [fast3.get_rid()]
	var hit2: Dictionary = fast2.get_world_2d().direct_space_state.intersect_ray(ray2)
	var hit3: Dictionary = fast3.get_world_3d().direct_space_state.intersect_ray(ray3)
	check(not hit2.is_empty() and hit2.get("collider") == thin2, "2d_runtime_query_identity_and_mask")
	check(not hit3.is_empty() and hit3.get("collider") == thin3, "3d_runtime_query_identity_and_mask")
	# Real pin constraints retain a two-metre lever arm under tangential impulse.
	var anchor2 := wall2(Vector2(20, 50), Vector2(0.2, 0.2), 8)
	var anchor3 := wall3(Vector3(20, 50, 0), Vector3.ONE * 0.2, 8)
	var pendulum2 := body2(Vector2(22, 50), 0.2, 8)
	var pendulum3 := body3(Vector3(22, 50, 0), 0.2, 8)
	var joint2 := PinJoint2D.new()
	joint2.position = anchor2.position
	root.add_child(joint2)
	joint2.node_a = anchor2.get_path()
	joint2.node_b = pendulum2.get_path()
	var joint3 := PinJoint3D.new()
	joint3.position = anchor3.position
	root.add_child(joint3)
	joint3.node_a = anchor3.get_path()
	joint3.node_b = pendulum3.get_path()
	await ticks(2)
	pendulum2.apply_central_impulse(Vector2(0, 2.0 * PPM))
	pendulum3.apply_central_impulse(Vector3(0, 2.0, 0))
	await ticks(120)
	var radius2: float = pendulum2.position.distance_to(anchor2.position) / PPM
	var radius3: float = pendulum3.position.distance_to(anchor3.position)
	check(absf(radius2 - 2.0) < 0.08, "2d_pin_constraint_radius", radius2, 2.0)
	check(absf(radius3 - 2.0) < 0.08, "3d_pin_constraint_radius", radius3, 2.0)
	for node in [floor2, floor3, resting2, resting3, thin2, thin3, fast2, fast3,
		anchor2, anchor3, pendulum2, pendulum3, joint2, joint3]:
		node.queue_free()
	await ticks(3)
	var nodes_before: int = root.get_child_count()
	for i in range(32):
		var temporary2 := body2(Vector2(100 + i, 100), 0.1, 16)
		var temporary3 := body3(Vector3(100 + i, 100, 0), 0.1, 16)
		temporary2.queue_free()
		temporary3.queue_free()
	await ticks(3)
	check(root.get_child_count() == nodes_before, "64_body_lifecycle_retires_nodes",
		root.get_child_count(), nodes_before)
	metrics["elapsed_ms"] = float(Time.get_ticks_usec() - began_usec) / 1000.0
	metrics["penetration_m"] = {"2d": penetration2, "3d": penetration3}
	metrics["pin_radius_m"] = {"2d": radius2, "3d": radius3}
	finish(identity)

func finish(identity: Dictionary) -> void:
	var result: Dictionary = {
		"suite": "engine", "checks": checks, "failures": failures,
		"backend_2d": identity["backend_2d"], "backend_3d": identity["backend_3d"],
		"metrics": metrics, "cases": rows,
	}
	var directory: String = ProjectSettings.globalize_path("res://artifacts/physical")
	if DirAccess.make_dir_recursive_absolute(directory) == OK:
		var file := FileAccess.open(directory.path_join("engine-result.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(result, "\t") + "\n")
		var notices := FileAccess.open(directory.path_join("godot-runtime-notices.json"), FileAccess.WRITE)
		if notices != null:
			notices.store_string(JSON.stringify({
				"engine": Engine.get_version_info(), "license": Engine.get_license_text(),
				"licenses": Engine.get_license_info(), "copyright": Engine.get_copyright_info()
			}, "\t") + "\n")
	print("ES_PHYSICAL_RESULT " + JSON.stringify(result))
	quit(0 if failures == 0 else 1)
