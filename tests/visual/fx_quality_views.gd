extends "res://presentation/telemetry/exhibition_benchmark.gd"
## Matched camera/actor/light views, separate from the sustained benchmark trace.
## Effects remain enabled and advance normally; their particles are not pixel deterministic.

func _run() -> void:
	var argument_error: String = _parse_arguments()
	if not argument_error.is_empty():
		push_error(argument_error)
		quit(2)
		return
	if DisplayServer.get_name() == "headless":
		push_error("Quality comparison requires an actual rendered viewport.")
		quit(2)
		return
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	root.unresizable = true
	if not _prepare_output():
		quit(2)
		return
	var packed: PackedScene = load(EXHIBITION_PATH)
	_stage = packed.instantiate()
	root.add_child(_stage)
	await process_frame
	if not bool(_stage.get("ready_ok")) or not _stage.load_environment_index(0):
		push_error("Representative environment failed to load.")
		quit(2)
		return
	_telemetry = _stage.telemetry
	_telemetry.enabled = false
	_stage.set_process_unhandled_key_input(false)
	_stage.set_presentation_visible(false)
	_stage.mock.enabled = false
	var views: Array[Dictionary] = []
	for quality_name: String in QUALITY_NAMES:
		_stage.set_quality(quality_name)
		_stage.set_effects_enabled(true)
		var intake: Dictionary = _stage.spatial_fx.set_environment(_stage.current_manifest)
		if not intake.get("accepted", false):
			_errors.append("Effects intake rejected: " + str(intake))
			break
		_stage.actor.reset_entity("benchmark:salvager")
		var warmed_frames: int = 0
		var started: int = Time.get_ticks_usec()
		while _elapsed(started) < 4.0 or warmed_frames < 8:
			_animate(4.0)
			await process_frame
			warmed_frames += 1
			if warmed_frames >= 120:
				break
		await RenderingServer.frame_post_draw
		var image: Image = root.get_texture().get_image()
		var filename: String = "ossuary-" + quality_name + ".png"
		if image == null or image.is_empty() or image.get_size() != Vector2i(1920, 1080):
			_errors.append("Actual image dimensions are not full HD.")
			break
		if image.save_png(_output.path_join(filename)) != OK:
			_errors.append("Cannot write quality screenshot.")
			break
		views.append({
			"quality": quality_name, "environment_id": _stage.current_manifest.environment_id,
			"manifest": "res://content/architecture/ossuary_conduit/environment.json",
			"manifest_sha256": FileAccess.get_sha256("res://content/architecture/ossuary_conduit/environment.json"),
			"image": filename, "image_sha256": FileAccess.get_sha256(_output.path_join(filename)),
			"actual_image_size": [image.get_width(), image.get_height()],
			"fixture_path_time_s": 4.0, "warmup_wall_s": _elapsed(started), "warmup_frames": warmed_frames,
			"compositor": _stage.compositor.get_statistics(), "spatial_fx": _stage.spatial_fx.get_statistics(),
			"render_counters": TELEMETRY.get_render_counters(), "actor": _stage.actor.get_statistics(),
			"msaa_3d": root.msaa_3d,
			"volumetric_fog_enabled": _stage.world_environment.environment.volumetric_fog_enabled
		})
	var result: Dictionary = {
		"schema_version": 1, "status": "PASS" if _errors.is_empty() and views.size() == 3 else "FAIL",
		"scope": "Rendered matched camera/actor/light views; independent of benchmark raw trace.",
		"renderer": TELEMETRY.get_renderer_identity(), "views": views, "errors": _errors,
		"fx_time_policy": "Live particle systems advance independently; no pixel equality claim.",
		"motion_source": "benchmark_visual_fixture", "authoritative_physics": false,
		"hardware_performance_acceptance": "NOT_CLAIMED",
		"entry_script_sha256": FileAccess.get_sha256(get_script().resource_path)
	}
	var file := FileAccess.open(_output.path_join("quality_views.json"), FileAccess.WRITE)
	if file == null:
		push_error("Cannot write quality view receipt.")
		quit(2)
		return
	file.store_string(JSON.stringify(result, "\t") + "\n")
	file.close()
	_stage.queue_free()
	await process_frame
	await process_frame
	print("ES_QUALITY_VIEWS=" + JSON.stringify(result))
	quit(0 if result.status == "PASS" else 1)
