extends SceneTree
## The real Low-Bell curtain, authored collider, atlas transaction and session path.
## This suite deliberately saves an actor IN the passage, not merely beside it.

const Scene = preload("res://scenes/laboratories/environmental_006/atlas.tscn")
const MACHINE: String = "low_bell_privacy_curtain"
const LOCATION: String = "es:low_bell_bunks"
var checks: Array[Dictionary] = []
var output: String = "res://out/es006-completion/passage-restore.json"
var stage: Node3D

func _initialize() -> void:
	call_deferred("_run")

func check(label: String, passed: bool, detail: Variant = null) -> void:
	checks.append({"name": label, "ok": passed, "detail": detail})
	if not passed: printerr("PASSAGE RESTORE FAIL: " + label + " " + str(detail))

func settle_machine(seconds: float = 2.0) -> void:
	for index in ceili(seconds * 60.0): stage.fixture.advance(1.0 / 60.0)

func machine_command(action: String, value: Variant = null) -> bool:
	var requested: Dictionary = stage.request_machine_command(MACHINE, action, value)
	return requested.get("ok", false) and stage.last_command.get("accepted", false)

func pose_at(x_px: float, y_px: float = 814.0) -> Dictionary:
	var pose: Dictionary = stage.spatial.get_actor_pose()
	var point: Vector3 = stage.spatial.pixel_to_art(Vector2(x_px, y_px), -0.45)
	pose.position_art_m = [point.x, point.y, point.z]
	pose.crouching = false
	pose.facing = 1.0
	pose.lane = "floor"
	return pose

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="): output = argument.trim_prefix("--output=")
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	stage = Scene.instantiate()
	root.add_child(stage)
	await process_frame
	check("Actual ES006 atlas loads", stage.ready_ok, stage.last_error)
	if not stage.ready_ok:
		await finish()
		return
	stage.set_physics_process(false)
	var index: int = -1
	for entry_index in stage.catalogue.size():
		if stage.catalogue[entry_index].id == LOCATION: index = entry_index
	check("Actual Low-Bell package selected", index >= 0 and stage.load_environment_index(index))
	if index < 0:
		await finish()
		return
	stage.spatial.set_physics_process(false)
	for frame in 3: await physics_frame
	check("Closed curtain state blocks passage graph", not stage.spatial.get_passage_admission("exit").ok)
	var gate_pose: Dictionary = pose_at(1510.0)
	check("Closed curtain collider rejects actor inside passage", not stage.spatial.restore_actor_pose(gate_pose).ok)
	check("Accepted curtain command opens actual machinery", machine_command("set_position", 1.0))
	settle_machine()
	for frame in 2: await physics_frame
	check("Completed curtain state opens passage graph", stage.spatial.get_passage_admission("exit").ok)
	var placement: Dictionary = stage.spatial.restore_actor_pose(gate_pose)
	check("Actual capsule admits same pose when curtain opens", placement.ok, placement)
	var session_path: String = output.get_base_dir().path_join("passage-session.json")
	check("Session saves actor occupying open passage", stage.save_session(session_path).ok)
	var saved_actor: Dictionary = stage.spatial.get_actor_pose()
	var saved_machine: Dictionary = stage.fixture.get_state(MACHINE)
	check("Actor moves clear before closure", stage.spatial.restore_actor_pose(pose_at(1400.0)).ok)
	check("Closed state can replace current open state", machine_command("set_position", 0.0))
	settle_machine()
	for frame in 2: await physics_frame
	check("Current live closed passage blocks before reload", not stage.spatial.get_passage_admission("exit").ok)
	var restored: Dictionary = stage.restore_session(session_path)
	check("Reload restores actor IN passage despite old closed world", restored.ok, restored)
	if restored.ok:
		stage.spatial.set_physics_process(false)
		for frame in 3: await physics_frame
		check("Restored machine actual position matches saved", stage.fixture.get_state(MACHINE).position_fraction == saved_machine.position_fraction)
		check("Restored actor position matches saved", stage.spatial.get_actor_pose().position_art_m == saved_actor.position_art_m)
		check("Restored traversal graph is open", stage.spatial.get_passage_admission("exit").ok)
		check("Restored capsule admission agrees with open state", stage.spatial.restore_actor_pose(gate_pose).ok)
		for iteration in 3:
			var before_snapshot: Dictionary = stage.machinery.get_snapshot(MACHINE)
			var stale: Dictionary = {"schema_version": 1, "command_id": "retired-session/%d" % iteration,
				"machine_id": MACHINE, "entity_id": before_snapshot.entity_id,
				"sector_id": before_snapshot.sector_id, "expected_generation": before_snapshot.generation,
				"expected_sequence": before_snapshot.sequence, "command": "toggle", "value": null}
			var result: Dictionary = stage.restore_session(session_path)
			check("Repeated loaded session admits passage occupant %d" % iteration, result.ok, result)
			if not result.ok: break
			stage.spatial.set_physics_process(false)
			check("Replacement authority advances generation %d" % iteration, int(stage.machinery.get_snapshot(MACHINE).generation) > int(before_snapshot.generation))
			check("Delayed command from retired loaded scene is rejected %d" % iteration, not stage.fixture.command(stale).get("accepted", false))
			for frame in 2: await physics_frame
		stage.spatial.set_physics_process(true)
		stage.spatial.set_fixture_controls(Vector2.RIGHT)
		for frame in 35: await physics_frame
		stage.spatial.clear_fixture_controls()
		stage.spatial.set_physics_process(false)
		var walked: Dictionary = stage.spatial.get_actor_pose()
		check("Actual collision actor walks through restored opening", float(walked.position_art_m[0]) > float(saved_actor.position_art_m[0]) + 0.3, walked)
		check("Doorway traversal remains admitted after movement", stage.spatial.get_passage_admission("exit").ok)
	# A complete but inconsistent saved record must never rely on its old visual flags.
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(session_path))
	var closed_save: Dictionary = raw.duplicate(true)
	var machine: Dictionary = closed_save.locations[LOCATION].machinery.mechanisms[MACHINE]
	machine.state.position_fraction = 0.0
	machine.targets.position_fraction = 0.0
	machine.state.passable = true
	var bad_path: String = session_path + ".closed"
	var file := FileAccess.open(bad_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(closed_save))
	file.close()
	var previous_stage: int = stage.compositor.get_instance_id()
	check("Closed saved machinery rejects actor inside passage despite forged flag", not stage.restore_session(bad_path).ok)
	check("Rejected closed restore preserves current scene", stage.compositor.get_instance_id() == previous_stage)
	await finish()

func finish() -> void:
	if is_instance_valid(stage): stage.queue_free()
	await process_frame
	var failures: Array[Dictionary] = []
	for item: Dictionary in checks:
		if not item.ok: failures.append(item)
	var report := {"schema_version": 1, "suite": "ES006-real-curtain-passage-restoration",
		"engine": Engine.get_version_info().string, "checks": checks.size(), "failures": failures,
		"assertions": checks, "scope": "Actual ES006 scene, native collision actor, Low-Bell source curtain and session files",
		"render_evidence": false, "physical_game_integration": false,
		"status": "PASS" if failures.is_empty() else "FAIL"}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output.get_base_dir()))
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(report, "\t") + "\n")
	else: failures.append({"name": "write evidence", "ok": false})
	print("ES006_PASSAGE_RESTORE=" + JSON.stringify({"checks": checks.size(), "failures": failures.size()}))
	quit(0 if failures.is_empty() else 1)
