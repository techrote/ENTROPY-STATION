extends Node
## Fixed-tick transactional ownership of real rigid bodies.
## Call advance_fixed_tick from the controlling scene's _physics_process.
## Signals publish only completed transactions; factories never acquire authority.

signal transfer_completed(receipt: Dictionary)
signal ownership_changed(entity_id: String, generation: int, domain: String, body: Node)

const U = preload("res://core/physics_domains/physical_units.gd")
const FRAME = preload("res://core/physics_domains/reference_frame.gd")
const ADAPTER = preload("res://core/physics_domains/body_adapter.gd")
const BACKEND = preload("res://core/physics_domains/backend_identity.gd")

var require_rapier_backend: bool = true
var _entities: Dictionary = {}
var _retired_generations: Dictionary = {}
var _domains: Dictionary = {}
var _frames: Dictionary = {}
var _anchors: Dictionary = {}
var _queue: Array[Dictionary] = []
var _request_ids: Dictionary = {}
var _receipts: Array[Dictionary] = []
var _tick: int = -1
var _sequence: int = 0
var _advancing: bool = false

func register_frame(frame_id: String, transform: Transform3D,
		linear_velocity_m_s: Vector3 = Vector3.ZERO,
		angular_velocity_rad_s: Vector3 = Vector3.ZERO) -> Dictionary:
	if _advancing:
		return {"accepted": false, "reason": "coordinator_in_transaction"}
	var value: Dictionary = FRAME.make(transform, linear_velocity_m_s, angular_velocity_rad_s)
	var reason: String = FRAME.error(value)
	if frame_id.is_empty() or not reason.is_empty():
		return {"accepted": false, "reason": reason if not reason.is_empty() else "empty_frame_id"}
	_frames[frame_id] = value
	return {"accepted": true, "frame_id": frame_id}

func _host_axes_valid(host: Node) -> bool:
	if not is_instance_valid(host):
		return false
	if host is Node2D:
		var axes: Transform2D = host.global_transform
		return axes.is_equal_approx(Transform2D.IDENTITY)
	if host is Node3D:
		return host.global_transform.is_equal_approx(Transform3D.IDENTITY)
	return true

func register_domain(domain: String, host: Node, factory: Callable) -> Dictionary:
	if _advancing:
		return {"accepted": false, "reason": "coordinator_in_transaction"}
	if domain not in ["2d", "3d"] or not is_instance_valid(host) or not factory.is_valid():
		return {"accepted": false, "reason": "invalid_domain_registration"}
	if not _host_axes_valid(host):
		return {"accepted": false, "reason": "noncanonical_host_axes"}
	_domains[domain] = {"host": host, "factory": factory, "available": true}
	return {"accepted": true, "domain": domain}

func set_domain_available(domain: String, available: bool) -> void:
	if not _advancing and _domains.has(domain):
		_domains[domain]["available"] = available

func register_capture_anchor(anchor_id: String, sector_id: String, position_m: Vector3,
		radius_m: float = 2.0, max_impulse_ns: float = 500.0,
		max_angular_impulse_nms: float = 200.0, max_energy_j: float = 1000.0) -> Dictionary:
	if _advancing:
		return {"accepted": false, "reason": "coordinator_in_transaction"}
	if _anchors.has(anchor_id):
		return {"accepted": false, "reason": "duplicate_capture_anchor"}
	if anchor_id.is_empty() or not _frames.has(sector_id) or not U.finite_vector(position_m):
		return {"accepted": false, "reason": "invalid_capture_anchor"}
	for number in [radius_m, max_impulse_ns, max_angular_impulse_nms, max_energy_j]:
		if not is_finite(number) or number <= 0.0:
			return {"accepted": false, "reason": "invalid_capture_budget"}
	if absf(position_m.z) > U.PLANAR_EPSILON:
		return {"accepted": false, "reason": "anchor_not_in_target_plane"}
	_anchors[anchor_id] = {
		"sector_id": sector_id, "position_m": position_m, "radius_m": radius_m,
		"max_impulse_ns": max_impulse_ns, "max_angular_impulse_nms": max_angular_impulse_nms,
		"max_energy_j": max_energy_j, "impulse_received_ns": Vector3.ZERO,
		"angular_impulse_received_nms": Vector3.ZERO, "heat_received_j": 0.0,
		"work_supplied_j": 0.0, "captures": 0,
	}
	return {"accepted": true, "anchor_id": anchor_id}

