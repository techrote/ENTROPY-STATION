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
var near_clearance_m: float = 0.02
var approach_angle_rad: float = 0.0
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


func approach_axis() -> Vector3:
	return Vector3(cos(approach_angle_rad), sin(approach_angle_rad), 0.0)

func segment_distance(a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3) -> float:
	var u: Vector3 = a1 - a0
	var v: Vector3 = b1 - b0
	var w: Vector3 = a0 - b0
	var aa: float = u.dot(u)
	var bb: float = u.dot(v)
	var cc: float = v.dot(v)
	var dd: float = u.dot(w)
	var ee: float = v.dot(w)
	var s: float = 0.0
	var t: float = 0.0
	if aa <= 1e-12 and cc <= 1e-12:
		return w.length()
	if aa <= 1e-12:
		t = clampf(ee / cc, 0.0, 1.0)
	elif cc <= 1e-12:
		s = clampf(-dd / aa, 0.0, 1.0)
	else:
		var denominator: float = aa * cc - bb * bb
		if denominator > 1e-12:
			s = clampf((bb * ee - cc * dd) / denominator, 0.0, 1.0)
		t = (bb * s + ee) / cc
		if t < 0.0:
			t = 0.0
			s = clampf(-dd / aa, 0.0, 1.0)
		elif t > 1.0:
			t = 1.0
			s = clampf((bb - dd) / aa, 0.0, 1.0)
	return (w + s * u - t * v).length()

func sampled_shape_overlap(a: Dictionary, b: Dictionary, dimension: String) -> float:
	var pa: Vector3 = vector3(a["position_m"])
	var pb: Vector3 = vector3(b["position_m"])
	var ra := Basis(quaternion(a["orientation"]))
	var rb := Basis(quaternion(b["orientation"]))
	if geometry == "round":
		return maxf(0.0, 2.0 * radius_m - pa.distance_to(pb))
	if geometry == "capsule":
		var half_segment: float = maxf(0.0, 0.5 * height_m - radius_m)
		return maxf(0.0, 2.0 * radius_m - segment_distance(
			pa - ra.y * half_segment, pa + ra.y * half_segment,
			pb - rb.y * half_segment, pb + rb.y * half_segment))
	var axes_a: Array[Vector3] = [ra.x, ra.y]
	var axes_b: Array[Vector3] = [rb.x, rb.y]
	var half_size := Vector3(radius_m, 0.5 * height_m, 0.0)
	if dimension == "3d":
		axes_a.append(ra.z)
		axes_b.append(rb.z)
		half_size.z = 0.5 * depth_m
	var axes: Array[Vector3] = []
	axes.append_array(axes_a)
	axes.append_array(axes_b)
	if dimension == "3d":
		for axis_a in axes_a:
			for axis_b in axes_b:
				axes.append(axis_a.cross(axis_b))
	var overlap: float = INF
	for candidate in axes:
		if candidate.length_squared() <= 1e-12:
			continue
		var axis: Vector3 = candidate.normalized()
		var extent_a: float = absf(axis.dot(ra.x)) * half_size.x + absf(axis.dot(ra.y)) * half_size.y + absf(axis.dot(ra.z)) * half_size.z
		var extent_b: float = absf(axis.dot(rb.x)) * half_size.x + absf(axis.dot(rb.y)) * half_size.y + absf(axis.dot(rb.z)) * half_size.z
		var interval: float = extent_a + extent_b - absf(axis.dot(pa - pb))
		if interval <= 0.0:
			return 0.0
		overlap = minf(overlap, interval)
	return maxf(0.0, overlap)

func inscribed_radius(dimension: String) -> float:
	if geometry != "box":
		return radius_m
	var value: float = minf(radius_m, 0.5 * height_m)
	return minf(value, 0.5 * depth_m) if dimension == "3d" else value


