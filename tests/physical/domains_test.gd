extends SceneTree
## Transaction, conservation, rotating-frame and real-body lifecycle qualification.

const COORDINATOR = preload("res://core/physics_domains/domain_coordinator.gd")
const FRAME = preload("res://core/physics_domains/reference_frame.gd")
const U = preload("res://core/physics_domains/physical_units.gd")
const BACKEND = preload("res://core/physics_domains/backend_identity.gd")

class Refusing3D:
	extends RigidBody3D
	var refuse_activation: bool = true
	func set_physics_authority(enabled: bool) -> bool:
		return not (enabled and refuse_activation)

class RecordValidating3D:
	extends RigidBody3D
	func validate_physical_record(value: Dictionary) -> bool:
		return float(value.get("mass_kg", 0.0)) == 4.0

class ReadyChannels3D:
	extends RigidBody3D
	func _ready() -> void:
		collision_layer = 32
		collision_mask = 32

class FreezeRefusing2D:
	extends RigidBody2D
	var refuse_freeze: bool = false
	func set_physics_authority(enabled: bool) -> bool:
		return enabled or not refuse_freeze

class Admission2D:
	extends RigidBody2D
	var admission: Variant = {"accepted": true}
	var requested_domain: String = ""
	func domain_transfer_admission(destination: String) -> Variant:
		requested_domain = destination
		return admission
	func can_transfer_domain(_destination: String) -> bool:
		return true # Structured refusal must take precedence over the legacy hook.

class Observing2D:
	extends RigidBody2D
	func export_physical_observations() -> Dictionary:
		return {"physical_geometry": {"kind": "circle", "radius_m": 0.4},
			"physical_inertia_kg_m2": [0.0, 0.0, inertia / 4096.0]}

class Observing3D:
	extends RigidBody3D
	var override_observations: bool = false
	var observed: Variant = null
	func export_physical_observations() -> Variant:
		if override_observations:
			return observed
		return {"physical_geometry": {"kind": "sphere", "radius_m": 0.4},
			"physical_inertia_kg_m2": [inertia.x, inertia.y, inertia.z]}

var checks: int = 0
var failures: int = 0
var rows: Array[Dictionary] = []
var metrics: Dictionary = {}
var coordinator: Node
var host2: Node2D
var host3: Node3D
var factory_mode: String = "normal"
var factory_calls_3d: int = 0
var factory_calls_2d: int = 0
var serial: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String, measured: Variant = null, expected: Variant = null) -> void:
	checks += 1
	rows.append({"case": label, "pass": ok, "measured": measured, "expected": expected})
	if not ok:
		failures += 1
		push_error("ES domain: " + label + " measured=" + str(measured))

func record(domain: String = "2d") -> Dictionary:
	return {
		"schema_version": 1, "entity_id": "test:astronaut", "sector_id": "interior" if domain == "2d" else "exterior",
		"kind": "astronaut", "physics_domain": domain, "generation": 0,
		"pose_m": {"position_xyz": [1.0, 2.0, 0.0], "quaternion_xyzw": U.array4(Quaternion(Vector3(0, 0, 1), 0.25))},
		"linear_velocity_m_s": [2.0, -0.5, 0.0], "angular_velocity_rad_s": [0.0, 0.0, 0.3], "mass_kg": 4.0,
		"state": {"equipment_ids": ["suit:17", "tether:21"], "inventory_ids": ["sample:9"], "damage_id": "damage:3"},
	}

func make2(value: Dictionary) -> Node:
	factory_calls_2d += 1
	if factory_mode == "null":
		return null
	if factory_mode == "wrong_type":
		return Node2D.new()
	var body: RigidBody2D = Observing2D.new() if factory_mode == "observations" else (FreezeRefusing2D.new() if factory_mode == "refuse_freeze" else (Admission2D.new() if factory_mode == "admission" else RigidBody2D.new()))
	body.mass = value["mass_kg"]
	body.inertia = 2.0 * 64.0 * 64.0
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.can_sleep = false
	body.collision_layer = 0
	body.collision_mask = 0
	var node := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 0.4 * 64.0
	node.shape = shape
	body.add_child(node)
	return body

func make3(value: Dictionary) -> Node:
	factory_calls_3d += 1
	if factory_mode == "null":
		return null
	if factory_mode == "wrong_type":
		return Node3D.new()
	var body: RigidBody3D = Observing3D.new() if factory_mode == "observations" else (Refusing3D.new() if factory_mode == "refuse_activation" else (ReadyChannels3D.new() if factory_mode == "ready_channels" else (RecordValidating3D.new() if factory_mode == "validate_record" else RigidBody3D.new())))
	body.mass = value["mass_kg"]
	body.inertia = Vector3(1.5, 1.5, 2.0)
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.can_sleep = false
	body.collision_layer = 0
	body.collision_mask = 0
	var node := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.4
	node.shape = shape
	body.add_child(node)
	return body

func request(destination: String, generation: int) -> Dictionary:
	serial += 1
	return {
		"request_id": "transfer:" + str(serial), "entity_id": "test:astronaut", "expected_generation": generation,
		"source_domain": "3d" if destination == "2d" else "2d", "destination_domain": destination,
		"target_sector_id": "interior" if destination == "2d" else "exterior",
		"requested_tick": Engine.get_physics_frames() + 1, "capture_policy": "reject",
	}

func advance() -> Array:
	await physics_frame
	return coordinator.advance_fixed_tick(Engine.get_physics_frames())

