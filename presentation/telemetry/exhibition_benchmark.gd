extends SceneTree
## Owner-facing sustained visual observation. No automatic performance acceptance.
## Run with --script this file, then -- --seconds=120 --quality=balanced.

const TELEMETRY = preload("res://presentation/telemetry/frame_telemetry.gd")
const EXHIBITION_PATH: String = "res://scenes/laboratories/visual/exhibition.tscn"
const QUALITY_NAMES: Array[String] = ["full", "balanced", "performance"]
const SAMPLE_CAPACITY: int = 36000
const MAX_ARCHIVE_CHUNKS: int = 4096
const INITIAL_WARMUP_RENDERED_FRAMES: int = 8
const CAPTURE_BOUNDARY_RENDERED_FRAMES: int = 4
const TRANSITION_BOUNDARY_RENDERED_FRAMES: int = 3

var _stage: Node3D
var _telemetry: Node
var _seconds: float = 60.0
var _warmup_s: float = 5.0
var _quality: String = "balanced"
var _environment_arg: String = "all"
var _sweep_quality: bool = false
var _headless_smoke: bool = false
var _output: String = ""
var _output_prepared: bool = false
var _cancelled: bool = false
var _finishing: bool = false
var _errors: Array[String] = []
var _scenarios: Array[Dictionary] = []
var _scenario_receipts: Array[Dictionary] = []
var _source_identity: Dictionary = {}
var _renderer_identity: Dictionary = {}
var _manifest_hashes: Dictionary = {}
var _environment_sources: Dictionary = {}
var _transition_from_environment: String = ""
var _transition_pending_at_shutdown: bool = false
var _transition_drained: bool = true
var _active_phase: String = "initial_warmup"
var _archive_sample_target: int = 12000
var _capture_capacity: int = SAMPLE_CAPACITY
var _archive_next_serial: int = 0
var _archive_chunks: Array[Dictionary] = []
var _archive_missing_frames: int = 0
var _archive_write_failures: int = 0
var _archive_written_frames: int = 0
var _scenario_index: int = 0
var _frame_serial: int = 0
var _capture_started_us: int = 0
var _capture_ended_us: int = 0
var _capture_image_size: Vector2i = Vector2i.ZERO
var _warmup_observation: Dictionary = {}
var _boundary_observations: Array[Dictionary] = []
var _streamer_shutdown_observation: Dictionary = {}
var _title_label: Label
var _status_label: Label
var _detail_label: Label
var _progress: ProgressBar
var _overlay_last_us: int = 0
var _overlay_title: String = ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var argument_error: String = _parse_arguments()
	if not argument_error.is_empty():
		_fail(argument_error)
		quit(2)
		return
	if not FileAccess.file_exists(EXHIBITION_PATH):
		_fail("The integrated exhibition scene is missing. Use the complete visual evaluator.")
		quit(2)
		return
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	root.unresizable = true
	auto_accept_quit = false
	root.close_requested.connect(func(): _cancelled = true)
	if _headless_smoke:
		Engine.max_fps = 60
		_seconds = minf(_seconds, 2.0)
		_warmup_s = minf(_warmup_s, 0.1)
	_source_identity = _read_source_identity()
	var source_script: Script = get_script()
	_source_identity["entry_script_sha256"] = FileAccess.get_sha256(source_script.resource_path)
	while source_script != null:
		if source_script.resource_path.ends_with("exhibition_benchmark.gd"):
			_source_identity["benchmark_runner_sha256"] = FileAccess.get_sha256(source_script.resource_path)
			break
		source_script = source_script.get_base_script()
	_renderer_identity = TELEMETRY.get_renderer_identity()
	var packed: PackedScene = load(EXHIBITION_PATH)
	if packed == null:
		_fail("Cannot load the integrated exhibition.")
		quit(2)
		return
	_stage = packed.instantiate()
	root.add_child(_stage)
	await process_frame
	if not bool(_stage.get("ready_ok")):
		_fail("Exhibition intake failed; no benchmark observations will be invented.")
		_stage.queue_free()
		await process_frame
		quit(2)
		return
	_telemetry = _stage.get("telemetry")
	_telemetry.enabled = false
	_stage.environment_changed.connect(_on_environment_changed)
	_stage.set_process_unhandled_key_input(false)
	_stage.set_presentation_visible(false)
	_build_overlay()
	var plan_error: String = _build_plan()
	if not plan_error.is_empty():
		_fail(plan_error)
		await _finish(false)
		return
	if _scenarios.is_empty():
		_fail("Benchmark plan is empty; refusing to start an observation.")
		await _finish(false)
		return
	if not _prepare_output():
		await _finish(false)
		return
	var first: Dictionary = _scenarios[0]
	if not _stage.load_environment_index(int(first["environment_index"])):
		_fail("Cannot load the first benchmark environment.")
		await _finish(false)
		return
	_stage.set_quality(str(first["quality"]))
	_stage.mock.enabled = false
	# Capture begins before warmup so compilation/boundary observations remain
	# in the raw archive under explicit phases instead of becoming hidden outliers.
	_capture_capacity = clampi(_capture_capacity, 1, SAMPLE_CAPACITY)
	_telemetry.start_capture(0, _capture_capacity)
	_telemetry.enabled = true
	_capture_started_us = Time.get_ticks_usec()
	_set_context("initial_warmup")
	var warmup_started: int = Time.get_ticks_usec()
	var warmup_process_frames: int = 0
	var warmup_rendered_frames: int = 0
	var warmup_frame_minimum: int = 2 if _headless_smoke else INITIAL_WARMUP_RENDERED_FRAMES
	while not _cancelled and (_elapsed(warmup_started) < _warmup_s or warmup_process_frames < warmup_frame_minimum):
		_poll_cancel()
		_animate(_elapsed(warmup_started))
		_update_overlay("Warming the first view", 0.0, maxf(0.0, _warmup_s - _elapsed(warmup_started)))
		await _maybe_archive()
		await process_frame
		warmup_process_frames += 1
		if not _headless_smoke:
			await RenderingServer.frame_post_draw
			warmup_rendered_frames += 1
	_warmup_observation = {
		"requested_wall_s": _warmup_s, "actual_wall_s": _elapsed(warmup_started),
		"minimum_rendered_frames": 0 if _headless_smoke else INITIAL_WARMUP_RENDERED_FRAMES,
		"observed_rendered_frames": warmup_rendered_frames, "process_frames": warmup_process_frames,
		"raw_phase": "initial_warmup", "cancelled": _cancelled
	}
	_set_context("capture_boundary")
	_animate(0.0)
	if not _headless_smoke and DisplayServer.get_name() != "headless" and not _cancelled:
		await RenderingServer.frame_post_draw
		_capture_image_size = await _save_view("start_view.png")
	else:
		_capture_image_size = Vector2i.ZERO
	# Conservative frame drainage reduces stale warmup timestamps. It cannot
	# establish exact wall/GPU frame alignment because the APIs expose no frame ID.
	await _settle_boundary("capture_boundary", CAPTURE_BOUNDARY_RENDERED_FRAMES)
	for index: int in _scenarios.size():
		if _cancelled or not _errors.is_empty():
			break
		_scenario_index = index
		var scenario: Dictionary = _scenarios[index]
		if index > 0:
			await _switch_scenario(scenario)
		if _cancelled or not _errors.is_empty():
			break
		_set_context("sustained_motion")
		var started: int = Time.get_ticks_usec()
		var frames_before: int = _frame_serial
		var counters_before: Dictionary = TELEMETRY.get_render_counters()
		var streamer_before: Dictionary = _streamer_observation()
		var survey_tug_before: Dictionary = _stage.get_survey_tug_statistics() if _stage.has_method("get_survey_tug_statistics") else {"available": false}
		var checkpoint_time_s: float = 0.0
		while not _cancelled and _elapsed(started) - checkpoint_time_s < float(scenario["dwell_s"]):
			_poll_cancel()
			var elapsed_s: float = _elapsed(started) - checkpoint_time_s
			_animate(elapsed_s)
			var completed_fraction: float = (float(index) + elapsed_s / float(scenario["dwell_s"])) / float(_scenarios.size())
			_update_overlay(str(scenario["title"]), completed_fraction, maxf(0.0, _seconds * (1.0 - completed_fraction)))
			checkpoint_time_s += await _maybe_archive()
			await process_frame
		_scenario_receipts.append({
			"scenario": scenario.duplicate(true), "started_us": started,
			"ended_us": Time.get_ticks_usec(), "actual_dwell_s": _elapsed(started) - checkpoint_time_s,
			"scenario_wall_s": _elapsed(started), "checkpoint_administrative_s": checkpoint_time_s,
			"orchestration_frames": _frame_serial - frames_before,
			"render_counters_before": counters_before, "render_counters_after": TELEMETRY.get_render_counters(),
			"streamer_before": streamer_before, "streamer_after": _streamer_observation(),
			"compositor": _stage.compositor.get_statistics(), "spatial_fx": _stage.spatial_fx.get_statistics(),
			"actor": _stage.actor.get_statistics() if _stage.actor.has_method("get_statistics") else {},
			"survey_tug_before": survey_tug_before,
			"survey_tug": _stage.get_survey_tug_statistics() if _stage.has_method("get_survey_tug_statistics") else {"available": false},
			"cancelled": _cancelled
		})
		await _archive_samples("scenario_complete")
	await _finish(_errors.is_empty() and not _cancelled)

