extends RefCounted
## Read-only normalization of the observed 001/003 data boundaries.
## No sibling source import, solver calls, Node references or unit guessing.

const FX = preload("res://presentation/fx/spatial_fx.gd")
const OBSERVED_PHYSICAL_COMMIT: String = "beb3691f7379983e181f2507b9ba377179baeffd"
const OBSERVED_HABITAT_COMMIT: String = "12ad0396b05654d37366b87aebfe781201632dbc"

static func physical_snapshot(record: Dictionary, completed_tick: int, sequence: int) -> Dictionary:
	if completed_tick < 0 or sequence < 0:
		return _reject("completed tick and presentation sequence must be nonnegative")
	var id: Variant = record.get("entity_id", "")
	if not id is String or str(id).is_empty():
		return _reject("physical record requires stable entity_id")
	var state: Variant = record.get("state", {})
	if not state is Dictionary:
		return _reject("physical record state must be an object")
	if state.get("pose_frame", "") == "physical_principal_axes":
		return _reject("persistent principal-axis pose requires an explicit hull transform; use spacecraft.snapshot() for presentation")
	var pose: Dictionary = {}
	if record.has("pose_m"):
		if not record["pose_m"] is Dictionary:
			return _reject("pose_m must be an object")
		pose = record["pose_m"].duplicate(true)
		pose["position_xyz"] = _array3(pose.get("position_xyz", []))
		pose["quaternion_xyzw"] = _array4(pose.get("quaternion_xyzw", [0, 0, 0, 1]))
	else:
		# Spacecraft snapshots already carry SI sector coordinates, including planar craft.
		# Do not convert those Vector3 values from pixels a second time.
		pose = {
			"position_xyz": _array3(record.get("position_m", [])),
			"quaternion_xyzw": _array4(record.get("orientation", [0, 0, 0, 1]))
		}
	if pose["position_xyz"].size() != 3 or pose["quaternion_xyzw"].size() != 4:
		return _reject("physical record requires a finite position and orientation")
	var snapshot: Dictionary = {
		"schema_version": 1, "entity_id": id, "generation": record.get("generation", -1),
		"tick": completed_tick, "sequence": sequence, "pose_m": pose,
		"physics_domain": record.get("physics_domain", "none"), "sector_id": record.get("sector_id", "")
	}
	var envelope_check: Dictionary = FX._validate_envelope(snapshot, {}, false)
	if not envelope_check["accepted"]:
		return _reject(str(envelope_check["reason"]))
	var pose_error: String = FX._validate_pose(snapshot)
	if not pose_error.is_empty():
		return _reject(pose_error)
	return {"accepted": true, "snapshot": snapshot, "simulation_authority": false}

