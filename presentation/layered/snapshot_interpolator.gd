extends RefCounted
## Read-only presentation poses from two immutable completed physical snapshots.
## No prediction/extrapolation and no mutation of the caller's entity records.

const Guard = preload("res://presentation/layered/manifest_guard.gd")
const MAX_EXACT_COUNTER: int = 9007199254740991
var _previous: Dictionary = {}
var _current: Dictionary = {}
var _bound_entity_id: String = ""
var _accepted: int = 0
var _rejected: int = 0
var _cuts: int = 0

func reset(entity_id: String = "") -> void:
	_previous = {}
	_current = {}
	_bound_entity_id = entity_id

func submit_snapshot(record: Dictionary, completed_tick: Variant = null, completed_sequence: Variant = null, cut: bool = false) -> Dictionary:
	# Foundation entity records deliberately do not require transport timing fields.
	# Sibling coordinators can pass their completed tick/sequence alongside the record.
	var tick_value: Variant = record.get("tick", -1) if completed_tick == null else completed_tick
	var sequence_value: Variant = record.get("sequence", -1) if completed_sequence == null else completed_sequence
	if not _counter(record.get("schema_version")) or int(record.schema_version) != 1:
		return _reject("schema_version must be 1.")
	for key in ["entity_id", "sector_id"]:
		if not record.get(key) is String or str(record.get(key, "")).is_empty():
			return _reject("%s must be a nonempty stable string." % key)
	if not _counter(record.get("generation")) or not _counter(tick_value) or not _counter(sequence_value):
		return _reject("Finite integral generation, completed tick and sequence are required; pass timing alongside a bare entity record.")
	if not record.get("physics_domain", "none") in ["none", "2d", "3d"]:
		return _reject("physics_domain must be none, 2d or 3d.")
	var pose: Variant = record.get("pose_m")
	if not pose is Dictionary or not Guard.finite_array(pose.get("position_xyz"), 3) or not Guard.finite_array(pose.get("quaternion_xyzw"), 4):
		return _reject("pose_m needs finite canonical position_xyz and quaternion_xyzw arrays.")
	var quaternion_values: Array = pose.quaternion_xyzw
	var rotation := Quaternion(quaternion_values[0], quaternion_values[1], quaternion_values[2], quaternion_values[3])
	if absf(rotation.length_squared() - 1.0) > 0.02:
		return _reject("Source quaternion must be normalized (squared norm within 0.02 of 1).")
	for key in ["linear_velocity_m_s", "angular_velocity_rad_s"]:
		if record.has(key) and not Guard.finite_array(record[key], 3):
			return _reject("%s must contain three finite SI values." % key)
	var entity_id: String = record.entity_id
	if not _bound_entity_id.is_empty() and entity_id != _bound_entity_id:
		return _reject("Entity identity changed; reset explicitly before binding another entity.")
	var generation := int(record.generation)
	var tick := int(tick_value)
	var sequence := int(sequence_value)
	var discontinuity: bool = cut
	if not _current.is_empty():
		if generation < int(_current.generation):
			return _reject("Stale generation.")
		if generation == int(_current.generation):
			if record.sector_id != _current.sector_id or record.get("physics_domain", "none") != _current.physics_domain:
				return _reject("A sector/domain handoff must advance the generation.")
			if tick <= int(_current.tick) or sequence <= int(_current.sequence):
				return _reject("Duplicate or stale completed tick/sequence.")
		else:
			discontinuity = true
	var position_values: Array = pose.position_xyz
	# Retain only lightweight presentation values, never inventory, solver handles or large state.
	var normalized := {
		"entity_id": entity_id, "sector_id": str(record.sector_id),
		"physics_domain": str(record.get("physics_domain", "none")),
		"generation": generation, "tick": tick, "sequence": sequence,
		"position": Vector3(position_values[0], position_values[1], position_values[2]),
		"rotation": rotation.normalized(),
		"velocity": _vec3(record.get("linear_velocity_m_s", [0, 0, 0])),
		"spin": _vec3(record.get("angular_velocity_rad_s", [0, 0, 0]))
	}
	_bound_entity_id = entity_id
	if discontinuity:
		_previous = {}
		_cuts += 1
	else:
		_previous = _current
	_current = normalized
	_accepted += 1
	return {"ok": true, "reason": "", "generation": generation, "tick": tick, "sequence": sequence, "discontinuity": discontinuity}

func has_snapshot() -> bool:
	return not _current.is_empty()

func sample_transform(fraction: float) -> Transform3D:
	## Fraction 0..1 interpolates previous -> current. Values outside that interval clamp.
	## Call has_snapshot() first. A nonfinite fraction does not extrapolate or create NaNs.
	if _current.is_empty():
		return Transform3D.IDENTITY
	if _previous.is_empty() or not is_finite(fraction):
		return Transform3D(Basis(_current.rotation), _current.position)
	var alpha := clampf(fraction, 0.0, 1.0)
	var rotation: Quaternion = _previous.rotation.slerp(_current.rotation, alpha).normalized()
	var position: Vector3 = _previous.position.lerp(_current.position, alpha)
	return Transform3D(Basis(rotation), position)

func sample_fraction(fraction: float) -> Dictionary:
	if _current.is_empty() or not is_finite(fraction):
		return {}
	var alpha := clampf(fraction, 0.0, 1.0)
	var transform: Transform3D = sample_transform(alpha)
	var rotation := transform.basis.get_rotation_quaternion()
	var velocity: Vector3 = _current.velocity
	var spin: Vector3 = _current.spin
	if not _previous.is_empty():
		velocity = _previous.velocity.lerp(velocity, alpha)
		spin = _previous.spin.lerp(spin, alpha)
	return {
		"presentation_only": true, "entity_id": _current.entity_id, "sector_id": _current.sector_id,
		"physics_domain": _current.physics_domain, "generation": _current.generation,
		"tick": _current.tick, "sequence": _current.sequence,
		"from_tick": _previous.get("tick", _current.tick), "fraction": alpha,
		"pose_m": {"position_xyz": _array(transform.origin), "quaternion_xyzw": [rotation.x, rotation.y, rotation.z, rotation.w]},
		"linear_velocity_m_s": _array(velocity), "angular_velocity_rad_s": _array(spin)
	}

func sample_at_tick(render_tick: float) -> Dictionary:
	if _current.is_empty() or not is_finite(render_tick):
		return {}
	if _previous.is_empty():
		return sample_fraction(1.0)
	var span: float = float(_current.tick) - float(_previous.tick)
	return sample_fraction((render_tick - float(_previous.tick)) / span)

func get_statistics() -> Dictionary:
	return {
		"entity_id": _bound_entity_id,
		"buffered_snapshots": int(not _previous.is_empty()) + int(not _current.is_empty()),
		"accepted": _accepted, "rejected": _rejected, "discontinuities": _cuts,
		"current_tick": _current.get("tick", -1), "generation": _current.get("generation", -1),
		"extrapolation": false, "authority": "presentation_only"
	}

func _reject(reason: String) -> Dictionary:
	_rejected += 1
	return {"ok": false, "reason": reason}

static func _counter(value: Variant) -> bool:
	return Guard.finite_number(value) and float(value) >= 0.0 and float(value) <= float(MAX_EXACT_COUNTER) and floor(float(value)) == float(value)

static func _vec3(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))

static func _array(value: Vector3) -> Array:
	return [value.x, value.y, value.z]