func capture_anchor_ledger(anchor_id: String) -> Dictionary:
	if not _anchors.has(anchor_id):
		return {}
	var anchor: Dictionary = _anchors[anchor_id]
	return {
		"anchor_id": anchor_id, "sector_id": anchor["sector_id"], "captures": anchor["captures"],
		"impulse_received_ns": U.array3(anchor["impulse_received_ns"]),
		"angular_impulse_about_anchor_received_nms": U.array3(anchor["angular_impulse_received_nms"]),
		"heat_received_j": anchor["heat_received_j"], "work_supplied_j": anchor["work_supplied_j"],
		"reservoir_model": "fixed_station_anchor",
	}

func register_entity(record: Dictionary, body: Node) -> Dictionary:
	if _advancing:
		return {"accepted": false, "reason": "coordinator_in_transaction"}
	var reason: String = U.record_error(record)
	if not reason.is_empty():
		return {"accepted": false, "reason": reason}
	record = U.normalized_record(record)
	var id: String = record["entity_id"]
	if _entities.has(id):
		return {"accepted": false, "reason": "duplicate_entity"}
	if _retired_generations.has(id) and int(record["generation"]) <= int(_retired_generations[id]):
		return {"accepted": false, "reason": "retired_generation"}
	if not _frames.has(record["sector_id"]) or not _domains.has(record["physics_domain"]):
		return {"accepted": false, "reason": "unregistered_frame_or_domain"}
	var host: Node = _domains[record["physics_domain"]]["host"]
	if not _host_axes_valid(host) or not is_instance_valid(body) or body.get_parent() != host:
		return {"accepted": false, "reason": "invalid_entity_host"}
	if require_rapier_backend and not BACKEND.is_rapier_pair():
		return {"accepted": false, "reason": "actual_rapier_pair_unavailable"}
	var adapter = ADAPTER.new(body, record["physics_domain"])
	if not adapter.valid() or not body.is_inside_tree():
		return {"accepted": false, "reason": "invalid_live_body"}
	if not adapter.apply_record(record) or not adapter.set_authority(true):
		adapter.set_authority(false)
		return {"accepted": false, "reason": "initial_body_activation_failed"}
	var captured: Dictionary = adapter.capture(record)
	if captured.is_empty() or not U.record_error(captured).is_empty():
		adapter.set_authority(false)
		return {"accepted": false, "reason": "body_snapshot_invalid"}
	_entities[id] = {"record": captured, "adapter": adapter, "last_sequence": -1, "transferring": false}
	return {"accepted": true, "entity_id": id, "generation": record["generation"]}

func retire_entity(entity_id: String, expected_generation: Variant) -> Dictionary:
	if not expected_generation is int or expected_generation < 0:
		return {"accepted": false, "reason": "invalid_generation_token"}
	if _advancing:
		return {"accepted": false, "reason": "coordinator_in_transaction"}
	if not _entities.has(entity_id):
		return {"accepted": false, "reason": "unknown_entity"}
	var entry: Dictionary = _entities[entity_id]
	if expected_generation != entry["record"]["generation"]:
		return {"accepted": false, "reason": "stale_generation"}
	if expected_generation >= U.MAX_PERSISTED_INTEGER:
		return {"accepted": false, "reason": "generation_exhausted"}
	var retired: Dictionary = entry["adapter"].capture(entry["record"])
	if retired.is_empty() or not U.record_error(retired).is_empty():
		return {"accepted": false, "reason": "source_snapshot_invalid"}
	_advancing = true
	entry["transferring"] = true
	var pending: Array[String] = []
	for request in _queue:
		if request["entity_id"] == entity_id:
			pending.append(request["request_id"])
	for request_id in pending:
		cancel_transfer(request_id)
	entry["adapter"].retire()
	_entities.erase(entity_id)
	_retired_generations[entity_id] = expected_generation
	retired["generation"] = expected_generation + 1
	retired["physics_domain"] = "none"
	_advancing = false
	return {"accepted": true, "status": "retired", "entity_id": entity_id,
		"generation": retired["generation"], "record": retired}