func _parse_arguments() -> String:
	var seconds_explicit: bool = false
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seconds="):
			var raw: String = argument.trim_prefix("--seconds=")
			if not raw.is_valid_float(): return "--seconds requires a finite number."
			_seconds = raw.to_float()
			seconds_explicit = true
		elif argument.begins_with("--warmup="):
			var raw: String = argument.trim_prefix("--warmup=")
			if not raw.is_valid_float(): return "--warmup requires a finite number."
			_warmup_s = raw.to_float()
		elif argument.begins_with("--quality="):
			_quality = argument.trim_prefix("--quality=")
		elif argument.begins_with("--environment="):
			_environment_arg = argument.trim_prefix("--environment=")
		elif argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
		elif argument == "--sweep-quality":
			_sweep_quality = true
		elif argument == "--headless-smoke":
			_headless_smoke = true
		elif argument.begins_with("--"):
			return "Unknown benchmark option: " + argument
	_quality = {"high": "full", "low": "performance"}.get(_quality, _quality)
	if not _quality in QUALITY_NAMES:
		return "--quality must be full, balanced or performance."
	if not is_finite(_seconds) or _seconds <= 0.0 or _seconds > 7200.0:
		return "--seconds must be greater than zero and at most 7200."
	if not is_finite(_warmup_s) or _warmup_s < 0.0 or _warmup_s > 120.0:
		return "--warmup must be between zero and 120 seconds."
	if _headless_smoke and not seconds_explicit:
		_seconds = 1.5
	if DisplayServer.get_name() == "headless" and not _headless_smoke:
		return "Headless execution requires --headless-smoke; it cannot measure rendered performance."
	if _headless_smoke and DisplayServer.get_name() != "headless":
		return "--headless-smoke is an orchestration check and requires the engine's --headless flag."
	if _output.is_empty():
		var stamp: String = Time.get_datetime_string_from_system(true).replace(":", "-")
		_output = "user://visual_benchmarks/survey-" + stamp
	if _output.begins_with("res://"):
		return "Benchmark output must be a user:// or filesystem directory, not res://."
	if not _output.begins_with("user://"):
		if not _output.is_absolute_path():
			_output = ProjectSettings.globalize_path("res://" + _output)
		_output = _output.simplify_path()
	return ""

