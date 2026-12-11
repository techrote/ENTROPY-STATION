extends RefCounted
## A rigid sector frame carries its origin velocity and angular velocity in world SI.
## Render transforms and camera scale never enter these equations.

const U = preload("res://core/physics_domains/physical_units.gd")

static func make(transform: Transform3D, linear_velocity: Vector3 = Vector3.ZERO,
		angular_velocity: Vector3 = Vector3.ZERO) -> Dictionary:
	return {"transform": transform, "linear_velocity": linear_velocity, "angular_velocity": angular_velocity}

static func error(frame: Dictionary) -> String:
	if not frame.get("transform") is Transform3D:
		return "invalid_frame_transform"
	if not frame.get("linear_velocity", Vector3.ZERO) is Vector3 or not frame.get("angular_velocity", Vector3.ZERO) is Vector3:
		return "invalid_frame_velocity"
	var t: Transform3D = frame["transform"]
	var v: Vector3 = frame.get("linear_velocity", Vector3.ZERO)
	var w: Vector3 = frame.get("angular_velocity", Vector3.ZERO)
	if not U.finite_vector(t.origin) or not U.finite_vector(v) or not U.finite_vector(w):
		return "nonfinite_frame"
	var b: Basis = t.basis
	if not U.finite_vector(b.x) or not U.finite_vector(b.y) or not U.finite_vector(b.z):
		return "nonfinite_frame"
	if absf(b.determinant() - 1.0) > 0.00001:
		return "scaled_or_reflected_frame"
	if absf(b.x.length_squared() - 1.0) > 0.00001 or absf(b.y.length_squared() - 1.0) > 0.00001 \
			or absf(b.z.length_squared() - 1.0) > 0.00001:
		return "scaled_or_sheared_frame"
	if absf(b.x.dot(b.y)) + absf(b.y.dot(b.z)) + absf(b.z.dot(b.x)) > 0.00001:
		return "nonorthogonal_frame"
	return ""

static func world_state(record: Dictionary, frame: Dictionary) -> Dictionary:
	var t: Transform3D = frame["transform"]
	var p: Vector3 = U.vector3(record["pose_m"]["position_xyz"])
	var q: Quaternion = U.quaternion(record["pose_m"]["quaternion_xyzw"])
	var relative_world: Vector3 = t.basis * p
	var frame_v: Vector3 = frame["linear_velocity"]
	var frame_w: Vector3 = frame["angular_velocity"]
	return {
		"position_m": t.origin + relative_world,
		"orientation": (t.basis.get_rotation_quaternion() * q).normalized(),
		"velocity_m_s": t.basis * U.vector3(record["linear_velocity_m_s"]) + frame_v + frame_w.cross(relative_world),
		"angular_velocity_rad_s": t.basis * U.vector3(record["angular_velocity_rad_s"]) + frame_w,
	}

static func convert(record: Dictionary, source: Dictionary, destination: Dictionary,
		destination_sector: String) -> Dictionary:
	var world: Dictionary = world_state(record, source)
	var t: Transform3D = destination["transform"]
	var inverse_rotation: Basis = t.basis.transposed()
	var p: Vector3 = inverse_rotation * (Vector3(world["position_m"]) - t.origin)
	var q: Quaternion = (t.basis.get_rotation_quaternion().inverse() * Quaternion(world["orientation"])).normalized()
	var v: Vector3 = inverse_rotation * (Vector3(world["velocity_m_s"]) - Vector3(destination["linear_velocity"])
		- Vector3(destination["angular_velocity"]).cross(t.basis * p))
	var w: Vector3 = inverse_rotation * (Vector3(world["angular_velocity_rad_s"]) - Vector3(destination["angular_velocity"]))
	var converted: Dictionary = record.duplicate(true)
	converted["sector_id"] = destination_sector
	converted["pose_m"] = {"position_xyz": U.array3(p), "quaternion_xyzw": U.array4(q)}
	converted["linear_velocity_m_s"] = U.array3(v)
	converted["angular_velocity_rad_s"] = U.array3(w)
	return converted

static func serializable(frame: Dictionary) -> Dictionary:
	var t: Transform3D = frame["transform"]
	return {
		"origin_m": U.array3(t.origin),
		"quaternion_xyzw": U.array4(t.basis.get_rotation_quaternion()),
		"origin_velocity_m_s": U.array3(frame["linear_velocity"]),
		"angular_velocity_rad_s": U.array3(frame["angular_velocity"]),
		"metres_per_unit": 1.0,
	}

static func inertia_in_frame(record: Dictionary) -> Basis:
	var physical: Dictionary = record["state"].get("physical_inertia", {})
	var diagonal: Vector3 = U.vector3(physical.get("diagonal_kg_m2", [0.0, 0.0, 0.0]))
	var rotation := Basis(U.quaternion(record["pose_m"]["quaternion_xyzw"]))
	return rotation * Basis.from_scale(diagonal) * rotation.transposed()

static func inertial_acceleration(position_local: Vector3, velocity_local: Vector3,
		frame: Dictionary, origin_acceleration_world: Vector3 = Vector3.ZERO,
		angular_acceleration_world: Vector3 = Vector3.ZERO) -> Vector3:
	# Explicit adapter helper; registering a frame does not invent these forces.
	# Fictitious acceleration = -a0 -2 Omega cross v -Omega cross(Omega cross r)
	#                          -alpha cross r, transformed back to local axes.
	var transform: Transform3D = frame["transform"]
	var radius_world: Vector3 = transform.basis * position_local
	var velocity_world_relative: Vector3 = transform.basis * velocity_local
	var omega: Vector3 = frame["angular_velocity"]
	return transform.basis.transposed() * (-origin_acceleration_world
		- 2.0 * omega.cross(velocity_world_relative)
		- omega.cross(omega.cross(radius_world))
		- angular_acceleration_world.cross(radius_world))