func current_body(entity_id: String) -> Node:
	if not _entities.has(entity_id):
		return null
	var adapter = _entities[entity_id]["adapter"]
	return adapter.body if adapter.valid() else null

func snapshot(entity_id: String) -> Dictionary:
	if not _entities.has(entity_id):
		return {}
	var entry: Dictionary = _entities[entity_id]
	if entry["transferring"]:
		return entry["record"].duplicate(true)
	var captured: Dictionary = entry["adapter"].capture(entry["record"])
	return captured.duplicate(true)

func active_authorities(entity_id: String) -> int:
	if not _entities.has(entity_id):
		return 0
	return 1 if _entities[entity_id]["adapter"].active() else 0

func accept_command(envelope: Dictionary) -> Dictionary:
	for key in ["entity_id", "generation", "sequence", "tick"]:
		if not envelope.has(key):
			return {"accepted": false, "reason": "incomplete_command"}
	if not envelope["entity_id"] is String or not envelope["generation"] is int:
		return {"accepted": false, "reason": "invalid_command_identity"}
	var id: String = str(envelope["entity_id"])
	if not _entities.has(id):
		return {"accepted": false, "reason": "unknown_entity"}
	var entry: Dictionary = _entities[id]
	if entry["transferring"]:
		return {"accepted": false, "reason": "ownership_in_transaction"}
	if envelope["generation"] != entry["record"]["generation"]:
		return {"accepted": false, "reason": "stale_generation"}
	if not envelope["sequence"] is int or int(envelope["sequence"]) <= int(entry["last_sequence"]):
		return {"accepted": false, "reason": "stale_or_duplicate_sequence"}
	if not envelope["tick"] is int or int(envelope["tick"]) != _tick:
		return {"accepted": false, "reason": "command_not_for_current_fixed_tick"}
	entry["last_sequence"] = envelope["sequence"]
	return {"accepted": true, "generation": entry["record"]["generation"], "tick": _tick}

func _validate_request(request: Dictionary, queuing: bool) -> String:
	for key in ["request_id", "entity_id", "expected_generation", "source_domain",
		"destination_domain", "target_sector_id", "requested_tick"]:
		if not request.has(key):
			return "missing_" + key
	for key in ["request_id", "entity_id", "target_sector_id"]:
		if not request[key] is String or String(request[key]).is_empty():
			return "invalid_" + key
	if not request["expected_generation"] is int or not request["requested_tick"] is int:
		return "invalid_request_generation_or_tick"
	if not _entities.has(request["entity_id"]):
		return "unknown_entity"
	var entry: Dictionary = _entities[request["entity_id"]]
	var record: Dictionary = entry["record"]
	if entry["transferring"]:
		return "ownership_in_transaction"
	if request["expected_generation"] != record["generation"]:
		return "stale_generation"
	if int(record["generation"]) >= U.MAX_PERSISTED_INTEGER:
		return "generation_exhausted"
	if request["source_domain"] != record["physics_domain"]:
		return "source_owner_mismatch"
	if request["destination_domain"] not in ["2d", "3d"]:
		return "invalid_destination_domain"
	if request["source_domain"] == request["destination_domain"]:
		return "same_domain_transfer"
	if not _domains.has(request["destination_domain"]) or not _domains[request["destination_domain"]]["available"]:
		return "destination_unavailable"
	if not _frames.has(request["target_sector_id"]):
		return "destination_frame_unregistered"
	if request.get("source_frame_id", record["sector_id"]) != record["sector_id"]:
		return "source_frame_mismatch"
	if request.get("destination_frame_id", request["target_sector_id"]) != request["target_sector_id"]:
		return "destination_frame_mismatch"
	if queuing and int(request["requested_tick"]) < _tick:
		return "request_tick_in_past"
	if not entry["adapter"].valid():
		return "source_body_retired"
	if not _host_axes_valid(_domains[record["physics_domain"]]["host"]):
		return "source_host_axes_changed"
	return ""