func _build_plan() -> String:
	var catalogue: Array = _stage.get("catalogue")
	var environments: Array[int] = []
	if _environment_arg == "all":
		for index: int in catalogue.size(): environments.append(index)
	else:
		if not _environment_arg.is_valid_int(): return "--environment must be all or a zero-based index."
		var selected: int = _environment_arg.to_int()
		if selected < 0 or selected >= catalogue.size(): return "Requested environment index is outside the catalogue."
		environments.append(selected)
	var qualities: Array[String] = []
	if _sweep_quality:
		qualities.assign(QUALITY_NAMES)
	else:
		qualities.append(_quality)
	var count: int = environments.size() * qualities.size()
	if count == 0: return "No environments selected."
	for quality_name: String in qualities:
		for index: int in environments:
			var entry: Dictionary = catalogue[index]
			var manifest_path: String = str(entry.get("manifest", ""))
			if not _manifest_hashes.has(manifest_path):
				_manifest_hashes[manifest_path] = FileAccess.get_sha256(manifest_path) if FileAccess.file_exists(manifest_path) else "UNAVAILABLE"
			_environment_sources[str(entry.get("id", entry.get("environment_id", "")))] = {
				"path": manifest_path, "sha256": _manifest_hashes[manifest_path]
			}
			_scenarios.append({
				"environment_index": index, "environment_id": entry.get("id", ""),
				"title": str(entry.get("title", entry.get("id", "Environment"))),
				"manifest": manifest_path, "manifest_sha256": _manifest_hashes[manifest_path], "quality": quality_name,
				"dwell_s": _seconds / float(count)
			})
	return ""

func _switch_scenario(scenario: Dictionary) -> void:
	_transition_from_environment = str(_stage.current_manifest.get("environment_id", ""))
	_set_context("transition")
	_update_overlay("Passing into the next environment", float(_scenario_index) / float(_scenarios.size()), 0.0)
	var target: int = int(scenario["environment_index"])
	if target != int(_stage.get("selected_index")):
		var transition_started: int = Time.get_ticks_usec()
		_stage.transition(target - int(_stage.get("selected_index")))
		var deadline: int = Time.get_ticks_usec() + 30000000
		while bool(_stage.get("_transition_busy")) and Time.get_ticks_usec() < deadline:
			_poll_cancel()
			_animate(_elapsed(transition_started))
			# The integrated exhibition writes its own intake metadata at handoff.
			# Reapply benchmark attribution without changing the frame capture.
			_set_context("transition")
			await _maybe_archive()
			await process_frame
		if bool(_stage.get("_transition_busy")) or int(_stage.get("selected_index")) != target:
			_fail("Environment transition did not complete within 30 seconds.")
			return
	_stage.set_quality(str(scenario["quality"]))
	_stage.mock.enabled = false
	_transition_from_environment = ""
	await _settle_boundary("transition_boundary", TRANSITION_BOUNDARY_RENDERED_FRAMES)

func _settle_boundary(phase: String, minimum_rendered_frames: int) -> void:
	_set_context(phase)
	var started: int = Time.get_ticks_usec()
	var process_frames: int = 0
	var rendered_frames: int = 0
	var count: int = 1 if _headless_smoke else minimum_rendered_frames
	for _frame: int in count:
		if _cancelled: break
		_poll_cancel()
		_animate(0.0)
		await _maybe_archive()
		await process_frame
		process_frames += 1
		if not _headless_smoke:
			await RenderingServer.frame_post_draw
			rendered_frames += 1
	_boundary_observations.append({
		"phase": phase, "scenario_index": _scenario_index,
		"minimum_rendered_frames": 0 if _headless_smoke else minimum_rendered_frames,
		"observed_rendered_frames": rendered_frames, "process_frames": process_frames,
		"wall_s": _elapsed(started), "cancelled": _cancelled,
		"timing_alignment": "Conservative boundary only; GPU/CPU timestamps have no matching wall-frame identifier."
	})