static func spacecraft_exhaust(record: Dictionary, bindings: Array, completed_tick: int, sequence: int) -> Dictionary:
	var normalized: Dictionary = physical_snapshot(record, completed_tick, sequence)
	if not normalized["accepted"]:
		return normalized
	var snapshot: Dictionary = normalized["snapshot"]
	var pose: Dictionary = snapshot["pose_m"]
	var p: Array = pose["position_xyz"]
	var q: Array = pose["quaternion_xyzw"]
	var hull_position := Vector3(float(p[0]), float(p[1]), float(p[2]))
	var hull_rotation := Quaternion(float(q[0]), float(q[1]), float(q[2]), float(q[3]))
	var thrusters: Variant = record.get("thrusters", {})
	if not thrusters is Dictionary:
		return _reject("spacecraft thrusters must contain an actuation object")
	var actuations: Variant = thrusters.get("actuations", [])
	if not actuations is Array:
		return _reject("thrusters.actuations must be an array")
	var by_id: Dictionary = {}
	for actuation: Variant in actuations:
		if not actuation is Dictionary or not actuation.get("id", "") is String:
			return _reject("each actuation requires a string id")
		var nozzle_id: String = str(actuation["id"])
		if nozzle_id.is_empty() or by_id.has(nozzle_id):
			return _reject("actuation ids must be nonempty and unique")
		var fraction: Variant = actuation.get("fraction", -1.0)
		if not FX._is_number(fraction) or not is_finite(float(fraction)) or float(fraction) < 0.0 or float(fraction) > 1.0:
			return _reject("actuation fraction must be finite in [0, 1]")
		var force: Array = _array3(actuation.get("force_n", []))
		var mount: Array = _array3(actuation.get("position_m", []))
		if not FX._valid_vector(force, 1e12) or not FX._valid_vector(mount, 1000000.0):
			return _reject("actuation force_n and position_m require finite vectors")
		by_id[nozzle_id] = {"fraction": float(fraction), "force": force, "mount": mount}
	var events: Array[Dictionary] = []
	var snapshots: Array[Dictionary] = []
	var binding_ids: Dictionary = {}
	for binding: Variant in bindings:
		if not binding is Dictionary:
			return _reject("each nozzle binding must be an object")
		var nozzle_id: String = str(binding.get("thruster_id", ""))
		var region_id: String = str(binding.get("region_id", ""))
		if nozzle_id.is_empty() or region_id.is_empty() or binding_ids.has(nozzle_id):
			return _reject("nozzle bindings require unique thruster_id and nonempty region_id")
		binding_ids[nozzle_id] = true
		var local_mount: Array = _array3(binding.get("local_position_m", []))
		var local_direction: Array = _array3(binding.get("local_exhaust_direction", []))
		if not FX._valid_vector(local_mount, 1000000.0) or not FX._valid_vector(local_direction, 1000.0):
			return _reject("nozzle binding requires finite local_position_m/local_exhaust_direction")
		var fraction: float = 0.0
		if by_id.has(nozzle_id):
			var actuation: Dictionary = by_id[nozzle_id]
			fraction = float(actuation["fraction"])
			local_mount = actuation["mount"]
			var force: Array = actuation["force"]
			# Exhaust points opposite the force actually applied to the hull.
			if Vector3(float(force[0]), float(force[1]), float(force[2])).length_squared() > 1e-12:
				local_direction = [-float(force[0]), -float(force[1]), -float(force[2])]
		var direction := Vector3(float(local_direction[0]), float(local_direction[1]), float(local_direction[2]))
		if direction.length_squared() < 1e-12:
			return _reject("nozzle exhaust direction cannot be zero")
		var world_direction: Vector3 = (hull_rotation * direction).normalized()
		var world_position: Vector3 = hull_position + hull_rotation * Vector3(float(local_mount[0]), float(local_mount[1]), float(local_mount[2]))
		var nozzle_rotation := Quaternion(Vector3.UP, world_direction)
		var source: String = nozzle_source_id(str(snapshot["entity_id"]), nozzle_id)
		var visual_pose: Dictionary = {
			"schema_version": 1, "entity_id": source, "generation": snapshot["generation"],
			"tick": completed_tick, "sequence": sequence,
			"sector_id": snapshot.get("sector_id", ""),
			"pose_m": {"position_xyz": _array3(world_position), "quaternion_xyzw": _array4(nozzle_rotation)}
		}
		var event: Dictionary = {
			"schema_version": 1, "entity_id": source, "generation": snapshot["generation"],
			"tick": completed_tick, "sequence": sequence, "event_type": "thruster.command",
			"payload": {"region_id": region_id, "throttle": fraction}
		}
		if binding.has("environment_id"):
			event["payload"]["environment_id"] = binding["environment_id"]
			visual_pose["environment_id"] = binding["environment_id"]
		var event_check: Dictionary = _event_result(event)
		if not event_check["accepted"]:
			return event_check
		snapshots.append(visual_pose)
		events.append(event)
	return {
		"accepted": true, "snapshots": snapshots, "events": events,
		"input_actuations": by_id.size(), "bound_nozzles": bindings.size(),
		"note": "Absent actuations explicitly emit zero throttle; no requested-force substitution."
	}

static func habitat_event(event: Dictionary, binding: Dictionary) -> Dictionary:
	var mapping: Dictionary = {
		"breaker_trip": ["electrical.failure", "arc", 1.0],
		"thermal_trip": ["machinery.activation", "light_pulse", 0.0],
		"structural_breach": ["structure.failure", "debris", 0.8],
		"fire_extinguished": ["compartment.atmosphere", "smoke", 0.0]
	}
	var kind: String = str(event.get("event_type", ""))
	if not mapping.has(kind):
		return _reject("no visual mapping; use completed machine/compartment state")
	var source: String = habitat_source_id(str(event.get("graph_id", "")), str(event.get("entity_id", "")))
	if source.is_empty():
		return _reject("habitat event needs graph_id and target entity_id")
	var mapped: Array = mapping[kind]
	var payload: Dictionary = binding.duplicate(true)
	payload["intensity"] = mapped[2]
	if kind == "thermal_trip":
		payload["power_fraction"] = 0.0
	elif kind == "fire_extinguished":
		payload["smoke_density"] = 0.0
	var adapted: Dictionary = {
		"schema_version": event.get("schema_version", -1), "entity_id": source,
		"generation": event.get("generation", -1), "tick": event.get("tick", -1),
		"sequence": event.get("sequence", -1), "event_type": mapped[0], "payload": payload
	}
	return _event_result(adapted)