func verify_overlap_measurement() -> void:
	var zero: Dictionary = {"position_m": [0.0, 0.0, 0.0], "orientation": [0.0, 0.0, 0.0, 1.0]}
	for dimension in ["2d", "3d"]:
		var separation: Dictionary = {"position_m": [2.0 * radius_m + 0.1, 0.0, 0.0], "orientation": [0.0, 0.0, 0.0, 1.0]}
		check(sampled_shape_overlap(zero, separation, dimension) == 0.0, dimension + "_overlap_metric_separated_control")
		var expected: float = 2.0 * inscribed_radius(dimension)
		check(absf(sampled_shape_overlap(zero, zero, dimension) - expected) < 0.00001, dimension + "_overlap_metric_coincident_control")
		if geometry == "box":
			var depth: float = 0.001 * minf(radius_m, minf(height_m, depth_m))
			var q := Quaternion(Vector3(0, 0, 1), PI * 0.5)
			var rotated: Dictionary = {"position_m": [radius_m + height_m * 0.5 - depth, 0.0, 0.0], "orientation": [q.x, q.y, q.z, q.w]}
			check(absf(sampled_shape_overlap(zero, rotated, dimension) - depth) < 0.00001, dimension + "_overlap_metric_rotated_box_control")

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
	var peak_overlap: float = 0.0
	var overlaps: Array[float] = []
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
		crossed = crossed or (pa - pb).dot(approach_axis()) > 0.000001
		var overlap: float = sampled_shape_overlap(a, b, dimension)
		peak_overlap = maxf(peak_overlap, overlap)
		overlaps.append(overlap)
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
	var initial_angular: Vector3 = mass_kg * (initial_a.cross(approach_axis() * speed) + initial_b.cross(-approach_axis() * speed))
	var angular: Vector3 = mass_kg * (vector3(last_a["position_m"]).cross(va) + vector3(last_b["position_m"]).cross(vb)) + spin_a + spin_b
	measurements.append({
		"case": label, "dimension": dimension, "speed_each_body_m_s": speed,
		"relative_speed_m_s": 2.0 * speed, "radius_m": radius_m, "mass_kg_each_body": mass_kg,
		"geometry": geometry, "ccd_mode": ccd_mode, "size_m": [2.0 * radius_m, height_m, depth_m],
		"penetration_semantics": "exact_round_shape" if geometry == "round" else ("capsule_segment_distance" if geometry == "capsule" else "oriented_box_separating_axis_depth"),
		"swept_penetration_semantics": "relative_center_chord_round_shape" if geometry == "round" else "inscribed_sphere_relative_center_chord_lower_bound",
		"near_clearance_m": near_clearance_m, "approach_axis": array3(approach_axis()),
		"minimum_sampled_separation_m": minimum_separation, "minimum_swept_chord_separation_m": minimum_swept,
		"peak_sampled_penetration_m": peak_overlap, "sampled_shape_overlap_m": overlaps,
		"swept_chord_penetration_m": maxf(0.0, 2.0 * inscribed_radius(dimension) - minimum_swept),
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
		check(crossed and minimum_swept >= lateral_extent_m + near_clearance_m - 0.00001, label + "_swept_near_miss_clearance", minimum_swept)
		# Predictive proximity reports alone are not impact impulses.
		check((va - approach_axis() * speed).length() < 0.001 and (vb + approach_axis() * speed).length() < 0.001,
			label + "_no_false_impulse", {"velocity_a": array3(va), "velocity_b": array3(vb)})
		check(absf(kinetic - initial_energy) <= initial_energy * 0.001 + 0.0001, label + "_near_miss_energy_unchanged")
		var duration: float = float(int(last_a["tick"]) - int(samples_a[0]["tick"])) / float(Engine.physics_ticks_per_second)
		var expected_delta: Vector3 = approach_axis() * speed * duration
		var travel_error_a: float = (vector3(last_a["position_m"]) - vector3(samples_a[0]["position_m"]) - expected_delta).length()
		var travel_error_b: float = (vector3(last_b["position_m"]) - vector3(samples_b[0]["position_m"]) + expected_delta).length()
		check(maxf(travel_error_a, travel_error_b) <= maxf(0.0001, speed * duration * 0.00001),
			label + "_near_miss_no_motion_clamp", maxf(travel_error_a, travel_error_b))
	else:
		check(not crossed, label + "_opposing_bodies_do_not_cross")
		check(peak_overlap <= PENETRATION_LIMIT_M, label + "_sampled_penetration_bound",
			peak_overlap, PENETRATION_LIMIT_M)
		check(2.0 * inscribed_radius(dimension) - minimum_swept <= PENETRATION_LIMIT_M, label + "_swept_path_penetration_bound",
			2.0 * inscribed_radius(dimension) - minimum_swept, PENETRATION_LIMIT_M)
		check(contact_samples > 0 or not events_a.is_empty() or not events_b.is_empty(), label + "_actual_contact_witness")
		check(kinetic <= initial_energy * 0.1 + 0.0001, label + "_inelastic_response_measured", kinetic)

func scenario(speed: float, near_miss: bool, collisions: bool = true) -> void:
	# Geometry is held fixed across rate experiments, avoiding a hidden phase rescale.
	var distance: float = maxf(2.0 * radius_m + 0.1, 2.0 * speed / 60.0 * 0.45)
	var lateral: float = lateral_extent_m + near_clearance_m if near_miss else 0.0
	var forward: Vector3 = approach_axis()
	var side := Vector3(-forward.y, forward.x, 0)
	var start_a: Vector3 = -distance * 0.5 * forward + lateral * 0.5 * side
	var start_b: Vector3 = distance * 0.5 * forward - lateral * 0.5 * side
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
	a2.linear_velocity = Vector2(forward.x, -forward.y) * speed * PPM
	b2.linear_velocity = -Vector2(forward.x, -forward.y) * speed * PPM
	a3.linear_velocity = forward * speed
	b3.linear_velocity = -forward * speed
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
	if OS.has_environment("ES_CCD_NEAR_CLEARANCE_M"):
		near_clearance_m = float(OS.get_environment("ES_CCD_NEAR_CLEARANCE_M"))
	if OS.has_environment("ES_CCD_APPROACH_ANGLE_RAD"):
		approach_angle_rad = float(OS.get_environment("ES_CCD_APPROACH_ANGLE_RAD"))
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
	check(geometry in ["round", "capsule", "box"] and is_finite(height_m) and is_finite(depth_m) and height_m > 0.0 and depth_m > 0.0 and (geometry != "capsule" or height_m >= 2.0 * radius_m), "valid_aligned_test_geometry")
	check(soft_ccd_m >= 0.0 and is_finite(soft_ccd_m), "finite_nonnegative_soft_prediction")
	check(near_clearance_m > 0.0 and is_finite(near_clearance_m), "positive_finite_near_miss_clearance")
	check(is_finite(approach_angle_rad) and (geometry == "round" or approach_angle_rad == 0.0), "known_approach_geometry")
	check(not requested_speeds.is_empty(), "at_least_one_requested_speed")
	var speed_cap: float = float(ProjectSettings.get_setting("physics/rapier/solver/normalized_max_linear_velocity", 400.0))
	for speed in requested_speeds:
		check(speed > 0.0 and is_finite(speed) and speed <= speed_cap, "requested_speed_within_explicit_solver_cap", speed, speed_cap)
	check(identity["rapier_pair_active"], "actual_both_rapier_backends")
	if identity["rapier_pair_active"] and failures == 0:
		verify_overlap_measurement()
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
			"physics_hz": Engine.physics_ticks_per_second,
			"contact_natural_frequency": ProjectSettings.get_setting("physics/rapier/solver/contact_natural_frequency", 30.0),
			"contact_damping_ratio": ProjectSettings.get_setting("physics/rapier/solver/contact_damping_ratio", 10.0),
			"normalized_allowed_linear_error": ProjectSettings.get_setting("physics/rapier/solver/normalized_allowed_linear_error", 0.005),
			"near_clearance_m": near_clearance_m, "approach_angle_rad": approach_angle_rad,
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