func active_nodes() -> int:
	var count: int = 0
	for host in [host2, host3]:
		for child in host.get_children():
			if child.get_meta("physical_authority", false):
				count += 1
	return count


func numeric_admission_boundaries() -> void:
	for dimension in ["2d", "3d"]:
		var invalid: Dictionary = record(dimension)
		invalid["pose_m"]["position_xyz"][0] = 1e100
		check(U.record_error(invalid) == "native_position_overflow", dimension + "_finite_json_position_overflow_rejected")
		for key in ["linear_velocity_m_s", "angular_velocity_rad_s"]:
			invalid = record(dimension)
			invalid[key][0] = 1e100
			check(U.record_error(invalid) == "native_velocity_overflow", dimension + "_" + key + "_narrowing_overflow_rejected")
		for mass in [1e100, 1e-100]:
			invalid = record(dimension)
			invalid["mass_kg"] = mass
			check(U.record_error(invalid) == "invalid_mass", dimension + "_native_mass_or_inverse_range_rejected_" + str(mass))
		invalid = record(dimension)
		invalid["state"]["physical_inertia"] = {"diagonal_kg_m2": [1.0, 1.0, 1e100]}
		check(U.record_error(invalid) == "invalid_physical_inertia", dimension + "_native_inertia_overflow_rejected")
	var planar: Dictionary = record()
	planar["pose_m"]["position_xyz"][0] = 1e37
	check(U.record_error(planar) == "canvas_vector_overflow", "canonical_position_must_remain_finite_after_canvas_scale")
	planar = record()
	planar["linear_velocity_m_s"][0] = 1e37
	check(U.record_error(planar) == "canvas_vector_overflow", "canonical_velocity_must_remain_finite_after_canvas_scale")
	planar = record()
	planar["state"]["physical_inertia"] = {"diagonal_kg_m2": [0.0, 0.0, 1e36]}
	check(U.record_error(planar) == "canvas_inertia_overflow", "canonical_inertia_must_remain_finite_after_squared_scale")
	var generation_record: Dictionary = record()
	generation_record["generation"] = U.MAX_PERSISTED_INTEGER
	var decoded: Dictionary = JSON.parse_string(JSON.stringify(generation_record))
	check(U.normalized_record(decoded).get("generation") == U.MAX_PERSISTED_INTEGER, "maximum_safe_generation_json_roundtrip")
	generation_record["generation"] = U.MAX_PERSISTED_INTEGER + 1
	check(U.record_error(generation_record) == "invalid_generation", "unsafe_json_generation_integer_rejected")
	var token_probe = COORDINATOR.new()
	token_probe.advance_fixed_tick(6.0)
	check(token_probe.request_transfer({})["tick"] == -1, "whole_float_tick_does_not_advance_authority_clock")
	token_probe.advance_fixed_tick(6.5)
	check(token_probe.request_transfer({})["tick"] == -1, "fractional_tick_does_not_advance_authority_clock")
	token_probe.advance_fixed_tick(6)
	check(token_probe.request_transfer({})["tick"] == 6, "integer_tick_advances_authority_clock")
	token_probe.free()