static func pressure_flow(request: Dictionary, binding: Dictionary, sequence: int = -1) -> Dictionary:
	if request.get("event_type", "") != "pressure_flow_request":
		return _reject("requires a pressure_flow_request")
	# Mission 003's current immutable envelope stores physical flow fields in payload.
	# The earlier flat adapter shape remains explicit legacy input, never mixed with payload.
	var flow: Dictionary = request
	var shape: String = "legacy_flat"
	if request.has("payload"):
		if not request["payload"] is Dictionary:
			return _reject("pressure-flow payload must be an object")
		flow = request["payload"]
		shape = "payload"
		for key in ["connection_id", "pressure_delta_pa"]:
			if request.has(key):
				return _reject("ambiguous mixed flat/payload flow fields")
	var graph_id: Variant = request.get("graph_id", "")
	var connection_id: Variant = flow.get("connection_id", "")
	if not graph_id is String or str(graph_id).is_empty() or not connection_id is String or str(connection_id).is_empty():
		return _reject("flow request requires graph and connection identity")
	var source: String = habitat_source_id(graph_id, "flow:" + connection_id)
	var pressure: Variant = flow.get("pressure_delta_pa", null)
	if not FX._is_number(pressure) or not is_finite(float(pressure)) or float(pressure) < 0.0:
		return _reject("pressure_delta_pa must be a nonnegative finite upstream pressure difference")
	var ordering: Variant = request.get("sequence", sequence)
	if request.has("sequence") and sequence >= 0 and ordering != sequence:
		return _reject("explicit sequence disagrees with the authoritative envelope")
	var payload: Dictionary = binding.duplicate(true)
	payload["pressure_delta_pa"] = pressure
	var adapted: Dictionary = {
		"schema_version": request.get("schema_version", -1), "entity_id": source,
		"generation": request.get("generation", -1), "tick": request.get("tick", -1),
		"sequence": ordering, "event_type": "hull.breach", "payload": payload
	}
	var result: Dictionary = _event_result(adapted)
	if result["accepted"]:
		result["source_envelope_shape"] = shape
		result["physical_force_applied"] = false
	return result

static func machine_state(machine: Dictionary, binding: Dictionary, completed_tick: int, sequence: int) -> Dictionary:
	var id: String = str(machine.get("id", ""))
	var fraction: Variant = machine.get("power_fraction", null)
	if id.is_empty() or not FX._is_number(fraction) or not is_finite(float(fraction)):
		return _reject("machine requires id and finite power_fraction")
	if float(fraction) < 0.0 or float(fraction) > 1.0:
		return _reject("machine power_fraction must be in [0, 1]")
	var payload: Dictionary = binding.duplicate(true)
	payload["power_fraction"] = fraction
	return _event_result({
		"schema_version": 1, "entity_id": "habitat-machine:" + id,
		"generation": machine.get("generation", -1), "tick": completed_tick,
		"sequence": sequence, "event_type": "machinery.activation", "payload": payload
	})

static func nozzle_source_id(vessel_id: String, thruster_id: String) -> String:
	return "exhaust:%s:%s" % [vessel_id.uri_encode(), thruster_id.uri_encode()]

static func habitat_source_id(graph_id: String, target_id: String) -> String:
	return "habitat:%s:%s" % [graph_id.uri_encode(), target_id.uri_encode()] if not graph_id.is_empty() and not target_id.is_empty() else ""

static func _event_result(event: Dictionary) -> Dictionary:
	var checked: Dictionary = FX._validate_envelope(event, {}, true)
	if not checked["accepted"]:
		return checked
	var payload: Dictionary = event["payload"]
	if payload.has("region_id") and (not payload["region_id"] is String or str(payload["region_id"]).is_empty()):
		return _reject("region_id must be a nonempty string")
	if not payload.has("region_id") and not FX._valid_vector(payload.get("position_m", []), 1000000.0):
		return _reject("visual binding requires region_id or finite position_m")
	return {"accepted": true, "event": event, "simulation_authority": false}

static func _array3(value: Variant) -> Array:
	if value is Vector3:
		return [value.x, value.y, value.z]
	if value is Array and value.size() == 3:
		return value.duplicate()
	return []

static func _array4(value: Variant) -> Array:
	if value is Quaternion:
		return [value.x, value.y, value.z, value.w]
	if value is Array and value.size() == 4:
		return value.duplicate()
	return []

static func _reject(reason: String) -> Dictionary:
	return {"accepted": false, "reason": reason, "simulation_authority": false}
