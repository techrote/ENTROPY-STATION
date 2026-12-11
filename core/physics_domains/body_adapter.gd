extends RefCounted
## Wraps a real Godot rigid body without forcing actor/ship controller inheritance.
## Runtime handles stay here; entity records contain only JSON-compatible SI data.

const U = preload("res://core/physics_domains/physical_units.gd")
var body: Node
var domain: String
var _layer: int = 1
var _mask: int = 1
var _process_mode: int = Node.PROCESS_MODE_INHERIT

func _init(value: Node, dimension: String) -> void:
	body = value
	domain = dimension
	if valid():
		_layer = int(body.get("collision_layer"))
		_mask = int(body.get("collision_mask"))
		_process_mode = body.process_mode

func stage_in_host(host: Node) -> bool:
	# There is no solve/await between insertion and the post-ready fence. Keep the
	# configured channels until _ready has run, then retain its actual settings.
	if not valid() or body.get_parent() != null or not is_instance_valid(host):
		return false
	body.set("freeze", true)
	body.process_mode = Node.PROCESS_MODE_DISABLED
	body.set_physics_process(false)
	body.set_meta("physical_authority", false)
	if _has_property("visible"):
		body.set("visible", false)
	host.add_child(body)
	if not valid():
		return false
	_layer = int(body.get("collision_layer"))
	_mask = int(body.get("collision_mask"))
	if body.process_mode != Node.PROCESS_MODE_DISABLED:
		_process_mode = body.process_mode
	return set_authority(false)

func valid() -> bool:
	return is_instance_valid(body) and not body.is_queued_for_deletion() and (
		(domain == "2d" and body is RigidBody2D) or (domain == "3d" and body is RigidBody3D)
	)

func _has_property(key: String) -> bool:
	for property in body.get_property_list():
		if String(property["name"]) == key:
			return true
	return false

func transfer_admission(destination: String) -> Dictionary:
	if not valid():
		return {"accepted": false, "reason": "source_body_retired"}
	if body.has_method("domain_transfer_admission"):
		var response: Variant = body.call("domain_transfer_admission", destination)
		if not response is Dictionary or not response.get("accepted") is bool:
			return {"accepted": false, "reason": "invalid_source_transfer_admission"}
		var reason: Variant = response.get("reason", "")
		if not reason is String or String(reason).length() > 128:
			return {"accepted": false, "reason": "invalid_source_transfer_admission"}
		if response["accepted"]:
			return {"accepted": true, "reason": ""}
		return {"accepted": false, "reason": reason if not String(reason).is_empty() else "source_adapter_refused_transfer"}
	if body.has_method("can_transfer_domain"):
		var response: Variant = body.call("can_transfer_domain", destination)
		return {"accepted": response is bool and response, "reason": "source_adapter_refused_transfer"}
	return {"accepted": not bool(body.get_meta("physical_constraints_active", false)),
		"reason": "source_adapter_refused_transfer"}

func can_transfer(destination: String) -> bool:
	return transfer_admission(destination)["accepted"]

func _inertia() -> Dictionary:
	if domain == "2d":
		var value: float = float(body.get("inertia")) / (U.PIXELS_PER_METRE * U.PIXELS_PER_METRE)
		var source: String = "explicit_body"
		if value <= 0.0 and body.is_inside_tree():
			var direct: PhysicsDirectBodyState2D = PhysicsServer2D.body_get_direct_state(body.call("get_rid"))
			if direct != null and direct.inverse_inertia > 0.0:
				value = 1.0 / direct.inverse_inertia / (U.PIXELS_PER_METRE * U.PIXELS_PER_METRE)
				source = "actual_server"
		return {"diagonal_kg_m2": [0.0, 0.0, value], "planar_z_kg_m2": value, "source": source}
	var diagonal: Vector3 = body.get("inertia")
	var source: String = "explicit_body"
	if minf(diagonal.x, minf(diagonal.y, diagonal.z)) <= 0.0 and body.is_inside_tree():
		var direct: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(body.call("get_rid"))
		if direct != null:
			var inverse: Vector3 = direct.inverse_inertia
			if minf(inverse.x, minf(inverse.y, inverse.z)) > 0.0:
				diagonal = Vector3(1.0 / inverse.x, 1.0 / inverse.y, 1.0 / inverse.z)
				source = "actual_server_principal_axes"
	return {"diagonal_kg_m2": U.array3(diagonal), "planar_z_kg_m2": diagonal.z, "source": source}

func _capture_observations(inertia: Dictionary) -> Dictionary:
	# This optional hook owns exactly two derived physical fields. It cannot
	# replace persistent inventory, damage, equipment, adapter state or identity.
	var observed: Variant = body.call("export_physical_observations")
	if not observed is Dictionary or not U.json_safe(observed):
		return {}
	if observed.size() != 2 or not observed.has("physical_geometry") or not observed.has("physical_inertia_kg_m2"):
		return {}
	if not observed["physical_geometry"] is Dictionary or observed["physical_geometry"].is_empty():
		return {}
	var diagonal: Variant = observed["physical_inertia_kg_m2"]
	if not U.numeric_array(diagonal, 3):
		return {}
	for axis in range(3):
		var value: float = float(diagonal[axis])
		if domain == "2d" and axis < 2:
			if value != 0.0:
				return {}
			continue
		var expected: float = float(inertia["diagonal_kg_m2"][axis])
		if not U.native_positive_scalar(value) or absf(value - expected) > maxf(absf(expected), 0.000001) * 0.00000095367431640625:
			return {}
	return observed.duplicate(true)