func _run() -> void:
	var identity: Dictionary = BACKEND.inspect()
	check(identity["rapier_pair_active"], "actual_both_rapier_backends")
	# Pure coordinate algebra has independent analytic answers.
	var frame_source: Dictionary = FRAME.make(Transform3D.IDENTITY, Vector3(3, 0, 0), Vector3(0, 0, 2))
	var analytic: Dictionary = record()
	analytic["pose_m"]["position_xyz"] = [2.0, 0.0, 0.0]
	analytic["linear_velocity_m_s"] = [1.0, 0.0, 0.0]
	analytic["angular_velocity_rad_s"] = [0.0, 0.0, 0.4]
	var world: Dictionary = FRAME.world_state(analytic, frame_source)
	check(Vector3(world["velocity_m_s"]).distance_to(Vector3(4, 4, 0)) < 0.00001,
		"rotating_frame_includes_omega_cross_r", U.array3(world["velocity_m_s"]), [4, 4, 0])
	check(Vector3(world["angular_velocity_rad_s"]).distance_to(Vector3(0, 0, 2.4)) < 0.00001,
		"rotating_frame_angular_velocity_addition")
	var a: Dictionary = FRAME.make(Transform3D(Basis(Vector3(0, 0, 1), 0.4), Vector3(100, 5, 0)),
		Vector3(3, 1, 0), Vector3(0, 0, 0.5))
	var b: Dictionary = FRAME.make(Transform3D(Basis(Vector3(1, 0, 0), -0.3), Vector3(-10, 3, 1)),
		Vector3(-2, 0, 1), Vector3(0, 0.1, 0))
	var original: Dictionary = record()
	var roundtrip: Dictionary = FRAME.convert(FRAME.convert(original, a, b, "exterior"), b, a, "interior")
	check(U.vector3(roundtrip["pose_m"]["position_xyz"]).distance_to(U.vector3(original["pose_m"]["position_xyz"])) < 0.00003,
		"frame_roundtrip_position")
	check(absf(absf(U.quaternion(roundtrip["pose_m"]["quaternion_xyzw"]).dot(U.quaternion(original["pose_m"]["quaternion_xyzw"]))) - 1.0) < 0.00001,
		"frame_roundtrip_orientation")
	check(U.vector3(roundtrip["linear_velocity_m_s"]).distance_to(U.vector3(original["linear_velocity_m_s"])) < 0.00003,
		"frame_roundtrip_linear_velocity")
	check(U.vector3(roundtrip["angular_velocity_rad_s"]).distance_to(U.vector3(original["angular_velocity_rad_s"])) < 0.00001,
		"frame_roundtrip_angular_velocity")
	check(U.to_canvas(Vector3(1, 1, 0)) == Vector2(64, -64), "explicit_canvas_scale_and_handedness")
	check(U.from_canvas(Vector2(128, -192)).is_equal_approx(Vector3(2, 3, 0)), "canvas_to_canonical_metres")
	var invalid: Dictionary = record()
	invalid["mass_kg"] = NAN
	check(U.record_error(invalid) == "invalid_mass", "nonfinite_mass_rejected")
	invalid = record()
	invalid["state"]["handle"] = root
	check(U.record_error(invalid) == "state_contains_nonfinite_or_runtime_handle", "engine_handles_not_persisted")
	numeric_admission_boundaries()
	if not identity["rapier_pair_active"]:
		finish(identity)
		return
	coordinator = COORDINATOR.new()
	root.add_child(coordinator)
	host2 = Node2D.new()
	host3 = Node3D.new()
	root.add_child(host2)
	root.add_child(host3)
	check(coordinator.register_frame("interior", Transform3D.IDENTITY)["accepted"], "register_planar_frame")
	check(coordinator.register_frame("exterior", Transform3D.IDENTITY)["accepted"], "register_volumetric_frame")
	check(not coordinator.register_frame("bad_scale", Transform3D(Basis.from_scale(Vector3(2, 2, 2)), Vector3.ZERO))["accepted"],
		"scaled_frame_rejected")
	check(not coordinator.register_frame("reflection", Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO))["accepted"],
		"reflected_frame_rejected")
	check(coordinator.register_domain("2d", host2, Callable(self, "make2"))["accepted"], "register_2d_factory")
	check(coordinator.register_domain("3d", host3, Callable(self, "make3"))["accepted"], "register_3d_factory")
	var source: Node = make2(record())
	host2.add_child(source)
	var persisted: Dictionary = JSON.parse_string(JSON.stringify(record()))
	check(coordinator.register_entity(persisted, source)["accepted"], "register_real_body_through_json_roundtrip")
	check(coordinator.snapshot("test:astronaut")["generation"] is int, "persisted_generation_normalized_to_runtime_integer")
	check(not coordinator.register_entity(record(), source)["accepted"], "duplicate_entity_rejected")
	var first: Dictionary = request("3d", 0)
	first["requested_tick"] = Engine.get_physics_frames() + 3
	check(coordinator.request_transfer(first)["status"] == "queued", "transfer_is_staged_not_immediate")
	var early: Array = await advance()
	check(early.is_empty() and active_nodes() == 1 and coordinator.current_body("test:astronaut") == source,
		"future_request_preserves_source_authority")
	await advance()
	var committed: Array = await advance()
	check(committed.size() == 1 and committed[0]["status"] == "committed", "2d_to_3d_real_ownership_commit", committed)
	if committed.is_empty() or committed[0]["status"] != "committed":
		finish(identity)
		return
	var receipt: Dictionary = committed[0]
	check(coordinator.current_body("test:astronaut") is RigidBody3D, "destination_is_actual_rigidbody3d")
	check(coordinator.active_authorities("test:astronaut") == 1 and active_nodes() == 1, "exactly_one_active_body_after_commit")
	check(not source.is_inside_tree(), "source_retired_before_next_solve")
	var state: Dictionary = coordinator.snapshot("test:astronaut")
	check(state["entity_id"] == "test:astronaut" and state["generation"] == 1, "identity_preserved_generation_incremented")
	check(state["state"]["equipment_ids"] == ["suit:17", "tether:21"] and state["state"]["inventory_ids"] == ["sample:9"]
		and state["state"]["damage_id"] == "damage:3", "equipment_inventory_damage_references_preserved")
	check(U.vector3(receipt["source_state"]["linear_velocity_m_s"]).distance_to(U.vector3(receipt["destination_state"]["linear_velocity_m_s"])) < 0.00001,
		"linear_momentum_preserved_without_capture")
	check(absf(receipt["source_state"]["angular_velocity_rad_s"][2] - receipt["destination_state"]["angular_velocity_rad_s"][2]) < 0.00001,
		"planar_spin_preserved")
	check(absf(float(receipt["destination_state"]["state"]["physical_inertia"]["planar_z_kg_m2"]) - 2.0) < 0.00001,
		"planar_mass_inertia_carried_to_3d")
	state["state"]["equipment_ids"].append("invalid:mutation")
	check(coordinator.snapshot("test:astronaut")["state"]["equipment_ids"].size() == 2, "snapshot_is_independent_copy")
	check(coordinator.request_transfer(first)["reason"] == "duplicate_request", "duplicate_transfer_rejected")
	check(coordinator.request_transfer(request("2d", 0))["reason"] == "stale_generation", "stale_generation_transfer_rejected")
	var command: Dictionary = {"entity_id": "test:astronaut", "generation": 0, "sequence": 0, "tick": Engine.get_physics_frames()}
	check(not coordinator.accept_command(command)["accepted"], "stale_mutation_rejected")
	command["generation"] = 1
	check(coordinator.accept_command(command)["accepted"], "current_generation_fixed_tick_command")
	check(not coordinator.accept_command(command)["accepted"], "duplicate_command_sequence_rejected")
	var pending: Dictionary = request("2d", 1)
	coordinator.request_transfer(pending)
	check(coordinator.cancel_transfer(pending["request_id"])["status"] == "cancelled", "queued_transfer_cancelled")
	check((await advance()).is_empty() and active_nodes() == 1, "cancel_retains_single_source_body")
	# Construction failure preserves the exact source owner and its generation.
	var before_rollback: Node = coordinator.current_body("test:astronaut")
	factory_mode = "null"
	coordinator.request_transfer(request("2d", 1))
	var rolled: Array = await advance()
	check(rolled.size() == 1 and rolled[0]["status"] == "rolled_back", "construction_failure_rolls_back")
	check(coordinator.current_body("test:astronaut") == before_rollback and coordinator.snapshot("test:astronaut")["generation"] == 1,
		"rollback_preserves_owner_generation")
	factory_mode = "normal"
	# Off-plane velocity must be captured explicitly; default transfer refuses it.
	var volumetric := coordinator.current_body("test:astronaut") as RigidBody3D
	volumetric.linear_velocity.z = 1.25
	coordinator.request_transfer(request("2d", 1))
	var refused: Array = await advance()
	check(refused.size() == 1 and refused[0]["reason"] == "out_of_plane_state_requires_capture",
		"uncaptured_out_of_plane_momentum_rejected")
	check(active_nodes() == 1 and coordinator.current_body("test:astronaut") == volumetric, "rejected_capture_keeps_source_active")
	coordinator.register_capture_anchor("airlock", "interior", Vector3(3, 2, 0), 5.0, 100.0, 100.0, 500.0)
	var capture_request: Dictionary = request("2d", 1)
	capture_request["capture_policy"] = "bounded_docking_capture"
	capture_request["capture_anchor_id"] = "airlock"
	coordinator.request_transfer(capture_request)
	await physics_frame
	# Witness an impact exactly at the boundary, before this tick is solved.
	volumetric.position = Vector3(3, 2, 0.1)
	volumetric.quaternion = Quaternion(Vector3(0, 0, 1), 0.25)
	volumetric.linear_velocity = Vector3(2, -0.5, 1.25)
	volumetric.angular_velocity = Vector3(0.2, 0.3, 0.4)
	var captured: Array = coordinator.advance_fixed_tick(Engine.get_physics_frames())
	check(captured.size() == 1 and captured[0]["status"] == "committed", "bounded_capture_commits_with_real_body", captured)
	if captured.is_empty() or captured[0]["status"] != "committed":
		finish(identity)
		return
	var detail: Dictionary = captured[0]["capture"]
	var impulse: Vector3 = U.vector3(detail["impulse_world_ns"])
	check(impulse.distance_to(Vector3(0, 0, -5.0)) < 0.00002, "capture_impulse_matches_removed_momentum", detail["impulse_world_ns"])
	var angular_impulse: Vector3 = U.vector3(detail["angular_impulse_world_nms"])
	check(angular_impulse.distance_to(Vector3(-0.3, -0.45, 0)) < 0.00002, "capture_torque_matches_removed_angular_momentum",
		detail["angular_impulse_world_nms"])
	var ledger: Dictionary = coordinator.capture_anchor_ledger("airlock")
	check(U.vector3(ledger["impulse_received_ns"]).is_equal_approx(-impulse), "station_receives_equal_opposite_impulse")
	# About anchor (3,2,0), the guide moves the 4 kg body's origin by -0.1 m
	# along Z while it carries (8,-2,5) kg m/s. Its orbital loss is
	# (0.2,0.8,0), in addition to spin loss (0.3,0.45,0).
	check(U.vector3(ledger["angular_impulse_about_anchor_received_nms"]).distance_to(Vector3(0.5, 1.25, 0.0)) < 0.00003,
		"capture_guide_displacement_accounts_for_orbital_angular_momentum",
		ledger["angular_impulse_about_anchor_received_nms"], [0.5, 1.25, 0.0])
	coordinator.register_capture_anchor("limited_airlock", "interior", Vector3(3, 2, 0), 5.0, 100.0, 1.0, 500.0)
	var budget_request: Dictionary = capture_request.duplicate(true)
	budget_request["capture_anchor_id"] = "limited_airlock"
	var budget_result: Dictionary = coordinator._planar_capture(captured[0]["source_state"], budget_request, FRAME.make(Transform3D.IDENTITY))
	check(budget_result.get("reason") == "capture_impulse_budget_exceeded",
		"capture_budget_includes_guide_orbital_angular_momentum", budget_result)
	check(coordinator.capture_anchor_ledger("limited_airlock")["captures"] == 0, "rejected_capture_does_not_charge_anchor")
	check(float(ledger["heat_received_j"]) > 3.125 and float(ledger["heat_received_j"]) < 3.3,
		"capture_energy_is_recorded_as_heat", ledger["heat_received_j"])
	check(coordinator.current_body("test:astronaut") is RigidBody2D and active_nodes() == 1,
		"captured_body_has_single_planar_authority")
	var planar_before_failure: Node = coordinator.current_body("test:astronaut")
	factory_mode = "refuse_activation"
	coordinator.request_transfer(request("3d", 2))
	var refused_activation: Array = await advance()
	check(refused_activation.size() == 1 and refused_activation[0]["reason"] == "destination_activation_failed",
		"activation_failure_reports_rollback")
	check(coordinator.current_body("test:astronaut") == planar_before_failure and active_nodes() == 1
		and coordinator.snapshot("test:astronaut")["generation"] == 2, "activation_rollback_restores_source")
	factory_mode = "normal"
	var generation: int = 2
	for cycle in range(24):
		for destination in ["3d", "2d"]:
			coordinator.request_transfer(request(destination, generation))
			var next: Array = await advance()
			var ok: bool = next.size() == 1 and next[0]["status"] == "committed"
			check(ok, "repeat_transfer_" + str(cycle) + "_" + destination)
			if not ok:
				finish(identity)
				return
			generation += 1
			check(active_nodes() == 1 and coordinator.snapshot("test:astronaut")["generation"] == generation,
				"repeat_single_authority_" + str(generation))
	await process_frame
	check(host2.get_child_count() == 1 and host3.get_child_count() == 0, "retired_body_nodes_do_not_accumulate")
	generation = await adversarial(generation)
	metrics["successful_transfers"] = generation
	metrics["receipts"] = coordinator.receipts().size()
	metrics["capture_ledger"] = ledger
	metrics["final_state"] = coordinator.snapshot("test:astronaut")
	metrics["evidence_kind"] = "actual_rapier_bodies_headless_functional"
	finish(identity)

