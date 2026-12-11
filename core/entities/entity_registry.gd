extends RefCounted
## Persistent identity authority. Does not instantiate or solve physics bodies.
const JSON_CONTRACT = preload("res://core/persistence/json_contract.gd")
var _records: Dictionary = {}

static func validate_record(record: Variant, known_sectors: Array = []) -> Dictionary:
	var errors: Array = []
	if not record is Dictionary:
		return {"ok": false, "errors": ["entity must be an object"]}
	var json_check: Dictionary = JSON_CONTRACT.validate(record)
	if not json_check.ok:
		return json_check
	for field in ["schema_version", "entity_id", "sector_id", "kind", "physics_domain", "generation", "pose_m", "linear_velocity_m_s", "angular_velocity_rad_s", "mass_kg", "state"]:
		if not record.has(field):
			errors.append("missing entity field: " + field)
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	if not JSON_CONTRACT.is_integer(record.schema_version) or record.schema_version != 1:
		errors.append("unsupported entity schema")
	var allowed_fields: Array = ["schema_version", "entity_id", "sector_id", "kind", "physics_domain", "generation", "pose_m", "linear_velocity_m_s", "angular_velocity_rad_s", "mass_kg", "state"]
	for field in record:
		if not field in allowed_fields:
			errors.append("unexpected entity field: " + str(field))
	for field in ["entity_id", "sector_id", "kind"]:
		if not record[field] is String or str(record[field]).is_empty():
			errors.append("invalid " + field)
	if not known_sectors.is_empty() and not record.sector_id in known_sectors:
		errors.append("unavailable entity sector")
	if not record.physics_domain in ["none", "2d", "3d"]:
		errors.append("invalid physics domain")
	if not JSON_CONTRACT.is_integer(record.generation) or float(record.generation) < 0.0:
		errors.append("invalid entity generation")
	if not JSON_CONTRACT.is_number(record.mass_kg) or float(record.mass_kg) <= 0.0:
		errors.append("invalid entity mass")
	if not record.state is Dictionary:
		errors.append("entity state must be an object")
	if not record.pose_m is Dictionary:
		errors.append("invalid pose")
	elif not JSON_CONTRACT.vector(record.pose_m.get("position_xyz"), 3) or not JSON_CONTRACT.vector(record.pose_m.get("quaternion_xyzw"), 4):
		errors.append("invalid pose vectors")
	else:
		for field in record.pose_m:
			if not field in ["position_xyz", "quaternion_xyzw"]:
				errors.append("unexpected pose field: " + str(field))
		var q: Array = record.pose_m.quaternion_xyzw
		var norm: float = 0.0
		for component in q:
			norm += float(component) * float(component)
		if abs(norm - 1.0) > 0.000001:
			errors.append("quaternion is not normalized")
		if record.physics_domain == "2d":
			if abs(float(record.pose_m.position_xyz[2])) > 0.000001 or abs(float(q[0])) + abs(float(q[1])) > 0.000001:
				errors.append("off-plane pose in planar domain")
	for field in ["linear_velocity_m_s", "angular_velocity_rad_s"]:
		if not JSON_CONTRACT.vector(record[field], 3):
			errors.append("invalid " + field)
	if record.physics_domain == "2d" and JSON_CONTRACT.vector(record.linear_velocity_m_s, 3) and JSON_CONTRACT.vector(record.angular_velocity_rad_s, 3):
		if abs(float(record.linear_velocity_m_s[2])) > 0.000001 or abs(float(record.angular_velocity_rad_s[0])) + abs(float(record.angular_velocity_rad_s[1])) > 0.000001:
			errors.append("off-plane velocity in planar domain")
	return {"ok": errors.is_empty(), "errors": errors}

func register(record: Dictionary, known_sectors: Array = []) -> Dictionary:
	var check: Dictionary = validate_record(record, known_sectors)
	if not check.ok:
		return check
	var id: String = str(record.entity_id)
	if _records.has(id):
		return {"ok": false, "reason": "duplicate_entity", "entity_id": id}
	_records[id] = record.duplicate(true)
	return {"ok": true, "entity_id": id, "generation": int(record.generation)}

func get_record(entity_id: String) -> Dictionary:
	return _records.get(entity_id, {}).duplicate(true)

func update_state(entity_id: String, expected_generation: int, replacement_state: Dictionary) -> Dictionary:
	if not _records.has(entity_id):
		return {"ok": false, "reason": "unknown_entity"}
	if int(_records[entity_id].generation) != expected_generation:
		return {"ok": false, "reason": "stale_generation"}
	var check: Dictionary = JSON_CONTRACT.validate(replacement_state)
	if not check.ok:
		return check
	_records[entity_id].state = replacement_state.duplicate(true)
	_records[entity_id].generation = expected_generation + 1
	return {"ok": true, "entity_id": entity_id, "generation": expected_generation + 1}

func snapshot() -> Dictionary:
	var rows: Array = []
	var ids: Array = _records.keys()
	ids.sort()
	for id in ids:
		rows.append(_records[id].duplicate(true))
	return {"schema_version": 1, "entities": rows}

func restore(data: Dictionary, known_sectors: Array = []) -> Dictionary:
	if not JSON_CONTRACT.is_integer(data.get("schema_version")) or data.get("schema_version") != 1 or not data.get("entities") is Array:
		return {"ok": false, "reason": "invalid_registry"}
	var staged: Dictionary = {}
	for record in data.entities:
		var check: Dictionary = validate_record(record, known_sectors)
		if not check.ok:
			return check
		if staged.has(record.entity_id):
			return {"ok": false, "reason": "duplicate_entity"}
		staged[record.entity_id] = record.duplicate(true)
	_records = staged
	return {"ok": true, "count": _records.size()}