func capture(record: Dictionary) -> Dictionary:
	if not valid():
		return {}
	var result: Dictionary = record.duplicate(true)
	if domain == "2d":
		var p: Vector3 = U.from_canvas(body.get("position"))
		var q := Quaternion(Vector3(0, 0, 1), -float(body.get("rotation")))
		result["pose_m"] = {"position_xyz": U.array3(p), "quaternion_xyzw": U.array4(q)}
		result["linear_velocity_m_s"] = U.array3(U.from_canvas(body.get("linear_velocity")))
		result["angular_velocity_rad_s"] = [0.0, 0.0, -float(body.get("angular_velocity"))]
	else:
		var transform: Transform3D = body.get("transform")
		result["pose_m"] = {
			"position_xyz": U.array3(transform.origin),
			"quaternion_xyzw": U.array4(transform.basis.get_rotation_quaternion().normalized()),
		}
		result["linear_velocity_m_s"] = U.array3(body.get("linear_velocity"))
		result["angular_velocity_rad_s"] = U.array3(body.get("angular_velocity"))
	result["mass_kg"] = float(body.get("mass"))
	var inertia: Dictionary = _inertia()
	# Preserve a previously carried volumetric mass model while observing planar Izz.
	if domain == "2d":
		var carried: Dictionary = result["state"].get("physical_inertia", {})
		var diagonal: Array = carried.get("diagonal_kg_m2", [0.0, 0.0, 0.0]).duplicate()
		diagonal[2] = inertia["planar_z_kg_m2"]
		inertia["diagonal_kg_m2"] = diagonal
	result["state"]["physical_inertia"] = inertia
	if body.has_method("export_physical_observations"):
		var observed: Dictionary = _capture_observations(inertia)
		if observed.is_empty():
			return {}
		for key in ["physical_geometry", "physical_inertia_kg_m2"]:
			result["state"][key] = observed[key].duplicate(true)
	if body.has_method("export_physical_state"):
		var exported: Variant = body.call("export_physical_state")
		if not exported is Dictionary or not U.json_safe(exported):
			return {}
		result["state"]["adapter"] = exported.duplicate(true)
	return result

func apply_record(record: Dictionary) -> bool:
	record = U.normalized_record(record)
	if record.is_empty() or not valid():
		return false
	if body.has_method("validate_physical_record"):
		var admitted: Variant = body.call("validate_physical_record", record.duplicate(true))
		if not admitted is bool or not admitted:
			return false
	if body.has_method("import_physical_state") and record["state"].has("adapter"):
		var imported: Variant = body.call("import_physical_state", record["state"].get("adapter", {}).duplicate(true))
		if imported is bool and not imported:
			return false
	if not valid():
		return false
	for key in ["entity_id", "generation", "sector_id"]:
		if _has_property(key):
			body.set(key, record[key])
	var p: Vector3 = U.vector3(record["pose_m"]["position_xyz"])
	var q: Quaternion = U.quaternion(record["pose_m"]["quaternion_xyzw"])
	var v: Vector3 = U.vector3(record["linear_velocity_m_s"])
	var w: Vector3 = U.vector3(record["angular_velocity_rad_s"])
	body.set("mass", float(record["mass_kg"]))
	var physical: Dictionary = record["state"].get("physical_inertia", {})
	var inertia: Vector3 = U.vector3(physical.get("diagonal_kg_m2", [0.0, 0.0, 0.0]))
	if domain == "2d":
		body.set("position", U.to_canvas(p))
		body.set("rotation", -2.0 * atan2(q.z, q.w))
		body.set("linear_velocity", U.to_canvas(v))
		body.set("angular_velocity", -w.z)
		if inertia.z > 0.0:
			body.set("inertia", inertia.z * U.PIXELS_PER_METRE * U.PIXELS_PER_METRE)
	else:
		body.set("transform", Transform3D(Basis(q), p))
		body.set("linear_velocity", v)
		body.set("angular_velocity", w)
		if inertia.z > 0.0:
			var target: Vector3 = body.get("inertia")
			if inertia.x <= 0.0:
				inertia.x = target.x
			if inertia.y <= 0.0:
				inertia.y = target.y
			if minf(inertia.x, minf(inertia.y, inertia.z)) <= 0.0:
				return false
			body.set("inertia", inertia)
	# Node transform setters may defer their server notification until the next
	# tree flush. Publish the final canonical pose before ownership or a caller
	# can issue a same-tick impulse. This does not reset or override COM policy.
	if body.is_inside_tree():
		body.call("force_update_transform")
	return true

func set_authority(enabled: bool) -> bool:
	if not valid():
		return false
	body.set("freeze", not enabled)
	body.set("collision_layer", _layer if enabled else 0)
	body.set("collision_mask", _mask if enabled else 0)
	body.process_mode = _process_mode if enabled else Node.PROCESS_MODE_DISABLED
	body.set_physics_process(enabled)
	if _has_property("visible"):
		body.set("visible", enabled)
	body.set_meta("physical_authority", enabled)
	if body.has_method("set_physics_authority"):
		var response: Variant = body.call("set_physics_authority", enabled)
		if response is bool and not response:
			return false
	return valid()

func active() -> bool:
	return valid() and bool(body.get_meta("physical_authority", false))

func retire() -> void:
	if not valid():
		return
	set_authority(false)
	var parent: Node = body.get_parent()
	if parent != null:
		parent.remove_child(body)
	body.queue_free()