func adversarial(generation: int) -> int:
	await physical_observation_checks()
	await pose_publication_checks()
	await transfer_admission_checks()
	# Recovered hardening checks need a fresh run; they do not inherit the lost
	# checkpoint's 181-check observation.
	var guarded_record: Dictionary = record("3d")
	guarded_record["entity_id"] = "test:validation"
	factory_mode = "validate_record"
	var guarded_body := make3(guarded_record) as RigidBody3D
	host3.add_child(guarded_body)
	guarded_record["mass_kg"] = 7.0
	var admission: Dictionary = coordinator.register_entity(guarded_record, guarded_body)
	check(not admission["accepted"], "controller_record_validation_rejects_model_mismatch")
	check(is_equal_approx(guarded_body.mass, 4.0), "record_validation_precedes_native_body_mutation")
	check(guarded_body.freeze and not guarded_body.get_meta("physical_authority", false)
		and coordinator.current_body("test:validation") == null, "failed_initial_admission_fences_body")
	guarded_body.queue_free()
	factory_mode = "normal"
	var invalid: Dictionary = record()
	invalid["generation"] = 1.5
	check(U.record_error(invalid) == "invalid_generation", "fractional_persisted_generation_rejected")
	invalid = record()
	invalid["generation"] = INF
	check(U.record_error(invalid) == "invalid_generation", "nonfinite_persisted_generation_rejected")
	invalid = record()
	invalid["state"]["adapter"] = [1, 2]
	check(U.record_error(invalid) == "invalid_adapter_state", "malformed_adapter_payload_rejected")
	invalid = record()
	invalid["state"]["constraint_ids"] = 5
	check(U.record_error(invalid) == "invalid_constraint_ids", "malformed_constraint_list_rejected")
	invalid = record()
	invalid["state"]["physical_inertia"] = {"diagonal_kg_m2": [1, -2, 3]}
	check(U.record_error(invalid) == "invalid_physical_inertia", "negative_inertia_rejected")
	invalid = record()
	invalid["unexpected_handle"] = root
	check(U.record_error(invalid) == "unknown_entity_field", "unknown_top_level_runtime_handle_rejected")
	invalid = record()
	invalid["pose_m"]["unexpected"] = 1
	check(U.record_error(invalid) == "unknown_pose_field", "unknown_pose_field_rejected")
	var rotating: Dictionary = FRAME.make(Transform3D.IDENTITY, Vector3.ZERO, Vector3(0, 0, 2))
	var acceleration: Vector3 = FRAME.inertial_acceleration(Vector3(2, 0, 0), Vector3(1, 0, 0), rotating, Vector3(1, 0, 0))
	check(acceleration.distance_to(Vector3(7, -4, 0)) < 0.00001, "explicit_centrifugal_coriolis_origin_acceleration", U.array3(acceleration))
	check(not coordinator.register_capture_anchor("airlock", "interior", Vector3.ZERO)["accepted"], "capture_anchor_ledger_cannot_reset")
	check(coordinator.capture_anchor_ledger("airlock")["captures"] == 1, "capture_ledger_preserved_after_duplicate")
	var bad_frame: Dictionary = FRAME.make(Transform3D.IDENTITY)
	bad_frame["linear_velocity"] = "invalid"
	check(FRAME.error(bad_frame) == "invalid_frame_velocity", "frame_velocity_type_rejected")
	var bad_request: Dictionary = request("3d", generation)
	bad_request["unsafe_runtime_handle"] = root
	check(not coordinator.request_transfer(bad_request)["accepted"], "nonjson_request_rejected")

	factory_mode = "ready_channels"
	coordinator.request_transfer(request("3d", generation))
	var result: Array = await advance()
	var committed: bool = result.size() == 1 and result[0]["status"] == "committed"
	check(committed, "ready_configured_destination_commits", result)
	if not committed:
		factory_mode = "normal"
		return generation
	generation += 1
	var ready_body := coordinator.current_body("test:astronaut") as RigidBody3D
	check(ready_body.collision_layer == 32 and ready_body.collision_mask == 32, "ready_collision_channels_preserved")
	await physics_frame
	await process_frame
	var ray := PhysicsRayQueryParameters3D.create(ready_body.global_position - Vector3(1, 0, 0), ready_body.global_position + Vector3(1, 0, 0), 32)
	var hit: Dictionary = ready_body.get_world_3d().direct_space_state.intersect_ray(ray)
	check(hit.get("collider") == ready_body, "ready_channel_actual_server_query")
	host3.position = Vector3(1, 0, 0)
	check(coordinator.request_transfer(request("2d", generation)).get("reason") == "source_host_axes_changed", "translated_source_host_rejected")
	check(not coordinator.register_domain("3d", host3, Callable(self, "make3"))["accepted"], "translated_host_registration_rejected")
	host3.position = Vector3.ZERO
	host2.position = Vector2(64, 0)
	coordinator.request_transfer(request("2d", generation))
	result = await advance()
	check(result.size() == 1 and result[0]["reason"] == "destination_host_axes_changed", "translated_destination_host_rejected")
	host2.position = Vector2.ZERO
	host3.rotation.z = 0.2
	check(coordinator.request_transfer(request("2d", generation)).get("reason") == "source_host_axes_changed", "changed_source_axes_rejected")
	host3.rotation = Vector3.ZERO
	host2.scale = Vector2(2, 2)
	coordinator.request_transfer(request("2d", generation))
	result = await advance()
	check(result.size() == 1 and result[0]["reason"] == "destination_host_axes_changed", "changed_destination_axes_rejected")
	host2.scale = Vector2.ONE
	factory_mode = "normal"
	coordinator.request_transfer(request("2d", generation))
	result = await advance()
	committed = result.size() == 1 and result[0]["status"] == "committed"
	check(committed, "canonical_hosts_restore_transfer", result)
	if not committed:
		return generation
	generation += 1

	var extra_record: Dictionary = record()
	extra_record["entity_id"] = "test:retire"
	extra_record["generation"] = 7
	var body: Node = make2(extra_record)
	host2.add_child(body)
	check(coordinator.register_entity(extra_record, body)["accepted"], "retirement_fixture_registered")
	check(coordinator.retire_entity("test:retire", 7.0).get("reason") == "invalid_generation_token", "whole_float_retirement_token_rejected")
	check(coordinator.retire_entity("test:retire", 7.9).get("reason") == "invalid_generation_token", "fractional_retirement_token_rejected")
	check(coordinator.current_body("test:retire") == body and coordinator.active_authorities("test:retire") == 1, "invalid_retirement_tokens_preserve_live_owner")
	var pending: Dictionary = request("3d", 7)
	pending["entity_id"] = "test:retire"
	pending["requested_tick"] += 10
	coordinator.request_transfer(pending)
	var retired: Dictionary = coordinator.retire_entity("test:retire", 7)
	check(retired["accepted"] and retired["record"]["physics_domain"] == "none" and retired["generation"] == 8, "retirement_preserves_identity_and_advances_generation")
	check(coordinator.current_body("test:retire") == null and not body.is_inside_tree(), "retirement_removes_physical_authority")
	var old_body: Node = make2(extra_record)
	host2.add_child(old_body)
	check(coordinator.register_entity(extra_record, old_body).get("reason") == "retired_generation", "retirement_tombstone_fences_old_generation")
	old_body.queue_free()
	extra_record["generation"] = 8
	var next_body: Node = make2(extra_record)
	host2.add_child(next_body)
	check(coordinator.register_entity(extra_record, next_body)["accepted"], "new_generation_may_register_after_retirement")
	coordinator.retire_entity("test:retire", 8)

	extra_record = record()
	extra_record["entity_id"] = "test:freeze"
	factory_mode = "refuse_freeze"
	var refusing := make2(extra_record) as FreezeRefusing2D
	host2.add_child(refusing)
	check(coordinator.register_entity(extra_record, refusing)["accepted"], "freeze_refusal_fixture_registered")
	refusing.refuse_freeze = true
	factory_mode = "normal"
	var freeze_request: Dictionary = request("3d", 0)
	freeze_request["entity_id"] = "test:freeze"
	coordinator.request_transfer(freeze_request)
	result = await advance()
	check(result.size() == 1 and result[0]["reason"] == "source_freeze_failed", "source_freeze_refusal_reported")
	check(coordinator.current_body("test:freeze") == refusing and not refusing.freeze and coordinator.active_authorities("test:freeze") == 1, "source_freeze_refusal_restores_authority")
	check(coordinator.snapshot("test:freeze")["generation"] == 0, "source_freeze_refusal_preserves_generation")
	refusing.refuse_freeze = false
	coordinator.retire_entity("test:freeze", 0)
	return generation