func request_transfer(request: Dictionary) -> Dictionary:
	if not U.json_safe(request):
		var sanitized: Dictionary = {}
		for key in ["request_id", "entity_id", "source_domain", "destination_domain"]:
			sanitized[key] = request[key] if request.get(key) is String else ""
		return _record_receipt(sanitized, "rejected", "nonjson_transfer_request")
	var copy: Dictionary = request.duplicate(true)
	var id: String = str(copy.get("request_id", ""))
	if not id.is_empty() and _request_ids.has(id):
		return _record_receipt(copy, "rejected", "duplicate_request")
	var reason: String = _validate_request(copy, true)
	if not reason.is_empty():
		return _record_receipt(copy, "rejected", reason)
	_sequence += 1
	copy["_queue_sequence"] = _sequence
	_queue.append(copy)
	_request_ids[id] = "queued"
	return {"accepted": true, "status": "queued", "request_id": id, "tick": _tick}

func cancel_transfer(request_id: String) -> Dictionary:
	for index in range(_queue.size()):
		if _queue[index]["request_id"] == request_id:
			var request: Dictionary = _queue[index]
			_queue.remove_at(index)
			return _record_receipt(request, "cancelled", "cancelled_before_commit")
	return {"accepted": false, "status": "rejected", "request_id": request_id, "reason": "request_not_pending"}

func receipts() -> Array[Dictionary]:
	return _receipts.duplicate(true)

func advance_fixed_tick(tick: Variant) -> Array[Dictionary]:
	if not tick is int or tick < 0:
		return []
	if _advancing or tick <= _tick:
		return []
	_advancing = true
	_tick = tick
	var due: Array[Dictionary] = []
	var future: Array[Dictionary] = []
	for request in _queue:
		if int(request["requested_tick"]) <= tick:
			due.append(request)
		else:
			future.append(request)
	_queue = future
	due.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["requested_tick"] == b["requested_tick"]:
			return a["_queue_sequence"] < b["_queue_sequence"]
		return a["requested_tick"] < b["requested_tick"])
	var completed: Array[Dictionary] = []
	for request in due:
		completed.append(_execute(request))
	_advancing = false
	return completed

func _record_receipt(request: Dictionary, status: String, reason: String, detail: Dictionary = {}) -> Dictionary:
	var id: String = str(request.get("entity_id", ""))
	var generation: int = -1
	if _entities.has(id):
		generation = int(_entities[id]["record"]["generation"])
	var result: Dictionary = {
		"schema_version": 1, "request_id": request.get("request_id", ""), "entity_id": id,
		"accepted": status == "committed", "status": status, "reason": reason,
		"generation": generation, "tick": _tick,
		"source_domain": request.get("source_domain", ""), "destination_domain": request.get("destination_domain", ""),
	}
	result.merge(detail.duplicate(true), true)
	if reason != "duplicate_request" and not str(result["request_id"]).is_empty():
		_request_ids[result["request_id"]] = status
	_receipts.append(result.duplicate(true))
	transfer_completed.emit(result.duplicate(true))
	return result

