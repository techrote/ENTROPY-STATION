extends RefCounted
## Canonical metre/right-handed data at every boundary. No projection hides momentum.

const PIXELS_PER_METRE: float = 64.0
const PLANAR_EPSILON: float = 0.000001
const MAX_PERSISTED_INTEGER: int = 9007199254740991

static func to_canvas(v: Vector3) -> Vector2:
	return Vector2(v.x, -v.y) * PIXELS_PER_METRE

static func from_canvas(v: Vector2) -> Vector3:
	return Vector3(v.x, -v.y, 0.0) / PIXELS_PER_METRE

static func array3(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

static func array4(q: Quaternion) -> Array:
	return [q.x, q.y, q.z, q.w]

static func vector3(value: Variant) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))

static func quaternion(value: Variant) -> Quaternion:
	return Quaternion(float(value[0]), float(value[1]), float(value[2]), float(value[3]))

static func finite_vector(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)

static func native_positive_scalar(value: float) -> bool:
	# JSON numbers are double precision; qualify narrowing before native writes.
	if not is_finite(value) or value <= 0.0:
		return false
	var narrowed := Vector3(value, 0.0, 0.0)
	var inverse := Vector3(1.0 / value, 0.0, 0.0)
	return narrowed.is_finite() and inverse.is_finite() and narrowed.x > 0.0 and inverse.x > 0.0

static func numeric_array(value: Variant, size: int) -> bool:
	if not value is Array or value.size() != size:
		return false
	for item in value:
		if not (item is int or item is float) or not is_finite(float(item)):
			return false
	return true

static func json_safe(value: Variant, depth: int = 0) -> bool:
	if depth > 24:
		return false
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return true
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_ARRAY:
			for item in value:
				if not json_safe(item, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			for key in value:
				if not key is String or not json_safe(value[key], depth + 1):
					return false
			return true
		_:
			return false

static func persisted_integer(value: Variant) -> bool:
	# Godot's JSON decoder represents numeric literals as floating-point values.
	# A finite, exactly integral decoder value is a schema integer semantically.
	if value is int:
		return int(value) >= 0 and int(value) <= MAX_PERSISTED_INTEGER
	return value is float and is_finite(value) and value >= 0.0 and value <= float(MAX_PERSISTED_INTEGER) and floor(value) == value

static func normalized_record(record: Dictionary) -> Dictionary:
	if not record_error(record).is_empty():
		return {}
	var result: Dictionary = record.duplicate(true)
	result["schema_version"] = int(result["schema_version"])
	result["generation"] = int(result["generation"])
	return result

static func record_error(record: Dictionary) -> String:
	var allowed: Array[String] = ["schema_version", "entity_id", "sector_id", "kind", "physics_domain",
		"generation", "pose_m", "linear_velocity_m_s", "angular_velocity_rad_s", "mass_kg", "state"]
	for key in record:
		if not key is String or key not in allowed:
			return "unknown_entity_field"
	for key in ["schema_version", "entity_id", "sector_id", "kind", "physics_domain",
		"generation", "pose_m", "linear_velocity_m_s", "angular_velocity_rad_s", "mass_kg", "state"]:
		if not record.has(key):
			return "missing_" + key
	if not persisted_integer(record["schema_version"]) or int(record["schema_version"]) != 1:
		return "unsupported_schema"
	for key in ["entity_id", "sector_id", "kind"]:
		if not record[key] is String or String(record[key]).is_empty():
			return "invalid_" + key
	if record["physics_domain"] not in ["2d", "3d"]:
		return "nonphysical_domain"
	if not persisted_integer(record["generation"]):
		return "invalid_generation"
	if not (record["mass_kg"] is int or record["mass_kg"] is float):
		return "invalid_mass"
	if not native_positive_scalar(float(record["mass_kg"])):
		return "invalid_mass"
	if not record["pose_m"] is Dictionary:
		return "invalid_pose"
	var pose: Dictionary = record["pose_m"]
	for key in pose:
		if key not in ["position_xyz", "quaternion_xyzw"]:
			return "unknown_pose_field"
	if not numeric_array(pose.get("position_xyz"), 3) or not numeric_array(pose.get("quaternion_xyzw"), 4):
		return "invalid_pose"
	if not vector3(pose["position_xyz"]).is_finite():
		return "native_position_overflow"
	if absf(quaternion(pose["quaternion_xyzw"]).length_squared() - 1.0) > 0.00001:
		return "unnormalized_quaternion"
	if not numeric_array(record["linear_velocity_m_s"], 3) or not numeric_array(record["angular_velocity_rad_s"], 3):
		return "invalid_velocity"
	if not vector3(record["linear_velocity_m_s"]).is_finite() or not vector3(record["angular_velocity_rad_s"]).is_finite():
		return "native_velocity_overflow"
	if not record["state"] is Dictionary or not json_safe(record["state"]):
		return "state_contains_nonfinite_or_runtime_handle"
	var persistent: Dictionary = record["state"]
	if persistent.has("adapter") and not persistent["adapter"] is Dictionary:
		return "invalid_adapter_state"
	if persistent.has("constraint_ids"):
		if not persistent["constraint_ids"] is Array:
			return "invalid_constraint_ids"
		for constraint_id in persistent["constraint_ids"]:
			if not constraint_id is String or String(constraint_id).is_empty():
				return "invalid_constraint_ids"
	if persistent.has("physical_inertia"):
		if not persistent["physical_inertia"] is Dictionary:
			return "invalid_physical_inertia"
		var physical: Dictionary = persistent["physical_inertia"]
		if not numeric_array(physical.get("diagonal_kg_m2"), 3):
			return "invalid_physical_inertia"
		var diagonal: Vector3 = vector3(physical["diagonal_kg_m2"])
		if not diagonal.is_finite() or diagonal.x < 0.0 or diagonal.y < 0.0 or not native_positive_scalar(diagonal.z):
			return "invalid_physical_inertia"
		for component in [diagonal.x, diagonal.y]:
			if component > 0.0 and not native_positive_scalar(component):
				return "invalid_physical_inertia"
		if record["physics_domain"] == "2d" and not native_positive_scalar(diagonal.z * PIXELS_PER_METRE * PIXELS_PER_METRE):
			return "canvas_inertia_overflow"
	if record["physics_domain"] == "2d":
		var p: Vector3 = vector3(pose["position_xyz"])
		var q: Quaternion = quaternion(pose["quaternion_xyzw"])
		var v: Vector3 = vector3(record["linear_velocity_m_s"])
		var w: Vector3 = vector3(record["angular_velocity_rad_s"])
		if not to_canvas(p).is_finite() or not to_canvas(v).is_finite():
			return "canvas_vector_overflow"
		if absf(p.z) > PLANAR_EPSILON or absf(v.z) > PLANAR_EPSILON:
			return "nonplanar_position_or_velocity"
		if absf(q.x) + absf(q.y) > PLANAR_EPSILON or Vector2(w.x, w.y).length() > PLANAR_EPSILON:
			return "nonplanar_orientation_or_spin"
	return ""