func physical_observation_checks() -> void:
	var value: Dictionary = record()
	value["entity_id"] = "test:observations"
	value["state"]["physical_geometry"] = {"kind": "stale_source", "radius_m": 99.0}
	value["state"]["physical_inertia_kg_m2"] = [7.0, 8.0, 9.0]
	var original_state: Dictionary = value["state"].duplicate(true)
	factory_mode = "observations"
	var source: Node = make2(value)
	host2.add_child(source)
	check(coordinator.register_entity(value, source)["accepted"], "physical_observation_fixture_registered")
	var planar: Dictionary = coordinator.snapshot(value["entity_id"])
	check(planar["state"]["physical_inertia_kg_m2"] == [0.0, 0.0, 2.0]
		and planar["state"]["physical_geometry"]["kind"] == "circle", "live_planar_observations_replace_stale_derived_fields")
	check(value["state"] == original_state, "observation_capture_does_not_mutate_caller_record")
	var command: Dictionary = request("3d", 0)
	command["entity_id"] = value["entity_id"]
	coordinator.request_transfer(command)
	var completed: Array = await advance()
	var committed: bool = completed.size() == 1 and completed[0]["status"] == "committed"
	check(committed, "physical_observations_follow_actual_2d_to_3d_handoff", completed)
	if not committed:
		coordinator.retire_entity(value["entity_id"], 0)
		factory_mode = "normal"
		return
	var target := coordinator.current_body(value["entity_id"]) as Observing3D
	var volume: Dictionary = coordinator.snapshot(value["entity_id"])
	check(volume["state"]["physical_inertia_kg_m2"] == volume["state"]["physical_inertia"]["diagonal_kg_m2"]
		and volume["state"]["physical_geometry"]["kind"] == "sphere", "volumetric_observations_match_current_canonical_body")
	check(volume["state"]["equipment_ids"] == original_state["equipment_ids"]
		and volume["state"]["inventory_ids"] == original_state["inventory_ids"]
		and volume["state"]["damage_id"] == original_state["damage_id"], "observation_refresh_preserves_persistent_references")
	var good: Dictionary = target.export_physical_observations()
	var reserved: Dictionary = good.duplicate(true)
	reserved["inventory_ids"] = ["unauthorized:replacement"]
	var nonfinite: Dictionary = good.duplicate(true)
	nonfinite["physical_inertia_kg_m2"][0] = NAN
	var mismatch: Dictionary = good.duplicate(true)
	mismatch["physical_inertia_kg_m2"][0] = 9.0
	var runtime_handle: Dictionary = good.duplicate(true)
	runtime_handle["physical_geometry"]["handle"] = root
	var oversized: Dictionary = good.duplicate(true)
	oversized["physical_inertia_kg_m2"][0] = 1e100
	var candidates: Array = [null, {}, reserved, nonfinite, mismatch, runtime_handle, oversized,
		{"physical_geometry": "not_geometry", "physical_inertia_kg_m2": [1.5, 1.5, 2.0]}]
	for index in range(candidates.size()):
		target.override_observations = true
		target.observed = candidates[index]
		var mass_before: float = target.mass
		var inertia_before: Vector3 = target.inertia
		check(coordinator.snapshot(value["entity_id"]).is_empty()
			and target.mass == mass_before and target.inertia == inertia_before,
			"invalid_observation_is_read_only_rejection_" + str(index))
		var refused: Dictionary = request("2d", 1)
		refused["entity_id"] = value["entity_id"]
		coordinator.request_transfer(refused)
		var calls_before: int = factory_calls_2d
		var result: Array = await advance()
		check(result.size() == 1 and result[0]["reason"] == "source_snapshot_invalid"
			and result[0]["generation"] == 1 and factory_calls_2d == calls_before,
			"invalid_observation_prevents_destination_construction_" + str(index), result)
		check(coordinator.current_body(value["entity_id"]) == target
			and coordinator.active_authorities(value["entity_id"]) == 1 and not target.freeze,
			"invalid_observation_preserves_source_authority_" + str(index))
		target.override_observations = false
	check(coordinator.snapshot(value["entity_id"])["state"]["inventory_ids"] == original_state["inventory_ids"],
		"reserved_hook_key_cannot_replace_inventory")
	var returning: Dictionary = request("2d", 1)
	returning["entity_id"] = value["entity_id"]
	coordinator.request_transfer(returning)
	completed = await advance()
	check(completed.size() == 1 and completed[0]["status"] == "committed", "physical_observations_return_to_planar_body", completed)
	var returned: Dictionary = coordinator.snapshot(value["entity_id"])
	check(returned["state"]["physical_inertia_kg_m2"] == [0.0, 0.0, 2.0]
		and returned["state"]["physical_inertia"]["diagonal_kg_m2"][0] == 1.5,
		"planar_observation_reports_only_simulated_axis_while_canonical_carries_3d_inertia")
	check(coordinator.retire_entity(value["entity_id"], 2)["accepted"], "observation_fixture_retired")
	factory_mode = "normal"

