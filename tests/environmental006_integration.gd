extends SceneTree
## Cumulative scene, rollback and session checks use the same stage as the evaluator.
const Scene = preload("res://scenes/laboratories/environmental_006/atlas.tscn")
const Session = preload("res://presentation/atlas_006/session_store.gd")
var checks: int = 0
var failures: Array[String] = []
var output: String = "res://out/environmental006/integration.json"

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, reason: String) -> void:
	checks += 1
	if not condition:
		failures.append(reason)
		printerr("ES006 CHECK FAILED: " + reason)

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="): output = argument.trim_prefix("--output=")
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	var stage = Scene.instantiate()
	root.add_child(stage)
	await process_frame
	check(stage.ready_ok, "Integrated atlas opens its registered art and sidecars")
	check(stage.catalogue.size() == 5, "Five distinct new locations are selected")
	if not stage.ready_ok:
		failures.append(str(stage.last_error))
		stage.queue_free()
		await process_frame
		_finish()
		return
	var reports: Array[Dictionary] = []
	for index in stage.catalogue.size():
		check(stage.load_environment_index(index), "Location %d loads transactionally" % index)
		await physics_frame
		await physics_frame
		check(stage.current_manifest.environment_id == stage.catalogue[index].id, "Canonical location identity agrees across packages")
		check(stage.compositor.get_statistics().full_resolution_layer_viewports == 0, "No full-resolution viewport per art layer")
		check(not stage.machinery.get_package().mechanisms.is_empty(), "Location has actual independently presented machinery")
		var before: Dictionary = stage.spatial.get_actor_pose()
		stage.spatial.set_fixture_controls(Vector2(1, 0))
		for frame in 8: await physics_frame
		stage.spatial.clear_fixture_controls()
		var after: Dictionary = stage.spatial.get_actor_pose()
		check(absf(float(after.position_art_m[0]) - float(before.position_art_m[0])) > 0.001, "The displayed traversal fixture actually moves under the shared control path")
		var definition: Dictionary = stage.machinery.get_package().mechanisms[0]
		var command: String = str(definition.get("default_command", "toggle"))
		var requested: Dictionary = stage.request_machine_command(str(definition.id), command)
		check(requested.ok, "Default machinery interaction has an accepted request envelope")
		check(stage.last_command.has("receipt"), "Fixture returns an explicit command receipt")
		for frame in 4: await physics_frame
		reports.append(stage.get_diagnostics())
	# Faulted loads must retain the exact live stage and all active components.
	var active_id: String = stage.current_manifest.environment_id
	var active_stage: int = stage.compositor.get_instance_id()
	var selected: int = stage.selected_index
	var valid_path: String = stage.catalogue[selected].machinery
	stage.catalogue[selected].machinery = "res://content/environments_006/absent-machinery.json"
	check(not stage.load_environment_index(selected), "Unavailable machinery sidecar is rejected")
	check(stage.current_manifest.environment_id == active_id and stage.compositor.get_instance_id() == active_stage, "Failed sidecar intake preserves the previous live scene")
	stage.catalogue[selected].machinery = valid_path
	var session_path: String = output.get_base_dir().path_join("integration-session.json")
	var save: Dictionary = stage.save_session(session_path)
	check(save.ok, "Laboratory session writes with a bound catalogue fingerprint")
	var saved: Dictionary = stage.fixture.export_state()
	check(stage.load_environment_index(0), "Another location can open before restoration")
	var restored: Dictionary = stage.restore_session(session_path)
	check(restored.ok, "Session restores the selected location and machine records")
	check(stage.current_manifest.environment_id == active_id, "Restoration returns to the saved location")
	var file := FileAccess.open(session_path, FileAccess.READ)
	var payload: String = file.get_as_text()
	file.close()
	var corrupt_path := session_path + ".corrupt"
	file = FileAccess.open(corrupt_path, FileAccess.WRITE)
	file.store_string("{truncated session")
	file.close()
	active_stage = stage.compositor.get_instance_id()
	check(not stage.restore_session(corrupt_path).ok, "Corrupt session is rejected")
	check(stage.compositor.get_instance_id() == active_stage, "Corrupt restore cannot replace a valid live stage")
	var parsed: Dictionary = JSON.parse_string(payload)
	parsed.catalogue_sha256 = "0".repeat(64)
	check(not Session.validate(parsed, FileAccess.get_sha256(stage.catalogue_path)).ok, "A different authored catalogue cannot inherit this fixture state")
	check(stage.set_debug_view("alpha"), "Common alpha inspection is accessible")
	check(stage.get_inspection_state().active, "Inspection uses the neutral display policy")
	check(stage.set_quality("full") and stage.set_debug_view("lit"), "Quality and Lit restoration remain accessible")
	check(not stage.get_inspection_state().active, "Lit restores the requested environment")
	check(not stage.set_quality("invalid") and not stage.set_debug_view("invented_map"), "Unknown controls are rejected")
	stage.queue_free()
	await process_frame
	_finish(reports)

func _finish(locations: Array[Dictionary] = []) -> void:
	var receipt := {"schema_version": 1, "classification": "native_headless_integrated_scene",
		"checks": checks, "failures": failures, "locations": locations,
		"hardware_acceptance": false, "physics_authority": "builtin_godot_laboratory_collision",
		"status": "PASS" if failures.is_empty() else "FAIL"}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output.get_base_dir()))
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(receipt, "\t") + "\n")
	else: failures.append("Could not save integration evidence")
	print("ES006_INTEGRATION=" + JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
