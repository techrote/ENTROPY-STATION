extends SceneTree
const Stage = preload("res://presentation/spatial_006/spatial_stage.gd")
const Guard = preload("res://presentation/spatial_006/layout_guard.gd")
var checks: Array[Dictionary] = []
var stage: Node3D
var delivered: Array = []

func _initialize() -> void:
	call_deferred("run")

func check(name: String, ok: bool, detail: Variant = null) -> void:
	checks.append({"name": name, "ok": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + name + (" " + str(detail) if not ok else ""))

func frames(count: int) -> void:
	for index in count:
		await physics_frame

func fixture() -> Dictionary:
	return {
		"schema_version": 1, "environment_id": "es006:test", "environment_manifest": "res://tests/visual/compositor-valid.json",
		"image_size_px": [1000, 750], "extent_m": [10.0, 7.5],
		"calibration": {"truth": "estimated_art_plane", "note": "Synthetic test drawing only."},
		"actor": {"height_m": 1.65, "crouch_height_m": 1.0, "radius_m": 0.2, "speed_m_s": 2.5, "spawn_px": [180, 645], "z_m": 0.04},
		"camera": {"pan_limit_px": [12, 8], "overscan_fraction": 0.04},
		"surfaces": [{"id": "floor", "points_px": [[50,650],[950,650]], "thickness_m": 0.2}],
		"obstacles": [{"id": "ceiling", "points_px": [[350,510],[500,510]], "solid_side": "above", "thickness_m": 0.15}, {"id": "gate", "points_px": [[700,650],[700,400]], "thickness_m": 0.1, "machinery_id": "gate_machine"}],
		"anchors": [{"id": "entry", "kind": "entry", "position_px": [180,560], "arrival_foot_px": [180,645], "reach_m": 1.2}, {"id": "control", "kind": "interaction", "position_px": [630,560], "machinery_id": "gate_machine", "command": "toggle", "reach_m": 1.0}],
		"ladders": [], "volumes": [], "connections": [], "navigation": [{"from":"entry", "to":"control", "mode":"walk"}]
	}

func run() -> void:
	stage = Stage.new()
	root.add_child(stage)
	stage.call("set_enabled_input", false)
	stage.interaction_requested.connect(func(a: String, m: String, c: String): delivered.append([a,m,c]))
	var source := fixture()
	var result: Dictionary = stage.call("load_layout", source)
	check("valid_layout_loaded", result.ok, result)
	await frames(30)
	var pose: Dictionary = stage.call("get_actor_pose")
	check("actual_builtin_floor_contact", pose.on_floor and absf(float(pose.position_art_m[1]) + 2.75) < 0.04, pose)
	var initial: Vector3 = stage.call("get_actor_position_art")
	stage.call("set_fixture_controls", Vector2.RIGHT)
	await frames(150)
	var blocked: Vector3 = stage.call("get_actor_position_art")
	check("walking_resolves_low_ceiling", blocked.x > initial.x + 1.0 and blocked.x < -1.65, blocked)
	stage.call("set_fixture_controls", Vector2.RIGHT, true)
	await frames(105)
	var crouched: Vector3 = stage.call("get_actor_position_art")
	check("crouch_passes_registered_low_clearance", crouched.x > -1.0, crouched)
	stage.call("set_fixture_controls", Vector2.RIGHT, false)
	await frames(140)
	var at_gate: Vector3 = stage.call("get_actor_position_art")
	check("closed_gate_blocks_fixture", at_gate.x > 1.4 and at_gate.x < 1.8, at_gate)
	var before_request: Vector3 = stage.call("get_actor_position_art")
	stage.call("clear_fixture_controls")
	var action: Dictionary = stage.call("request_anchor", "control")
	check("in_reach_interaction_emits_request", action.ok and delivered.size() == 1, action)
	await frames(4)
	check("command_request_does_not_change_gate", (stage.call("get_actor_position_art") as Vector3).x < 1.8, before_request)
	var changed: int = stage.call("apply_gate_state", "gate_machine", true)
	stage.call("set_fixture_controls", Vector2.RIGHT)
	await frames(55)
	check("accepted_external_gate_projection_enables_passage", changed == 1 and (stage.call("get_actor_position_art") as Vector3).x > 2.6, stage.call("get_actor_position_art"))
	stage.call("clear_fixture_controls")
	var saved: Dictionary = stage.call("get_actor_pose")
	var invalid := source.duplicate(true)
	invalid.surfaces[0].points_px[1] = invalid.surfaces[0].points_px[0]
	var rejection: Dictionary = stage.call("load_layout", invalid)
	check("invalid_load_preserves_live_stage", not rejection.ok and stage.call("get_layout").environment_id == source.environment_id and stage.call("get_actor_pose").generation == saved.generation, rejection)
	var bad_save := saved.duplicate(true)
	bad_save.facing = NAN
	check("restore_rejects_nonfinite_facing", not stage.call("restore_actor_pose", bad_save).ok)
	bad_save = saved.duplicate(true)
	bad_save.crouching = "false"
	check("restore_rejects_coerced_boolean", not stage.call("restore_actor_pose", bad_save).ok)
	bad_save = saved.duplicate(true)
	bad_save.position_art_m = [-0.75, -2.75, 0.04]
	bad_save.crouching = false
	check("restore_rejects_collision_overlap", not stage.call("restore_actor_pose", bad_save).ok)
	check("saved_valid_pose_restores", stage.call("restore_actor_pose", saved).ok)
	var camera_ok := true
	for aspect in [1.0, 16.0/9.0, 21.0/9.0, 32.0/9.0]:
		var policy := Guard.camera_policy(source, aspect)
		var inset: Vector2 = policy.safe_inset_m
		camera_ok = camera_ok and policy.ok and inset.x >= -0.00001 and inset.y >= -0.00001
	check("camera_no_backing_exposure_across_aspects", camera_ok)
	var a := Vector2(331.125, 452.875)
	var recovered := Guard.art_to_pixel(source, Guard.pixel_to_art(source, a))
	check("subpixel_registration_round_trip", a.distance_to(recovered) < 0.0001)
	var external := {"entity_id":"salvager", "sector_id":"test-sector", "generation":2, "tick":1, "sequence":1, "position_art_m":[1.0,-2.75,0.04], "facing":-1.0, "crouching":false}
	check("external_pose_cannot_compete_with_fixture", not stage.call("apply_external_pose", external).ok)
	stage.call("set_fixture_authority", false)
	check("unbound_external_pose_rejected", not stage.call("apply_external_pose", external).ok)
	check("external_source_explicitly_bound", stage.call("bind_external_source", {"entity_id":"salvager", "sector_id":"test-sector", "generation":2}).ok)
	check("external_pose_accepted_after_authority_handoff", stage.call("apply_external_pose", external).ok)
	check("duplicate_external_pose_rejected", not stage.call("apply_external_pose", external).ok)
	var changed_entity := external.duplicate(true)
	changed_entity.entity_id = "wrong"
	changed_entity.tick = 2
	check("external_wrong_identity_rejected", not stage.call("apply_external_pose", changed_entity).ok)
	var stale_generation := external.duplicate(true)
	stale_generation.generation = 1
	stale_generation.tick = 2
	check("external_stale_generation_rejected", not stage.call("apply_external_pose", stale_generation).ok)
	var coercion := external.duplicate(true)
	coercion.tick = 2.1
	check("external_fractional_tick_rejected", not stage.call("apply_external_pose", coercion).ok)
	var bad_facing := external.duplicate(true)
	bad_facing.tick = 2
	bad_facing.facing = INF
	check("external_nonfinite_facing_rejected", not stage.call("apply_external_pose", bad_facing).ok)
	var detached := stage.call("get_actor_position_art") as Vector3
	await frames(30)
	check("external_snapshot_has_no_local_solver_authority", (stage.call("get_actor_position_art") as Vector3).distance_to(detached) < 0.00001)
	stage.call("clear_layout")
	await process_frame
	check("clear_retires_fixture_and_colliders", stage.call("get_actor_pose").is_empty() and stage.call("get_diagnostics").anchors == 0)
	var failed := 0
	for item in checks:
		if not item.ok: failed += 1
	var report := {"suite":"ES006-spatial-runtime", "engine":Engine.get_version_info().string, "claim":"Headless functional collision evidence; no rendered or hardware claim", "checks":checks, "passed":checks.size()-failed, "failed":failed}
	var destination := "res://out/spatial006/runtime.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--receipt="): destination = arg.trim_prefix("--receipt=")
	DirAccess.make_dir_recursive_absolute(destination.get_base_dir())
	var file := FileAccess.open(destination, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(report,"\t"))
	print("ES006_SPATIAL_RESULT ", JSON.stringify(report))
	quit(1 if failed else 0)