func _animate(t: float) -> void:
	if not is_instance_valid(_stage) or not bool(_stage.get("ready_ok")):
		return
	_frame_serial += 1
	var manifest: Dictionary = _stage.get("current_manifest")
	var traversal: Dictionary = manifest.get("traversal", {})
	var bounds: Array = traversal.get("bounds_m", [-14.0, 14.0, -5.5, 6.5])
	var center_x: float = (float(bounds[0]) + float(bounds[1])) * 0.5
	var amplitude: float = (float(bounds[1]) - float(bounds[0])) * 0.36
	var x: float = center_x + sin(t * 0.28) * amplitude
	var y: float = float(traversal.get("floor_y_m", -5.5))
	var z: float = sin(t * 0.19) * 1.6
	if str(manifest.get("projection", "side")) == "perspective":
		y = -2.0 + sin(t * 0.21) * 1.3
	var canonical: Vector3 = _stage.compositor.art_to_sector(Vector3(x, y, z))
	var snapshot: Dictionary = {
		"schema_version": 1, "entity_id": "benchmark:salvager", "physics_domain": "none",
		"sector_id": str(manifest.get("sector_id", "benchmark:" + str(manifest.get("environment_id", "environment")))),
		"generation": 1000000 + _scenario_index, "tick": _frame_serial, "sequence": _frame_serial,
		"pose_m": {"position_xyz": [canonical.x, canonical.y, canonical.z], "quaternion_xyzw": [0, 0, 0, 1]},
		"linear_velocity_m_s": [cos(t * 0.28) * amplitude * 0.28, 0, 0],
		"state": {"adapter": "visual_mock", "motion_source": "benchmark_visual_fixture", "authoritative_physics": false}
	}
	# PreviewActor is a presentation consumer. Avoid labelling this fixture as an
	# externally integrated physical snapshot or rewriting telemetry context each frame.
	if not _stage.actor.apply_snapshot(snapshot):
		_fail("The exhibition rejected a benchmark visual-fixture snapshot.")
		_cancelled = true
		return
	_stage.mock.enabled = false
	_stage.compositor.set_camera_pan(Vector2(sin(t * 0.18) * 1.8, sin(t * 0.13) * 0.6))
	var light_position: Vector3 = _stage.compositor.art_to_sector(Vector3(sin(t * 0.27) * 10.0, 2.5 + cos(t * 0.17), 4.0))
	_stage.set_survey_light(light_position, 2.8 + 0.7 * sin(t * 0.7))

func _on_environment_changed(_environment_id: String) -> void:
	# An environment intake rebinds the ordinary exhibition fixture. Explicitly
	# release that binding before starting this separate benchmark fixture.
	if _stage.actor.has_method("reset_entity"):
		_stage.actor.reset_entity("benchmark:salvager")
	_stage.mock.enabled = false
	_set_context(_active_phase)

func _set_context(phase: String) -> void:
	if not is_instance_valid(_telemetry): return
	_active_phase = phase
	var context: Dictionary = _telemetry.context.duplicate(true)
	var manifest: Dictionary = _stage.get("current_manifest")
	var scenario: Dictionary = _scenarios[_scenario_index] if _scenario_index < _scenarios.size() else {}
	var environment_source: Dictionary = _environment_sources.get(str(manifest.get("environment_id", "")), {})
	context.merge({
		"benchmark_phase": phase, "scenario_index": _scenario_index,
		"environment_id": str(manifest.get("environment_id", "")), "quality": str(_stage.get("quality")),
		"projection": str(manifest.get("projection", "")), "motion_source": "benchmark_visual_fixture",
		"authoritative_physics": false, "requested_viewport": [1920, 1080],
		"logical_viewport": [root.get_visible_rect().size.x, root.get_visible_rect().size.y],
		"readback_size": [_capture_image_size.x, _capture_image_size.y],
		"manifest_path": environment_source.get("path", ""), "manifest_sha256": environment_source.get("sha256", ""),
		"transition_from_environment": _transition_from_environment if phase == "transition" else "",
		"transition_to_environment": scenario.get("environment_id", "") if phase == "transition" else "",
		"requested_rendering_method": "forward_plus", "frame_cap": Engine.max_fps,
		"source_identity": _source_identity.duplicate(true), "headless_orchestration": _headless_smoke
	}, true)
	_telemetry.set_context(context)

func _finish(completed: bool) -> void:
	if _finishing: return
	_finishing = true
	_capture_ended_us = Time.get_ticks_usec()
	if is_instance_valid(_telemetry): _telemetry.enabled = false
	_update_overlay("Saving captured observations", 1.0 if completed else 0.0, 0.0)
	# A requested close/Escape finishes any pending scene handoff before retiring it.
	_streamer_shutdown_observation["before_transition_drain"] = _streamer_observation()
	_transition_pending_at_shutdown = is_instance_valid(_stage) and bool(_stage.get("_transition_busy"))
	var drain_started: int = Time.get_ticks_usec()
	while is_instance_valid(_stage) and bool(_stage.get("_transition_busy")) and _elapsed(drain_started) < 10.0:
		await process_frame
	if is_instance_valid(_stage) and bool(_stage.get("_transition_busy")):
		_transition_drained = false
		_errors.append("Pending transition did not drain before shutdown.")
	_streamer_shutdown_observation["after_transition_drain"] = _streamer_observation()
	if not _headless_smoke and DisplayServer.get_name() != "headless" and _output_prepared:
		await RenderingServer.frame_post_draw
		_capture_image_size = await _save_view("final_view.png")
	if _capture_started_us > 0:
		await _archive_samples("capture_complete", false)
	var result: Dictionary = _export_observations(completed)
	print("ES_VISUAL_BENCHMARK=" + JSON.stringify(result))
	if is_instance_valid(_stage): _stage.queue_free()
	await process_frame
	await process_frame
	quit(0 if _errors.is_empty() else 1)