func pose_publication_checks() -> void:
	var quarter_turn: float = PI * 0.5
	check(coordinator.register_frame("test:turned3d",
		Transform3D(Basis(Vector3.RIGHT, -quarter_turn), Vector3(20, 0, 0)))["accepted"]
		and coordinator.register_frame("test:turned2d",
		Transform3D(Basis(Vector3(0, 0, 1), -quarter_turn), Vector3(20, 0, 0)))["accepted"],
		"pose_publication_frames_registered")
	for destination in ["3d", "2d"]:
		var source_domain: String = "2d" if destination == "3d" else "3d"
		var value: Dictionary = record(source_domain)
		value["entity_id"] = "test:pose_publish_" + destination
		value["pose_m"]["quaternion_xyzw"] = [0.0, 0.0, 0.0, 1.0]
		value["linear_velocity_m_s"] = [0.0, 0.0, 0.0]
		value["angular_velocity_rad_s"] = [0.0, 0.0, 0.0]
		factory_mode = "normal"
		var source: Node = make2(value) if source_domain == "2d" else make3(value)
		(host2 if source_domain == "2d" else host3).add_child(source)
		check(coordinator.register_entity(value, source)["accepted"], destination + "_pose_fixture_registered")
		var command: Dictionary = request(destination, 0)
		command["entity_id"] = value["entity_id"]
		command["target_sector_id"] = "test:turned" + destination
		coordinator.request_transfer(command)
		var completed: Array = await advance()
		var committed: bool = completed.size() == 1 and completed[0]["status"] == "committed"
		check(committed, destination + "_rotated_frame_real_transfer_before_impulse", completed)
		if not committed:
			coordinator.retire_entity(value["entity_id"], 0)
			continue
		var target: Node = coordinator.current_body(value["entity_id"])
		var rid: RID = target.call("get_rid")
		var impulse: Vector3 = Vector3(0, 4, 0)
		var offset: Vector3 = Vector3(1, 0, 0)
		if destination == "3d":
			var native_pose: Transform3D = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM)
			var target_pose: Transform3D = target.get("transform")
			check(native_pose.is_equal_approx(target_pose), "3d_final_pose_published_at_public_server_boundary")
			var before_v: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
			var before_w: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
			PhysicsServer3D.body_apply_impulse(rid, impulse, offset)
			var after_v: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
			var after_w: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
			var basis: Basis = target_pose.basis
			var diagonal: Vector3 = target.get("inertia")
			var local_impulse: Vector3 = basis.inverse() * offset.cross(impulse)
			var expected_w: Vector3 = basis * Vector3(local_impulse.x / diagonal.x,
				local_impulse.y / diagonal.y, local_impulse.z / diagonal.z)
			check((after_v - before_v).distance_to(impulse / 4.0) < 0.0001,
				"3d_same_tick_handoff_linear_impulse_response", U.array3(after_v - before_v), U.array3(impulse / 4.0))
			check((after_w - before_w).distance_to(expected_w) < 0.0001,
				"3d_same_tick_handoff_rotated_anisotropic_inertia_response",
				U.array3(after_w - before_w), U.array3(expected_w))
		else:
			var native_pose: Transform2D = PhysicsServer2D.body_get_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM)
			var target_pose: Transform2D = target.get("transform")
			check(native_pose.is_equal_approx(target_pose), "2d_final_pose_published_at_public_server_boundary")
			var before_v: Vector2 = PhysicsServer2D.body_get_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY)
			var before_w: float = PhysicsServer2D.body_get_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY)
			PhysicsServer2D.body_apply_impulse(rid, U.to_canvas(impulse), U.to_canvas(offset))
			var after_v: Vector2 = PhysicsServer2D.body_get_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY)
			var after_w: float = PhysicsServer2D.body_get_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY)
			check(U.from_canvas(after_v - before_v).distance_to(impulse / 4.0) < 0.0001,
				"2d_same_tick_handoff_linear_impulse_response", U.array3(U.from_canvas(after_v - before_v)), U.array3(impulse / 4.0))
			check(absf(-(after_w - before_w) - 2.0) < 0.0001,
				"2d_same_tick_handoff_offset_impulse_response", -(after_w - before_w), 2.0)
		check(coordinator.retire_entity(value["entity_id"], 1)["accepted"], destination + "_pose_fixture_retired")

