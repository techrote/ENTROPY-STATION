extends SceneTree
## Reconstructed from the observed local CCD fixture after executor loss.
## Requires a fresh exact-source run; archived measurements name their own source.
## No position repair, artificial impact, or repeated velocity command is applied.

const BACKEND = preload("res://core/physics_domains/backend_identity.gd")
const PPM: float = 64.0
const PENETRATION_LIMIT_M: float = 0.005

class Witness2D:
	extends RigidBody2D
	var observing: bool = false
	var samples: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	func _init() -> void:
		body_entered.connect(_entered)
		body_exited.connect(_exited)
	func _entered(other: Node) -> void:
		events.append({"tick": Engine.get_physics_frames(), "type": "entered", "other": String(other.name)})
	func _exited(other: Node) -> void:
		events.append({"tick": Engine.get_physics_frames(), "type": "exited", "other": String(other.name)})
	func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
		if observing and samples.size() < 2048:
			var p: Vector2 = state.transform.origin / 64.0
			var v: Vector2 = state.linear_velocity / 64.0
			var impulse := Vector2.ZERO
			for i in range(state.get_contact_count()):
				impulse += state.get_contact_impulse(i) / 64.0
			var q := Quaternion(Vector3(0, 0, 1), -state.transform.get_rotation())
			samples.append({"tick": Engine.get_physics_frames(), "position_m": [p.x, -p.y, 0.0],
				"velocity_m_s": [v.x, -v.y, 0.0], "spin_rad_s": [0.0, 0.0, -state.angular_velocity],
				"orientation": [q.x, q.y, q.z, q.w], "contact_impulse_ns": [impulse.x, -impulse.y, 0.0],
				"contacts": state.get_contact_count(),
				"ccd_active": bool(PhysicsServer2D.call("body_is_ccd_active", get_rid())),
				"physics_process_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0})

class Witness3D:
	extends RigidBody3D
	var observing: bool = false
	var samples: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	func _init() -> void:
		body_entered.connect(_entered)
		body_exited.connect(_exited)
	func _entered(other: Node) -> void:
		events.append({"tick": Engine.get_physics_frames(), "type": "entered", "other": String(other.name)})
	func _exited(other: Node) -> void:
		events.append({"tick": Engine.get_physics_frames(), "type": "exited", "other": String(other.name)})
	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		if observing and samples.size() < 2048:
			var p: Vector3 = state.transform.origin
			var v: Vector3 = state.linear_velocity
			var w: Vector3 = state.angular_velocity
			var impulse := Vector3.ZERO
			for i in range(state.get_contact_count()):
				impulse += state.get_contact_impulse(i)
			var q: Quaternion = state.transform.basis.get_rotation_quaternion()
			samples.append({"tick": Engine.get_physics_frames(), "position_m": [p.x, p.y, p.z],
				"velocity_m_s": [v.x, v.y, v.z], "spin_rad_s": [w.x, w.y, w.z],
				"orientation": [q.x, q.y, q.z, q.w], "contact_impulse_ns": [impulse.x, impulse.y, impulse.z],
				"contacts": state.get_contact_count(),
				"ccd_active": bool(PhysicsServer3D.call("body_is_ccd_active", get_rid())),
				"physics_process_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0})

var radius_m: float = 0.1
var mass_kg: float = 1.0
var observe_seconds: float = 0.25
var soft_ccd_m: float = 0.0
var geometry: String = "round"
var ccd_mode: String = "both"
var height_m: float = 0.2
var depth_m: float = 0.2
var lateral_extent_m: float = 0.2
var requested_speeds: Array[float] = [3.0, 30.0, 60.0, 180.0, 300.0]
var checks: int = 0
var failures: int = 0
var rows: Array[Dictionary] = []
var measurements: Array[Dictionary] = []

static func vector3(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))

static func array3(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

static func quaternion(value: Array) -> Quaternion:
	return Quaternion(float(value[0]), float(value[1]), float(value[2]), float(value[3]))

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String, measured: Variant = null, expected: Variant = null) -> void:
	checks += 1
	rows.append({"case": label, "pass": ok, "measured": measured, "expected": expected})
	if not ok:
		failures += 1
		push_error("ES moving CCD: " + label + " measured=" + str(measured))

func ticks(count: int) -> void:
	for _i in range(count):
		await physics_frame
	await process_frame

func inertia_diagonal(dimension: String) -> Vector3:
	if geometry == "capsule":
		var transverse: float = mass_kg * (height_m * height_m + 3.0 * radius_m * radius_m) / 12.0
		var result := Vector3(transverse, mass_kg * 0.5 * radius_m * radius_m, transverse)
		if dimension == "2d":
			result.z = mass_kg * (height_m * height_m + 4.0 * radius_m * radius_m) / 12.0
		return result
	if geometry == "box":
		return mass_kg * Vector3(height_m * height_m + depth_m * depth_m,
			4.0 * radius_m * radius_m + depth_m * depth_m,
			4.0 * radius_m * radius_m + height_m * height_m) / 12.0
	return Vector3.ONE * mass_kg * (0.5 if dimension == "2d" else 0.4) * radius_m * radius_m

func create2(name_label: String, pos: Vector3, collisions: bool) -> Witness2D:
	var body := Witness2D.new()
	body.name = name_label
	body.position = Vector2(pos.x, -pos.y) * PPM
	body.mass = mass_kg
	body.inertia = inertia_diagonal("2d").z * PPM * PPM
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.can_sleep = false
	body.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	body.contact_monitor = true
	body.max_contacts_reported = 8
	body.collision_layer = 1
	body.collision_mask = 1 if collisions else 0
	var material := PhysicsMaterial.new()
	material.friction = 0.0
	material.bounce = 0.0
	body.physics_material_override = material
	var node := CollisionShape2D.new()
	if geometry == "capsule":
		var shape := CapsuleShape2D.new()
		shape.radius = radius_m * PPM
		shape.height = height_m * PPM
		node.shape = shape
	elif geometry == "box":
		var shape := RectangleShape2D.new()
		shape.size = Vector2(2.0 * radius_m, height_m) * PPM
		node.shape = shape
	else:
		var shape := CircleShape2D.new()
		shape.radius = radius_m * PPM
		node.shape = shape
	body.add_child(node)
	root.add_child(body)
	return body

func create3(name_label: String, pos: Vector3, collisions: bool) -> Witness3D:
	var body := Witness3D.new()
	body.name = name_label
	body.position = pos
	body.mass = mass_kg
	body.inertia = inertia_diagonal("3d")
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.can_sleep = false
	body.continuous_cd = true
	body.contact_monitor = true
	body.max_contacts_reported = 8
	body.collision_layer = 1
	body.collision_mask = 1 if collisions else 0
	var material := PhysicsMaterial.new()
	material.friction = 0.0
	material.bounce = 0.0
	body.physics_material_override = material
	var node := CollisionShape3D.new()
	if geometry == "capsule":
		var shape := CapsuleShape3D.new()
		shape.radius = radius_m
		shape.height = height_m
		node.shape = shape
	elif geometry == "box":
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.0 * radius_m, height_m, depth_m)
		node.shape = shape
	else:
		var shape := SphereShape3D.new()
		shape.radius = radius_m
		node.shape = shape
	body.add_child(node)
	root.add_child(body)
	return body

func analyze(dimension: String, samples_a: Array[Dictionary], samples_b: Array[Dictionary],
		events_a: Array[Dictionary], events_b: Array[Dictionary], speed: float, near_miss: bool,
		collisions: bool, initial_a: Vector3, initial_b: Vector3) -> void:
	var kind: String = "near_miss" if near_miss else ("head_on" if collisions else "noncolliding_control")
	var label: String = dimension + "_" + kind + "_" + str(speed)
	var count: int = mini(samples_a.size(), samples_b.size())
	check(count >= 8, label + "_observed_real_fixed_steps", count, ">=8")
	if count < 2:
		return
	var minimum_separation: float = INF
	var minimum_swept: float = INF
	var crossed: bool = false
	var contact_samples: int = 0
	var ccd_active_samples: int = 0
	var synchronized: bool = true
	var finite: bool = true
	var previous: Vector3 = initial_a - initial_b
	for i in range(count):
		var a: Dictionary = samples_a[i]
		var b: Dictionary = samples_b[i]
		synchronized = synchronized and a["tick"] == b["tick"]
		var pa: Vector3 = vector3(a["position_m"])
		var pb: Vector3 = vector3(b["position_m"])
		var av: Vector3 = vector3(a["velocity_m_s"])
		var bv: Vector3 = vector3(b["velocity_m_s"])
		finite = finite and pa.is_finite() and pb.is_finite() and av.is_finite() and bv.is_finite()
		var relative: Vector3 = pa - pb
		minimum_separation = minf(minimum_separation, relative.length())
		var delta: Vector3 = relative - previous
		var t: float = clampf(-previous.dot(delta) / delta.length_squared(), 0.0, 1.0) if delta.length_squared() > 0.00000001 else 0.0
		minimum_swept = minf(minimum_swept, (previous + delta * t).length())
		crossed = crossed or pa.x > pb.x + 0.000001
		contact_samples += int(a["contacts"]) + int(b["contacts"])
		ccd_active_samples += int(a["ccd_active"]) + int(b["ccd_active"])
		previous = relative
	var last_a: Dictionary = samples_a[count - 1]
	var last_b: Dictionary = samples_b[count - 1]
	var va: Vector3 = vector3(last_a["velocity_m_s"])
	var vb: Vector3 = vector3(last_b["velocity_m_s"])
	var wa: Vector3 = vector3(last_a["spin_rad_s"])
	var wb: Vector3 = vector3(last_b["spin_rad_s"])
	var diagonal: Vector3 = inertia_diagonal(dimension)
	var rotation_a := Basis(quaternion(last_a["orientation"]))
	var rotation_b := Basis(quaternion(last_b["orientation"]))
	var spin_a: Vector3 = rotation_a * (diagonal * (rotation_a.transposed() * wa))
	var spin_b: Vector3 = rotation_b * (diagonal * (rotation_b.transposed() * wb))
	var momentum: Vector3 = mass_kg * (va + vb)
	var kinetic: float = 0.5 * mass_kg * (va.length_squared() + vb.length_squared()) + 0.5 * (wa.dot(spin_a) + wb.dot(spin_b))
	var initial_energy: float = mass_kg * speed * speed
	var initial_angular: Vector3 = mass_kg * (initial_a.cross(Vector3(speed, 0, 0)) + initial_b.cross(Vector3(-speed, 0, 0)))
	var angular: Vector3 = mass_kg * (vector3(last_a["position_m"]).cross(va) + vector3(last_b["position_m"]).cross(vb)) + spin_a + spin_b
	measurements.append({
		"case": label, "dimension": dimension, "speed_each_body_m_s": speed,
		"relative_speed_m_s": 2.0 * speed, "radius_m": radius_m, "mass_kg_each_body": mass_kg,
		"geometry": geometry, "ccd_mode": ccd_mode, "size_m": [2.0 * radius_m, height_m, depth_m],
		"penetration_semantics": "exact_round_shape" if geometry == "round" else "inscribed_sphere_overlap_lower_bound",
		"minimum_sampled_separation_m": minimum_separation, "minimum_swept_chord_separation_m": minimum_swept,
		"peak_sampled_penetration_m": maxf(0.0, 2.0 * radius_m - minimum_separation),
		"swept_chord_penetration_m": maxf(0.0, 2.0 * radius_m - minimum_swept),
		"order_crossed": crossed, "contact_sample_count": contact_samples, "ccd_active_sample_count": ccd_active_samples,
		"fixed_steps_observed": count, "physics_hz": Engine.physics_ticks_per_second, "soft_ccd_m": soft_ccd_m,
		"linear_momentum_kg_m_s": array3(momentum), "initial_energy_j": initial_energy, "final_energy_j": kinetic,
		"angular_momentum_error_kg_m2_s": array3(angular - initial_angular),
		"final_spin_a_rad_s": array3(wa), "final_spin_b_rad_s": array3(wb),
		"events_a": events_a, "events_b": events_b, "trajectory_a": samples_a, "trajectory_b": samples_b})
	check(synchronized and finite, label + "_finite_synchronized_server_samples")
	check(momentum.length() < maxf(0.001, mass_kg * speed * 0.0001), label + "_linear_momentum", momentum.length())
	check((angular - initial_angular).length() < maxf(0.001, initial_angular.length() * 0.001), label + "_angular_momentum", (angular - initial_angular).length())
	check(kinetic <= initial_energy * 1.01 + 0.0001, label + "_no_energy_creation", kinetic, initial_energy)
	if not collisions:
		check(crossed and minimum_swept < radius_m * 0.1, label + "_crossing_detector_negative_control",
			{"crossed": crossed, "swept_distance": minimum_swept})
		check(contact_samples == 0 and events_a.is_empty() and events_b.is_empty(), label + "_collision_mask_control")
	elif near_miss:
		check(crossed and minimum_swept >= lateral_extent_m + 0.015, label + "_swept_near_miss_clearance", minimum_swept)
		# Predictive proximity reports alone are not impact impulses.
		check((va - Vector3(speed, 0, 0)).length() < 0.001 and (vb + Vector3(speed, 0, 0)).length() < 0.001,
			label + "_no_false_impulse", {"velocity_a": array3(va), "velocity_b": array3(vb)})
		check(absf(kinetic - initial_energy) <= initial_energy * 0.001 + 0.0001, label + "_near_miss_energy_unchanged")
	else:
		check(not crossed, label + "_opposing_bodies_do_not_cross")
		check(2.0 * radius_m - minimum_separation <= PENETRATION_LIMIT_M, label + "_sampled_penetration_bound",
			2.0 * radius_m - minimum_separation, PENETRATION_LIMIT_M)
		check(2.0 * radius_m - minimum_swept <= PENETRATION_LIMIT_M, label + "_swept_path_penetration_bound",
			2.0 * radius_m - minimum_swept, PENETRATION_LIMIT_M)
		check(contact_samples > 0 or not events_a.is_empty() or not events_b.is_empty(), label + "_actual_contact_witness")
		check(kinetic <= initial_energy * 0.1 + 0.0001, label + "_inelastic_response_measured", kinetic)

func scenario(speed: float, near_miss: bool, collisions: bool = true) -> void:
	# Geometry is held fixed across rate experiments, avoiding a hidden phase rescale.
	var distance: float = maxf(2.0 * radius_m + 0.1, 2.0 * speed / 60.0 * 0.45)
	var lateral: float = lateral_extent_m + 0.02 if near_miss else 0.0
	var start_a := Vector3(-distance * 0.5, lateral * 0.5, 0)
	var start_b := Vector3(distance * 0.5, -lateral * 0.5, 0)
	var a2 := create2("CircleA", start_a, collisions)
	var b2 := create2("CircleB", start_b, collisions)
	var a3 := create3("SphereA", start_a, collisions)
	var b3 := create3("SphereB", start_b, collisions)
	if ccd_mode in ["a_only", "off"]:
		b2.continuous_cd = RigidBody2D.CCD_MODE_DISABLED
		b3.continuous_cd = false
	if ccd_mode == "off":
		a2.continuous_cd = RigidBody2D.CCD_MODE_DISABLED
		a3.continuous_cd = false
	await ticks(2)
	if soft_ccd_m > 0.0:
		for body in [a2, b2]:
			PhysicsServer2D.call("body_set_extra_param", body.get_rid(), 2, soft_ccd_m * PPM)
			check(absf(float(PhysicsServer2D.call("body_get_extra_param", body.get_rid(), 2)) / PPM - soft_ccd_m) < 0.0001, "2d_soft_ccd_parameter_readback")
		for body in [a3, b3]:
			PhysicsServer3D.call("body_set_extra_param", body.get_rid(), 2, soft_ccd_m)
			check(absf(float(PhysicsServer3D.call("body_get_extra_param", body.get_rid(), 2)) - soft_ccd_m) < 0.0001, "3d_soft_ccd_parameter_readback")
	a2.linear_velocity = Vector2(speed * PPM, 0)
	b2.linear_velocity = Vector2(-speed * PPM, 0)
	a3.linear_velocity = Vector3(speed, 0, 0)
	b3.linear_velocity = Vector3(-speed, 0, 0)
	for body in [a2, b2, a3, b3]:
		body.observing = true
	var seconds: float = maxf(observe_seconds, (distance + 2.0 * radius_m) / (2.0 * speed) + 0.05)
	await ticks(ceili(seconds * float(Engine.physics_ticks_per_second)))
	analyze("2d", a2.samples, b2.samples, a2.events, b2.events, speed, near_miss, collisions, start_a, start_b)
	analyze("3d", a3.samples, b3.samples, a3.events, b3.events, speed, near_miss, collisions, start_a, start_b)
	for body in [a2, b2, a3, b3]:
		body.observing = false
		body.queue_free()
	await ticks(2)

func _run() -> void:
	var identity: Dictionary = BACKEND.inspect()
	if OS.has_environment("ES_CCD_MASS_KG"):
		mass_kg = float(OS.get_environment("ES_CCD_MASS_KG"))
	if OS.has_environment("ES_CCD_OBSERVE_S"):
		observe_seconds = float(OS.get_environment("ES_CCD_OBSERVE_S"))
	if OS.has_environment("ES_CCD_RADIUS_M"):
		radius_m = float(OS.get_environment("ES_CCD_RADIUS_M"))
	if OS.has_environment("ES_CCD_MODE"):
		ccd_mode = OS.get_environment("ES_CCD_MODE")
	if OS.has_environment("ES_CCD_GEOMETRY"):
		geometry = OS.get_environment("ES_CCD_GEOMETRY")
	height_m = float(OS.get_environment("ES_CCD_HEIGHT_M")) if OS.has_environment("ES_CCD_HEIGHT_M") else 2.0 * radius_m
	depth_m = float(OS.get_environment("ES_CCD_DEPTH_M")) if OS.has_environment("ES_CCD_DEPTH_M") else 2.0 * radius_m
	lateral_extent_m = 2.0 * radius_m if geometry == "round" else height_m
	if OS.has_environment("ES_CCD_SOFT_M"):
		soft_ccd_m = float(OS.get_environment("ES_CCD_SOFT_M"))
	if OS.has_environment("ES_CCD_SPEEDS"):
		requested_speeds.clear()
		for value in OS.get_environment("ES_CCD_SPEEDS").split(",", false):
			requested_speeds.append(float(value))
	check(mass_kg > 0.0 and is_finite(mass_kg), "finite_positive_mass")
	check(observe_seconds >= 0.25 and is_finite(observe_seconds), "bounded_minimum_observation_duration")
	check(radius_m > 0.0 and is_finite(radius_m), "finite_positive_test_radius")
	check(ccd_mode in ["both", "a_only", "off"], "known_ccd_flag_combination")
	check(geometry in ["round", "capsule", "box"] and is_finite(height_m) and is_finite(depth_m) and height_m >= 2.0 * radius_m and depth_m >= 2.0 * radius_m, "valid_aligned_test_geometry")
	check(soft_ccd_m >= 0.0 and is_finite(soft_ccd_m), "finite_nonnegative_soft_prediction")
	check(not requested_speeds.is_empty(), "at_least_one_requested_speed")
	var speed_cap: float = float(ProjectSettings.get_setting("physics/rapier/solver/normalized_max_linear_velocity", 400.0))
	for speed in requested_speeds:
		check(speed > 0.0 and is_finite(speed) and speed <= speed_cap, "requested_speed_within_explicit_solver_cap", speed, speed_cap)
	check(identity["rapier_pair_active"], "actual_both_rapier_backends")
	if identity["rapier_pair_active"] and failures == 0:
		for speed in requested_speeds:
			await scenario(speed, false)
			await scenario(speed, true)
		await scenario(requested_speeds.back(), false, false)
	var result: Dictionary = {
		"suite": "engine_collision_adverse", "capability": "dynamic_opposing_body_ccd",
		"disposition": "HOLD" if failures > 0 else "FIXTURE_PASS_ONLY", "checks": checks, "failures": failures,
		"backend_2d": identity["backend_2d"], "backend_3d": identity["backend_3d"], "cases": rows,
		"metrics": {"scenarios": measurements.size(), "penetration_limit_m": PENETRATION_LIMIT_M,
			"evidence_kind": "actual_rapier_dynamic_contact_not_position_clamping", "identity": identity,
			"radius_m": radius_m, "mass_kg_each_body": mass_kg, "observe_seconds_minimum": observe_seconds,
			"soft_ccd_m": soft_ccd_m, "ccd_mode": ccd_mode, "requested_speeds_m_s": requested_speeds,
			"normalized_max_linear_velocity": speed_cap,
			"max_ccd_substeps": ProjectSettings.get_setting("physics/rapier/solver/max_ccd_substeps", 2),
			"normalized_prediction_distance": ProjectSettings.get_setting("physics/rapier/solver/normalized_prediction_distance", 0.002),
			"limits": "Equal counterparts, simple geometry, no admission of mixed-mass compound/rotating/concave CCD."}}
	var directory: String = ProjectSettings.globalize_path("res://artifacts/physical")
	if DirAccess.make_dir_recursive_absolute(directory) == OK:
		var file := FileAccess.open(directory.path_join("engine-collision-adverse-result.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(result, "\t") + "\n")
		var trajectories := FileAccess.open(directory.path_join("engine-collision-adverse-trajectories.json"), FileAccess.WRITE)
		if trajectories != null:
			trajectories.store_string(JSON.stringify({"identity": identity, "scenarios": measurements}, "\t") + "\n")
	print("ES_PHYSICAL_RESULT " + JSON.stringify(result))
	quit(0 if failures == 0 else 1)