func _streamer_observation() -> Dictionary:
	# Sparse, copied observations only: no per-frame polling or retained resource references.
	if not is_instance_valid(_stage):
		return {"available": false, "reason": "stage_unavailable"}
	var streamer: Node = _stage.get("streamer")
	if not is_instance_valid(streamer) or not streamer.has_method("get_status"):
		return {"available": false, "reason": "streamer_status_unavailable"}
	return {"available": true, "observed_us": Time.get_ticks_usec(),
		"status": streamer.get_status().duplicate(true),
		"scope": "Controller references and request counts before stage retirement; not driver residency."}

func _export_observations(completed: bool) -> Dictionary:
	var summary: Dictionary = _telemetry.get_summary() if is_instance_valid(_telemetry) else {}
	var samples: Array[Dictionary] = _telemetry.get_raw_samples() if is_instance_valid(_telemetry) else []
	var segments: Array[Dictionary] = _segment_summaries(summary.get("context_segments", []), samples)
	var classification: String = str(_renderer_identity.get("classification", "renderer_unknown"))
	var status: String = "COMPLETED_OBSERVATION" if completed else ("CANCELLED_PARTIAL_OBSERVATION" if _cancelled else "FAILED")
	if not _errors.is_empty(): status = "FAILED"
	if _headless_smoke: status = "HEADLESS_ORCHESTRATION_ONLY" if _errors.is_empty() else "FAILED"
	var benchmark: Dictionary = {
		"schema_version": 1, "status": status, "renderer_classification": classification,
		"requested_dwell_s": _seconds, "single_initial_warmup_s": _warmup_s,
		"warmup_observation": _warmup_observation.duplicate(true),
		"boundary_observations": _boundary_observations.duplicate(true),
		"streamer_shutdown_observation": _streamer_shutdown_observation.duplicate(true),
		"archive_phase_totals": _phase_archive_coverage(),
		"capture_wall_duration_s": float(maxi(0, _capture_ended_us - _capture_started_us)) / 1000000.0 if _capture_started_us > 0 else 0.0,
		"headless_orchestration": _headless_smoke, "cancelled": _cancelled,
		"transition_pending_at_shutdown": _transition_pending_at_shutdown, "transition_drained": _transition_drained,
		"source_identity": _source_identity, "scenarios": _scenarios, "scenario_receipts": _scenario_receipts,
		"archive_chunks": _archive_chunks.duplicate(true), "archived_frame_count": _archive_written_frames,
		"archive_missing_frames": _archive_missing_frames,
		"archive_write_failures": _archive_write_failures,
		"raw_history_complete_on_disk": _archive_missing_frames == 0 and _archive_write_failures == 0 and _archive_next_serial == int(summary.get("samples_recorded", 0)),
		"cumulative_summary_scope": "Retained ring tail only; inspect archive_chunks for the entire campaign and each scene/quality.",
		"scenario_archive_coverage": _scenario_archive_coverage(),
		"actual_readback_size": [_capture_image_size.x, _capture_image_size.y],
		"readback_performed": _capture_image_size != Vector2i.ZERO,
		"logical_viewport_size": [root.get_visible_rect().size.x, root.get_visible_rect().size.y],
		"requested_readback_size": [1920, 1080], "sample_capacity": _capture_capacity, "maximum_sample_capacity": SAMPLE_CAPACITY,
		"requested_rendering_method": "forward_plus", "frame_cap": Engine.max_fps,
		"vsync_mode": DisplayServer.window_get_vsync_mode(root.get_window_id()) if DisplayServer.get_name() != "headless" else null,
		"renderer": _renderer_identity.duplicate(true),
		"motion": "Read-only visual fixture: continuous actor, camera and survey-light paths; no physics simulation.",
		"duration_semantics": "Requested seconds are sustained dwell divided across scenarios. Initial warmup, conservative capture/transition boundaries, scene transitions and checkpoint work are retained as separate raw phases and add to captured wall duration.",
		"render_timestamp_alignment": "Viewport GPU and render-CPU results may describe earlier frames. No API frame identifier is available; retained boundary phases reduce contamination but do not prove exact wall/GPU alignment.",
		"quantile_scope": "Exact nearest-rank quantiles per retained context segment and archived chunk. A view split across chunks has separate exact distributions; no combined quantile is invented.",
		"checkpoint_overhead": "Trace exports are labelled capture_export and retained in raw history. Compare sustained_motion separately; transitions are preserved. Final export after capture is not timed.",
		"automatic_target_acceptance": false, "errors": _errors.duplicate(),
		"output_directory": ProjectSettings.globalize_path(_output)
	}
	summary["benchmark"] = benchmark
	summary["segments"] = segments
	summary["samples"] = samples
	if not _output.is_empty() and _prepare_output():
		_write_frames_csv(_output.path_join("frames.csv"), summary.get("context_segments", []), samples)
		_write_segments_csv(_output.path_join("segments.csv"), segments)
		benchmark["errors"] = _errors.duplicate()
		if not _errors.is_empty():
			status = "FAILED"
			benchmark["status"] = status
		_write_json(_output.path_join("observations.json"), summary)
		benchmark["errors"] = _errors.duplicate()
		if not _errors.is_empty():
			status = "FAILED"
			benchmark["status"] = status
		_write_json(_output.path_join("benchmark_index.json"), benchmark)
	return {"status": status, "output_directory": benchmark["output_directory"], "retained_frames": samples.size(),
		"segments": segments.size(), "errors": _errors.duplicate(), "classification": classification,
		"hardware_performance_acceptance": "NOT_CLAIMED", "headless_orchestration": _headless_smoke}