func _planar_capture(record: Dictionary, request: Dictionary, frame: Dictionary) -> Dictionary:
	var p: Vector3 = U.vector3(record["pose_m"]["position_xyz"])
	var q: Quaternion = U.quaternion(record["pose_m"]["quaternion_xyzw"])
	var v: Vector3 = U.vector3(record["linear_velocity_m_s"])
	var w: Vector3 = U.vector3(record["angular_velocity_rad_s"])
	if absf(q.x) + absf(q.y) > 0.00001:
		return {"accepted": false, "reason": "orientation_requires_alignment"}
	var policy: String = str(request.get("capture_policy", "reject"))
	if policy not in ["reject", "bounded_docking_capture"]:
		return {"accepted": false, "reason": "unknown_capture_policy"}
	var anchor_id: String = str(request.get("capture_anchor_id", ""))
	if policy == "reject":
		if absf(p.z) > U.PLANAR_EPSILON or absf(v.z) > U.PLANAR_EPSILON or Vector2(w.x, w.y).length() > U.PLANAR_EPSILON:
			return {"accepted": false, "reason": "out_of_plane_state_requires_capture"}
	else:
		if not _anchors.has(anchor_id) or _anchors[anchor_id]["sector_id"] != request["target_sector_id"]:
			return {"accepted": false, "reason": "capture_anchor_unavailable"}
		for key in ["capture_max_offset_m", "capture_max_speed_m_s", "capture_max_spin_rad_s"]:
			var number: Variant = request.get(key, 0.25 if key == "capture_max_offset_m" else (3.0 if key == "capture_max_speed_m_s" else 2.0))
			if not (number is int or number is float) or not is_finite(float(number)) or float(number) <= 0.0:
				return {"accepted": false, "reason": "invalid_capture_limit"}
		var anchor: Dictionary = _anchors[anchor_id]
		if p.distance_to(anchor["position_m"]) > float(anchor["radius_m"]):
			return {"accepted": false, "reason": "outside_capture_anchor"}
		if absf(p.z) > float(request.get("capture_max_offset_m", 0.25)):
			return {"accepted": false, "reason": "capture_offset_exceeded"}
		if absf(v.z) > float(request.get("capture_max_speed_m_s", 3.0)):
			return {"accepted": false, "reason": "capture_speed_exceeded"}
		if Vector2(w.x, w.y).length() > float(request.get("capture_max_spin_rad_s", 2.0)):
			return {"accepted": false, "reason": "capture_spin_exceeded"}
	var physical: Dictionary = record["state"].get("physical_inertia", {})
	var diagonal: Vector3 = U.vector3(physical.get("diagonal_kg_m2", [0.0, 0.0, 0.0]))
	if minf(diagonal.x, minf(diagonal.y, diagonal.z)) <= 0.0:
		return {"accepted": false, "reason": "capture_requires_measured_positive_inertia"}
	var projected: Dictionary = record.duplicate(true)
	var yaw: float = 2.0 * atan2(q.z, q.w)
	projected["pose_m"] = {
		"position_xyz": [p.x, p.y, 0.0],
		"quaternion_xyzw": U.array4(Quaternion(Vector3(0, 0, 1), yaw)),
	}
	projected["linear_velocity_m_s"] = [v.x, v.y, 0.0]
	projected["angular_velocity_rad_s"] = [0.0, 0.0, w.z]
	var before: Dictionary = FRAME.world_state(record, frame)
	var after: Dictionary = FRAME.world_state(projected, frame)
	var mass: float = float(record["mass_kg"])
	var velocity_before: Vector3 = before["velocity_m_s"]
	var velocity_after: Vector3 = after["velocity_m_s"]
	var angular_before: Vector3 = before["angular_velocity_rad_s"]
	var angular_after: Vector3 = after["angular_velocity_rad_s"]
	var frame_transform: Transform3D = frame["transform"]
	var inertia_before: Basis = frame_transform.basis * FRAME.inertia_in_frame(record) * frame_transform.basis.transposed()
	var inertia_after: Basis = frame_transform.basis * FRAME.inertia_in_frame(projected) * frame_transform.basis.transposed()
	var impulse: Vector3 = mass * (velocity_after - velocity_before)
	var angular_impulse: Vector3 = inertia_after * angular_after - inertia_before * angular_before
	var local_v_after := Vector3(v.x, v.y, 0.0)
	var local_w_after := Vector3(0.0, 0.0, w.z)
	var dissipated: float = 0.5 * mass * (v.length_squared() - local_v_after.length_squared())
	dissipated += 0.5 * (w.dot(FRAME.inertia_in_frame(record) * w)
		- local_w_after.dot(FRAME.inertia_in_frame(projected) * local_w_after))
	var world_before: float = 0.5 * mass * velocity_before.length_squared() + 0.5 * angular_before.dot(inertia_before * angular_before)
	var world_after: float = 0.5 * mass * velocity_after.length_squared() + 0.5 * angular_after.dot(inertia_after * angular_after)
	var supplied: float = world_after - world_before + dissipated
	var reaction_torque: Vector3 = -angular_impulse
	if policy == "bounded_docking_capture":
		var anchor: Dictionary = _anchors[anchor_id]
		var world_anchor: Vector3 = frame_transform * Vector3(anchor["position_m"])
		# The guide also changes the lever arm. Account for the complete orbital
		# angular momentum difference; final_arm.cross(impulse) alone omits
		# (position_after - position_before).cross(momentum_before).
		var arm_before: Vector3 = Vector3(before["position_m"]) - world_anchor
		var arm_after: Vector3 = Vector3(after["position_m"]) - world_anchor
		var orbital_before: Vector3 = arm_before.cross(mass * velocity_before)
		var orbital_after: Vector3 = arm_after.cross(mass * velocity_after)
		reaction_torque -= orbital_after - orbital_before
		if impulse.length() > float(anchor["max_impulse_ns"]) or reaction_torque.length() > float(anchor["max_angular_impulse_nms"]):
			return {"accepted": false, "reason": "capture_impulse_budget_exceeded"}
		if dissipated < -0.00001 or absf(dissipated) + absf(supplied) > float(anchor["max_energy_j"]):
			return {"accepted": false, "reason": "capture_energy_budget_exceeded"}
	return {
		"accepted": true, "record": projected, "anchor_id": anchor_id if policy == "bounded_docking_capture" else "",
		"capture": {
			"policy": policy, "impulse_world_ns": U.array3(impulse),
			"angular_impulse_world_nms": U.array3(angular_impulse),
			"reaction_angular_impulse_about_anchor_nms": U.array3(reaction_torque),
			"position_correction_m": [0.0, 0.0, -p.z], "dissipated_energy_j": maxf(0.0, dissipated),
			"station_work_supplied_j": supplied, "world_energy_before_j": world_before, "world_energy_after_j": world_after,
			"plane_roundoff_tolerance": U.PLANAR_EPSILON,
		},
	}

