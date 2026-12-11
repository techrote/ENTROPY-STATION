extends SceneTree
## Fresh native package probe. No editor import is allowed to rescue missing resources.
const Scene = preload("res://scenes/laboratories/environmental_006/atlas.tscn")
const Studies = preload("res://scenes/laboratories/environmental_006/machinery_studies.tscn")
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, reason: String) -> void:
	checks += 1
	if not condition:
		failures.append(reason)
		printerr(reason)

func _run() -> void:
	var stage = Scene.instantiate()
	root.add_child(stage)
	await process_frame
	check(stage.ready_ok, "Portable atlas opens the actual scene")
	check(stage.catalogue.size() == 5, "Portable collection contains five added locations")
	if stage.ready_ok:
		for index in stage.catalogue.size():
			check(stage.load_environment_index(index), "Portable package loads location %d without the editor" % index)
			await physics_frame
			check(stage.current_manifest.environment_id == stage.catalogue[index].id, "Portable location identity matches")
		check(stage.compositor.get_statistics().full_resolution_layer_viewports == 0, "Portable environment keeps the shared spatial compositor")
	check(FileAccess.file_exists("res://scenes/laboratories/visual/exhibition.tscn"), "Original ES002 exhibition remains available")
	var original: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content/architecture/catalogue.json"))
	check(original is Dictionary and original.get("environments", []).size() == 5, "All five original locations remain packaged")
	stage.queue_free()
	await process_frame
	var studies = Studies.instantiate()
	root.add_child(studies)
	await process_frame
	check(studies.ready_ok, "Separately classified machinery study scene opens")
	check(studies.catalogue.size() == 2, "Diagnostic studies remain a separate two-entry collection")
	if studies.ready_ok:
		for index in studies.catalogue.size():
			check(studies.load_environment_index(index), "Packaged diagnostic study loads without editor")
			await physics_frame
			check(studies.current_manifest.environment_id == studies.catalogue[index].id, "Study source identity matches its own catalogue")
	studies.queue_free()
	await process_frame
	var result := {"checks": checks, "failures": failures,
		"invocation": {"user_arguments": OS.get_cmdline_user_args(), "engine_arguments": OS.get_cmdline_args(),
			"headless": DisplayServer.get_name() == "headless", "project_root": ProjectSettings.globalize_path("res://")},
		"classification": "native_os_headless_layout_validation", "rendered_hardware_acceptance": false}
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			var path: String = argument.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
			var file := FileAccess.open(path, FileAccess.WRITE)
			if file != null: file.store_string(JSON.stringify(result, "\t") + "\n")
	print("ES_PORTABLE_SMOKE=" + JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