func _phase_archive_coverage() -> Dictionary:
	var totals: Dictionary = {}
	for chunk: Dictionary in _archive_chunks:
		for segment: Dictionary in chunk.get("segments", []):
			var phase: String = str(segment.get("context", {}).get("benchmark_phase", "unknown"))
			if not totals.has(phase):
				totals[phase] = {"frames": 0, "wall_interval_sum_s": 0.0}
			totals[phase]["frames"] += int(segment.get("frames", 0))
			totals[phase]["wall_interval_sum_s"] += float(segment.get("wall_duration_s", 0.0))
	return totals

func _maybe_archive() -> float:
	if _telemetry.get_recorded_sample_count() - _archive_next_serial >= _archive_sample_target:
		var started: int = Time.get_ticks_usec()
		await _archive_samples("bounded_periodic_checkpoint")
		return _elapsed(started)
	return 0.0

func _archive_samples(reason: String, measure_export: bool = true) -> void:
	var end_serial: int = _telemetry.get_recorded_sample_count()
	if end_serial <= _archive_next_serial: return
	if _archive_chunks.size() >= MAX_ARCHIVE_CHUNKS:
		_fail("Trace checkpoint capacity reached; remaining raw history is explicitly incomplete.")
		_cancelled = true
		return
	var samples: Array[Dictionary] = _telemetry.get_raw_samples_since(_archive_next_serial)
	var membership: Dictionary = {}
	for sample: Dictionary in samples:
		var id: int = int(sample["context_segment"])
		membership[id] = int(membership.get(id, 0)) + 1
	var contexts: Array[Dictionary] = []
	for context: Dictionary in _telemetry.get_context_segments():
		if membership.has(int(context["id"])):
			context["retained_frames"] = membership[int(context["id"])]
			contexts.append(context)
	var segments: Array[Dictionary] = _segment_summaries(contexts, samples)
	var expected: int = end_serial - _archive_next_serial
	var missing: int = maxi(0, expected - samples.size())
	_archive_missing_frames += missing
	var number: int = _archive_chunks.size()
	var directory: String = _output.path_join("chunks")
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory)) != OK:
		_fail("Cannot create raw trace checkpoint directory.")
		_cancelled = true
		return
	var json_name: String = "chunk_%05d.json" % number
	var csv_name: String = "chunk_%05d.csv" % number
	var record: Dictionary = {
		"schema_version": 1, "chunk_index": number, "reason": reason,
		"first_serial_requested": _archive_next_serial, "end_serial_exclusive": end_serial,
		"expected_frames": expected, "frames": samples.size(), "missing_frames": missing,
		"raw_range_complete": missing == 0, "context_segments": contexts, "segments": segments,
		"renderer": _renderer_identity, "source_identity": _source_identity,
		"automatic_target_acceptance": false, "samples": samples
	}
	var previous_phase: String = _active_phase
	if measure_export: _set_context("capture_export")
	var started: int = Time.get_ticks_usec()
	var errors_before: int = _errors.size()
	_write_json(directory.path_join(json_name), record)
	_write_frames_csv(directory.path_join(csv_name), contexts, samples)
	var write_succeeded: bool = _errors.size() == errors_before
	if not write_succeeded:
		_archive_write_failures += 1
		_cancelled = true
	else:
		_archive_written_frames += samples.size()
	_archive_chunks.append({
		"chunk_index": number, "reason": reason, "json": "chunks/" + json_name, "csv": "chunks/" + csv_name,
		"first_serial_requested": _archive_next_serial, "end_serial_exclusive": end_serial,
		"expected_frames": expected, "frames": samples.size(), "missing_frames": missing,
		"raw_range_complete": missing == 0, "segments": segments,
		"write_succeeded": write_succeeded,
		"json_sha256": FileAccess.get_sha256(directory.path_join(json_name)) if write_succeeded else "UNAVAILABLE",
		"csv_sha256": FileAccess.get_sha256(directory.path_join(csv_name)) if write_succeeded else "UNAVAILABLE",
		"export_wall_ms": float(Time.get_ticks_usec() - started) / 1000.0
	})
	_archive_next_serial = end_serial
	if measure_export:
		# process_frame is emitted before node processing. Two yields guarantee the
		# interval containing synchronous export work is sampled as capture_export.
		await process_frame
		await process_frame
		_set_context(previous_phase)