func _execute(request: Dictionary) -> Dictionary:
	var reason: String = _validate_request(request, false)
	if not reason.is_empty():
		return _record_receipt(request, "rejected", reason)
	var id: String = request["entity_id"]
	var entry: Dictionary = _entities[id]
	var source_adapter = entry["adapter"]
	var admission: Dictionary = source_adapter.transfer_admission(request["destination_domain"])
	if not admission["accepted"]:
		return _record_receipt(request, "rejected", admission["reason"])
	var source: Dictionary = source_adapter.capture(entry["record"])
	if source.is_empty() or not U.record_error(source).is_empty():
		return _record_receipt(request, "rejected", "source_snapshot_invalid")
	if not source["state"].get("constraint_ids", []).is_empty():
		return _record_receipt(request, "rejected", "source_constraints_not_released")
	var source_frame: Dictionary = _frames[source["sector_id"]]
	var target_frame: Dictionary = _frames[request["target_sector_id"]]
	var converted: Dictionary = FRAME.convert(source, source_frame, target_frame, request["target_sector_id"])
	var capture: Dictionary = {}
	var anchor_id: String = ""
	if request["destination_domain"] == "2d":
		var capture_result: Dictionary = _planar_capture(converted, request, target_frame)
		if not capture_result["accepted"]:
			return _record_receipt(request, "rejected", capture_result["reason"], {"source_state": source})
		converted = capture_result["record"]
		capture = capture_result["capture"]
		anchor_id = capture_result["anchor_id"]
	converted["physics_domain"] = request["destination_domain"]
	converted["generation"] = int(source["generation"]) + 1
	reason = U.record_error(converted)
	if not reason.is_empty():
		return _record_receipt(request, "rejected", "converted_" + reason)
	var destination: Dictionary = _domains[request["destination_domain"]]
	var host: Node = destination["host"]
	if not is_instance_valid(host) or not host.is_inside_tree():
		return _record_receipt(request, "rejected", "destination_host_retired")
	if not _host_axes_valid(host):
		return _record_receipt(request, "rejected", "destination_host_axes_changed")
	entry["transferring"] = true
	# A factory has no permission to return an existing/owned live body.
	var constructed: Variant = destination["factory"].call(converted.duplicate(true))
	if not constructed is Node:
		entry["transferring"] = false
		return _record_receipt(request, "rolled_back", "destination_construction_failed", {"source_state": source})
	var body: Node = constructed
	if body.get_parent() != null:
		entry["transferring"] = false
		return _record_receipt(request, "rolled_back", "factory_returned_live_body", {"source_state": source})
	var staged = ADAPTER.new(body, request["destination_domain"])
	if not staged.valid():
		body.queue_free()
		entry["transferring"] = false
		return _record_receipt(request, "rolled_back", "destination_body_type_mismatch", {"source_state": source})
	if not staged.stage_in_host(host):
		staged.retire()
		entry["transferring"] = false
		return _record_receipt(request, "rolled_back", "destination_staging_failed", {"source_state": source})
	if not staged.apply_record(converted):
		staged.retire()
		entry["transferring"] = false
		return _record_receipt(request, "rolled_back", "destination_state_refused", {"source_state": source})
	# No await, signal, or physics step separates source retirement and publication.
	if not source_adapter.set_authority(false):
		staged.retire()
		source_adapter.apply_record(source)
		source_adapter.set_authority(true)
		entry["transferring"] = false
		return _record_receipt(request, "rolled_back", "source_freeze_failed", {"source_state": source})
	if not staged.set_authority(true):
		staged.retire()
		source_adapter.apply_record(source)
		source_adapter.set_authority(true)
		entry["transferring"] = false
		return _record_receipt(request, "rolled_back", "destination_activation_failed", {"source_state": source})
	var committed: Dictionary = staged.capture(converted)
	if committed.is_empty() or not U.record_error(committed).is_empty():
		staged.retire()
		source_adapter.apply_record(source)
		source_adapter.set_authority(true)
		entry["transferring"] = false
		return _record_receipt(request, "rolled_back", "destination_snapshot_invalid", {"source_state": source})
	entry["record"] = committed
	entry["adapter"] = staged
	entry["transferring"] = false
	source_adapter.retire()
	if not anchor_id.is_empty():
		var anchor: Dictionary = _anchors[anchor_id]
		anchor["impulse_received_ns"] -= U.vector3(capture["impulse_world_ns"])
		anchor["angular_impulse_received_nms"] += U.vector3(capture["reaction_angular_impulse_about_anchor_nms"])
		anchor["heat_received_j"] += float(capture["dissipated_energy_j"])
		anchor["work_supplied_j"] += float(capture["station_work_supplied_j"])
		anchor["captures"] += 1
	ownership_changed.emit(id, committed["generation"], committed["physics_domain"], body)
	return _record_receipt(request, "committed", "ownership_transferred", {
		"source_state": source, "destination_state": committed,
		"source_frame": FRAME.serializable(source_frame), "destination_frame": FRAME.serializable(target_frame),
		"capture": capture, "capture_anchor_id": anchor_id,
		"units": {"canonical_length": "m", "canvas_pixels_per_metre": U.PIXELS_PER_METRE, "mass": "kg", "angular": "rad"},
	})
