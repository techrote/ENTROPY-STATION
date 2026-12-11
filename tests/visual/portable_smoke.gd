extends SceneTree
## Runs from the copied/extracted evaluator. It needs no editor or import command.
const Scene = preload("res://scenes/laboratories/visual/exhibition.tscn")
var checks: int = 0
var failures: Array[String] = []
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)
func _run() -> void:
	var scene = Scene.instantiate()
	root.add_child(scene)
	await process_frame
	check(scene.ready_ok, "Copied evaluator opens its real exhibition")
	var expected: String = OS.get_environment("ES_VISUAL_EXPECTED_ENVIRONMENTS")
	var expected_count: int = int(expected) if not expected.is_empty() else 5
	check(scene.catalogue.size() == expected_count, "Complete selected environment collection is packaged")
	if scene.ready_ok and scene.catalogue.size() > 1:
		check(await scene._request_manifest(str(scene.catalogue[1].manifest)), "Native imported assets stream from the extracted folder")
		check(scene.current_manifest.environment_id == str(scene.catalogue[1].get("environment_id",scene.catalogue[1].id)), "The requested second environment is active")
	check(scene.compositor.get_statistics().full_resolution_layer_viewports == 0, "Production compositor remains installed")
	await scene.streamer.cancel_and_drain()
	check(scene.streamer.is_idle(), "No resource request survives shutdown")
	scene.queue_free()
	await process_frame
	print("ES_PORTABLE_SMOKE=" + JSON.stringify({"checks":checks,"failures":failures,
		"invocation":{"user_arguments":OS.get_cmdline_user_args(),
			"engine_arguments":OS.get_cmdline_args(),
			"headless":DisplayServer.get_name()=="headless",
			"project_root":ProjectSettings.globalize_path("res://")},
		"classification":"native_os_headless_layout_validation","rendered_hardware_acceptance":false}))
	quit(0 if failures.is_empty() else 1)