func _scenario_archive_coverage() -> Array[Dictionary]:
	var groups: Dictionary = {}
	for index: int in _scenarios.size():
		groups[index] = {"scenario_index": index, "scenario": _scenarios[index], "frames": 0,
			"sustained_motion_frames": 0, "transition_frames": 0, "capture_export_frames": 0,
			"chunks": [], "exact_segment_distributions": []}
	for chunk: Dictionary in _archive_chunks:
		for segment: Dictionary in chunk["segments"]:
			var index: int = int(segment["context"].get("scenario_index", -1))
			if not groups.has(index): continue
			var group: Dictionary = groups[index]
			group["frames"] += int(segment["frames"])
			var phase: String = str(segment["context"].get("benchmark_phase", ""))
			if phase in ["sustained_motion", "transition", "capture_export"]:
				group[phase + "_frames"] += int(segment["frames"])
			if not int(chunk["chunk_index"]) in group["chunks"]:
				group["chunks"].append(int(chunk["chunk_index"]))
			if phase == "sustained_motion":
				group["exact_segment_distributions"].append({"chunk": chunk["chunk_index"], "segment": segment["id"],
					"frames": segment["frames"], "wall_frame_ms": segment["wall_frame_ms"], "gpu_ms": segment["gpu_ms"]})
	var result: Array[Dictionary] = []
	for index: int in _scenarios.size():
		var group: Dictionary = groups[index]
		group["no_sustained_samples"] = int(group["sustained_motion_frames"]) == 0
		group["quantiles_split_across_chunks"] = group["exact_segment_distributions"].size() > 1
		result.append(group)
	return result

func _segment_summaries(context_segments: Array, samples: Array[Dictionary]) -> Array[Dictionary]:
	var groups: Dictionary = {}
	for segment: Dictionary in context_segments:
		groups[int(segment["id"])] = {"id": segment["id"], "context": segment["context"], "wall": [], "gpu": [], "cpu": []}
	for sample: Dictionary in samples:
		var id: int = int(sample["context_segment"])
		if not groups.has(id): continue
		groups[id]["wall"].append(float(sample["wall_frame_ms"]))
		if sample["gpu_ms"] != null: groups[id]["gpu"].append(float(sample["gpu_ms"]))
		if sample["render_cpu_plus_setup_ms"] != null: groups[id]["cpu"].append(float(sample["render_cpu_plus_setup_ms"]))
	var result: Array[Dictionary] = []
	var ids: Array = groups.keys()
	ids.sort()
	for id: int in ids:
		var group: Dictionary = groups[id]
		var duration: float = 0.0
		for value: float in group["wall"]: duration += value / 1000.0
		result.append({"id": id, "context": group["context"], "frames": group["wall"].size(),
			"wall_duration_s": duration, "wall_frame_ms": _distribution(group["wall"]),
			"gpu_ms": _distribution(group["gpu"]), "render_cpu_ms": _distribution(group["cpu"])})
	return result

func _write_frames_csv(path: String, context_segments: Array, samples: Array[Dictionary]) -> void:
	var contexts: Dictionary = {}
	for segment: Dictionary in context_segments: contexts[int(segment["id"])] = segment["context"]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail("Cannot write frames.csv: " + str(FileAccess.get_open_error()))
		return
	file.store_csv_line(PackedStringArray(["sample_serial", "context_segment", "timestamp_us", "wall_frame_ms", "gpu_ms", "render_cpu_plus_setup_ms", "environment_id", "quality", "phase"]))
	for sample: Dictionary in samples:
		var context: Dictionary = contexts.get(int(sample["context_segment"]), {})
		file.store_csv_line(PackedStringArray([str(sample["sample_serial"]), str(sample["context_segment"]), str(sample["timestamp_us"]),
			str(sample["wall_frame_ms"]), _optional(sample["gpu_ms"]), _optional(sample["render_cpu_plus_setup_ms"]),
			str(context.get("environment_id", "")), str(context.get("quality", "")), str(context.get("benchmark_phase", ""))]))
	file.flush()
	if file.get_error() != OK: _fail("Cannot finish frames.csv: " + str(file.get_error()))
	file.close()

func _write_segments_csv(path: String, segments: Array[Dictionary]) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail("Cannot write segments.csv: " + str(FileAccess.get_open_error()))
		return
	file.store_csv_line(PackedStringArray(["segment", "environment_id", "quality", "phase", "frames", "wall_duration_s", "wall_p50_ms", "wall_p95_ms", "wall_p99_ms", "wall_max_ms", "gpu_p50_ms", "gpu_p95_ms", "gpu_p99_ms", "gpu_samples"]))
	for segment: Dictionary in segments:
		var context: Dictionary = segment["context"]
		var wall: Dictionary = segment["wall_frame_ms"]
		var gpu: Dictionary = segment["gpu_ms"]
		file.store_csv_line(PackedStringArray([str(segment["id"]), str(context.get("environment_id", "")), str(context.get("quality", "")),
			str(context.get("benchmark_phase", "")), str(segment["frames"]), str(segment["wall_duration_s"]),
			_optional(wall["p50"]), _optional(wall["p95"]), _optional(wall["p99"]), _optional(wall["max"]),
			_optional(gpu["p50"]), _optional(gpu["p95"]), _optional(gpu["p99"]), str(gpu["count"])]))
	file.flush()
	if file.get_error() != OK: _fail("Cannot finish segments.csv: " + str(file.get_error()))
	file.close()