func transfer_admission_checks() -> void:
	var value: Dictionary = record()
	value["entity_id"] = "test:shape_admission"
	factory_mode = "admission"
	var body := make2(value) as Admission2D
	host2.add_child(body)
	check(coordinator.register_entity(value, body)["accepted"], "structured_admission_fixture_registered")
	factory_mode = "normal"
	var candidates: Array = [
		{"accepted": false, "reason": "compact_geometry_not_represented"},
		{"accepted": false, "reason": "physical_shape_not_settled"},
		null,
		{"accepted": 1, "reason": "truthy_is_not_authority"},
		{"accepted": false, "reason": 17},
		{"accepted": false, "reason": "x".repeat(129)},
	]
	for index in range(candidates.size()):
		body.admission = candidates[index]
		var command: Dictionary = request("3d", 0)
		command["entity_id"] = value["entity_id"]
		coordinator.request_transfer(command)
		var before_calls: int = factory_calls_3d
		var result: Array = await advance()
		var expected: String = candidates[index]["reason"] if index < 2 else "invalid_source_transfer_admission"
		check(result.size() == 1 and result[0]["status"] == "rejected" and result[0]["reason"] == expected,
			"structured_admission_reason_" + str(index), result, expected)
		check(factory_calls_3d == before_calls and body.requested_domain == "3d",
			"structured_admission_precedes_destination_factory_" + str(index))
		check(coordinator.current_body(value["entity_id"]) == body and not body.freeze
			and coordinator.active_authorities(value["entity_id"]) == 1
			and coordinator.snapshot(value["entity_id"])["generation"] == 0,
			"structured_admission_refusal_preserves_source_" + str(index))
	body.admission = {"accepted": true, "reason": ""}
	var allowed: Dictionary = request("3d", 0)
	allowed["entity_id"] = value["entity_id"]
	coordinator.request_transfer(allowed)
	var transferred: Array = await advance()
	check(transferred.size() == 1 and transferred[0]["status"] == "committed"
		and coordinator.current_body(value["entity_id"]) is RigidBody3D,
		"settled_standing_admission_allows_real_transfer", transferred)
	check(coordinator.retire_entity(value["entity_id"], 1)["accepted"], "admission_fixture_retires_without_extra_owner")

func finish(identity: Dictionary) -> void:
	var result: Dictionary = {"suite": "domains", "checks": checks, "failures": failures,
		"backend_2d": identity["backend_2d"], "backend_3d": identity["backend_3d"],
		"metrics": metrics, "cases": rows}
	var directory: String = ProjectSettings.globalize_path("res://artifacts/physical")
	if DirAccess.make_dir_recursive_absolute(directory) == OK:
		var file := FileAccess.open(directory.path_join("domains-result.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(result, "\t") + "\n")
	print("ES_PHYSICAL_RESULT " + JSON.stringify(result))
	quit(0 if failures == 0 else 1)