func _write_json(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail("Cannot write observation file: " + path)
		return
	file.store_string(JSON.stringify(value, "\t", true, true))
	file.flush()
	if file.get_error() != OK: _fail("Cannot finish observation file: " + path)
	file.close()

func _save_view(filename: String) -> Vector2i:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		_fail("Rendered screenshot readback is empty.")
		return Vector2i.ZERO
	var error: Error = image.save_png(_output.path_join(filename))
	if error != OK: _fail("Cannot save rendered view: " + str(error))
	return image.get_size()

func _prepare_output() -> bool:
	if _output_prepared: return true
	# Repeating the owner's launcher must retain earlier successful and adverse
	# observations. A populated capture directory gets a new timestamped child.
	if FileAccess.file_exists(_output.path_join("benchmark_index.json")) or FileAccess.file_exists(_output.path_join("observations.json")):
		var original: String = _output
		var stamp: String = Time.get_datetime_string_from_system(true).replace(":", "-")
		_output = original.path_join("run-" + stamp)
		var suffix: int = 1
		while DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(_output)):
			_output = original.path_join("run-" + stamp + "-" + str(suffix))
			suffix += 1
	var error: Error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_output))
	if error != OK:
		_fail("Cannot create benchmark output directory: " + str(error))
		return false
	_output_prepared = true
	return true

func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	root.add_child(layer)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	panel.offset_left = 26
	panel.offset_right = -26
	panel.offset_top = 20
	panel.offset_bottom = 112
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.018, 0.030, 0.035, 0.86)
	style.border_color = Color(0.26, 0.34, 0.33, 0.8)
	style.set_border_width_all(1)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	panel.add_child(row)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	_title_label = _label("ENTROPY STATION  ·  SUSTAINED VISUAL SURVEY", 17)
	column.add_child(_title_label)
	_status_label = _label("Preparing the exhibition", 21)
	column.add_child(_status_label)
	_detail_label = _label("Escape cancels and saves partial observations", 13)
	_detail_label.modulate = Color(0.66, 0.73, 0.72)
	column.add_child(_detail_label)
	_progress = ProgressBar.new()
	_progress.max_value = 1.0
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(320, 6)
	column.add_child(_progress)
	var cancel := Button.new()
	cancel.text = "Cancel & save  ·  Esc"
	cancel.custom_minimum_size.x = 180
	cancel.pressed.connect(func(): _cancelled = true)
	row.add_child(cancel)

func _update_overlay(title: String, fraction: float, remaining: float) -> void:
	if not is_instance_valid(_status_label): return
	# The observer should not repeatedly query the driver or rebuild text every
	# frame. Five UI updates/second retain readable progress with bounded overhead.
	var now: int = Time.get_ticks_usec()
	if title == _overlay_title and now - _overlay_last_us < 200000: return
	_overlay_last_us = now
	_overlay_title = title
	_status_label.text = title
	_progress.value = clampf(fraction, 0.0, 1.0)
	var label: String = str(_renderer_identity.get("classification", "renderer_unknown")).replace("_", " ")
	_detail_label.text = "%s  ·  %s  ·  %d / %d views  ·  ≈ %.0f s dwell remaining  ·  Esc saves partial results" % [
		label, str(_stage.get("quality")) if is_instance_valid(_stage) else _quality,
		mini(_scenario_index + 1, _scenarios.size()), _scenarios.size(), maxf(0.0, remaining)]

func _poll_cancel() -> void:
	if Input.is_physical_key_pressed(KEY_ESCAPE): _cancelled = true

func _fail(message: String) -> void:
	_errors.append(message)
	push_error(message)

static func _read_source_identity() -> Dictionary:
	var path: String = "res://presentation/exhibition/BUILD_IDENTITY.json"
	if FileAccess.file_exists(path):
		var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if value is Dictionary:
			var identity: Dictionary = value.duplicate(true)
			identity["identity_file_sha256"] = FileAccess.get_sha256(path)
			return identity
	return {"source_commit": "UNRECORDED_SOURCE_CHECKOUT", "source_tree": "UNRECORDED", "qualification": "Source identity file not supplied"}

static func _distribution(values: Array) -> Dictionary:
	var sorted: Array[float] = []
	sorted.assign(values)
	sorted.sort()
	if sorted.is_empty(): return {"count": 0, "p50": null, "p95": null, "p99": null, "max": null}
	return {"count": sorted.size(), "p50": TELEMETRY.percentile(sorted, 0.5), "p95": TELEMETRY.percentile(sorted, 0.95), "p99": TELEMETRY.percentile(sorted, 0.99), "max": sorted[-1]}

static func _optional(value: Variant) -> String:
	return "" if value == null else str(value)

static func _elapsed(started_us: int) -> float:
	return float(Time.get_ticks_usec() - started_us) / 1000000.0

static func _label(value: String, size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color(0.91, 0.88, 0.81))
	return label
