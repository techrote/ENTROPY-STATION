extends SceneTree
## Bounded full-history owner observation. No software/hardware performance admission.
const Scene = preload("res://scenes/laboratories/environmental_006/atlas.tscn")
const Telemetry = preload("res://presentation/telemetry/frame_telemetry.gd")
var total_seconds: float = 300.0
var warmup_seconds: float = 3.0
var quality: String = "balanced"
var environment_index: int = -1
var sweep_quality: bool = false
var output: String = "user://environmental006_benchmarks"
var headless_smoke: bool = false
var stage: Node3D
var cancelled: bool = false
var errors: Array[String] = []
var scenarios: Array[Dictionary] = []
var chunks: Array[Dictionary] = []
var pending: Array[Dictionary] = []
var frame_serial: int = 0
var last_time_us: int = 0
var phase: String = "startup"
var scenario_index: int = -1
var csv: FileAccess
var started_us: int = 0
var cancelled_at: String = ""
var source_identity: Dictionary = {}
var manifest_hashes: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seconds="): total_seconds = argument.trim_prefix("--seconds=").to_float()
		elif argument.begins_with("--warmup="): warmup_seconds = argument.trim_prefix("--warmup=").to_float()
		elif argument.begins_with("--quality="): quality = argument.trim_prefix("--quality=")
		elif argument.begins_with("--environment="): environment_index = argument.trim_prefix("--environment=").to_int()
		elif argument.begins_with("--output="): output = argument.trim_prefix("--output=")
		elif argument == "--sweep-quality": sweep_quality = true
		elif argument == "--headless-smoke": headless_smoke = true
	if not is_finite(total_seconds) or total_seconds < 1.0 or total_seconds > 7200.0 or not is_finite(warmup_seconds) or warmup_seconds < 0 or warmup_seconds > 120:
		printerr("Benchmark seconds must be 1..7200 and warmup 0..120")
		quit(2)
		return
	if quality not in ["performance", "balanced", "full"]:
		printerr("Unsupported quality")
		quit(2)
		return
	if DisplayServer.get_name() == "headless" and not headless_smoke:
		printerr("Rendered observation requires a display. Use explicit --headless-smoke for a functional probe.")
		quit(2)
		return
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	auto_accept_quit = false
	root.close_requested.connect(func(): cancelled = true)
	if headless_smoke:
		Engine.max_fps = 60
		total_seconds = minf(total_seconds, 2.0)
		warmup_seconds = minf(warmup_seconds, 0.1)
	var directory: String = "observation-" + Time.get_datetime_string_from_system(true).replace(":", "-") + "-" + str(Time.get_ticks_usec())
	output = output.path_join(directory)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output)) != OK:
		printerr("Cannot create benchmark output")
		quit(2)
		return
	stage = Scene.instantiate()
	root.add_child(stage)
	await process_frame
	if not stage.ready_ok:
		errors.append("Atlas intake failed: " + str(stage.last_error))
		await finish()
		return
	stage.set_process_unhandled_key_input(false)
	stage.set_presentation_visible(false)
	stage.telemetry.enabled = false
	stage.telemetry.start_capture(0, 36000)
	var identity_path := "res://presentation/atlas_006/BUILD_IDENTITY.json"
	if FileAccess.file_exists(identity_path):
		var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(identity_path))
		if value is Dictionary: source_identity = value
	source_identity["benchmark_script_sha256"] = FileAccess.get_sha256("res://presentation/atlas_006/benchmark.gd")
	source_identity["catalogue_sha256"] = FileAccess.get_sha256(stage.catalogue_path)
	for entry: Dictionary in stage.catalogue:
		for key: String in ["manifest", "machinery", "spatial"]:
			manifest_hashes[str(entry[key])] = FileAccess.get_sha256(str(entry[key]))
	var indices: Array[int] = []
	if environment_index >= 0:
		if environment_index >= stage.catalogue.size():
			errors.append("Requested location is outside the catalogue")
			await finish()
			return
		indices.append(environment_index)
	else:
		for index in stage.catalogue.size(): indices.append(index)
	var qualities: Array = ["performance", "balanced", "full"] if sweep_quality else [quality]
	for index in indices:
		for selected_quality: String in qualities:
			scenarios.append({"environment_index": index, "environment_id": stage.catalogue[index].id,
				"quality": selected_quality, "requested_dwell_s": total_seconds / float(indices.size() * qualities.size()),
				"completed": false})
	csv = FileAccess.open(output.path_join("frames.csv"), FileAccess.WRITE)
	if csv == null:
		errors.append("Cannot open the full-history frame ledger")
		await finish()
		return
	csv.store_csv_line(PackedStringArray(["serial", "timestamp_us", "scenario", "environment_id", "quality", "phase", "wall_frame_ms", "gpu_ms", "render_cpu_plus_setup_ms"]))
	started_us = Time.get_ticks_usec()
	last_time_us = started_us
	for index in scenarios.size():
		if cancelled: break
		scenario_index = index
		var scenario: Dictionary = scenarios[index]
		phase = "transition"
		var load_started: int = Time.get_ticks_usec()
		if not stage.load_environment_index(int(scenario.environment_index)):
			errors.append("Location load failed: " + str(stage.last_error))
			break
		stage.set_quality(str(scenario.quality))
		stage.set_effects_enabled(true)
		stage.set_debug_view("lit")
		stage.spatial.set_enabled_input(false)
		stage.spatial.teleport_to_anchor("entry")
		scenario["load_wall_ms"] = float(Time.get_ticks_usec() - load_started) / 1000.0
		await observe_frame()
		phase = "warmup"
		var warmup_started: int = Time.get_ticks_usec()
		var warmup_frames: int = 0
		while not cancelled and (elapsed(warmup_started) < warmup_seconds or warmup_frames < 3):
			await observe_frame()
			warmup_frames += 1
		scenario["warmup_wall_s"] = elapsed(warmup_started)
		phase = "sustained"
		var dwell_started: int = Time.get_ticks_usec()
		var command_sent: bool = false
		var start_serial: int = frame_serial
		while not cancelled and elapsed(dwell_started) < float(scenario.requested_dwell_s):
			var age: float = elapsed(dwell_started)
			# Inputs still enter the ordinary collision fixture. Reversals avoid walking
			# forever into a route boundary; this is a repeatable observation, not AI.
			var direction: float = 1.0 if fmod(age, 8.0) < 4.0 else -1.0
			stage.spatial.set_fixture_controls(Vector2(direction, 0.0))
			if not command_sent and age >= minf(2.0, float(scenario.requested_dwell_s) * 0.3):
				var machine: Dictionary = stage.machinery.get_package().mechanisms[0]
				scenario["command_request"] = stage.request_machine_command(str(machine.id), str(machine.get("default_command", "toggle")))
				scenario["command_receipt"] = stage.last_command.duplicate(true)
				command_sent = true
			await observe_frame()
		stage.spatial.clear_fixture_controls()
		scenario["actual_dwell_s"] = elapsed(dwell_started)
		scenario["first_sustained_serial"] = start_serial
		scenario["last_sustained_serial"] = frame_serial - 1
		scenario["completed"] = not cancelled
		phase = "capture"
		if not headless_smoke and not cancelled:
			# observe_frame has just returned from frame_post_draw. Capture that frame
			# directly; another unobserved await would silently merge two presents.
			var image := root.get_texture().get_image()
			var name_value := "%02d-%s.png" % [index, str(scenario.environment_id).trim_prefix("es:")]
			if image.save_png(output.path_join(name_value)) == OK:
				scenario["capture"] = {"path": name_value, "sha256": FileAccess.get_sha256(output.path_join(name_value)), "size_px": [image.get_width(), image.get_height()]}
			else: errors.append("Could not save rendered scenario capture")
		await observe_frame()
		flush_chunk()
		write_index(false)
	await finish()

func observe_frame() -> void:
	await process_frame
	if not headless_smoke: await RenderingServer.frame_post_draw
	if Input.is_physical_key_pressed(KEY_ESCAPE):
		cancelled = true
		cancelled_at = phase
	var now: int = Time.get_ticks_usec()
	var wall_ms: float = float(now - last_time_us) / 1000.0
	last_time_us = now
	if wall_ms <= 0: return
	var gpu: float = -1.0
	var cpu: float = -1.0
	if not headless_smoke:
		gpu = RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		cpu = RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
		if cpu > 0: cpu += RenderingServer.get_frame_setup_time_cpu()
	var scenario: Dictionary = scenarios[scenario_index] if scenario_index >= 0 else {}
	var item := {"serial": frame_serial, "timestamp_us": now, "scenario": scenario_index,
		"environment_id": scenario.get("environment_id", ""), "quality": scenario.get("quality", quality),
		"phase": phase, "wall_frame_ms": wall_ms,
		"gpu_ms": gpu if gpu > 0 and is_finite(gpu) else null,
		"render_cpu_plus_setup_ms": cpu if cpu > 0 and is_finite(cpu) else null}
	pending.append(item)
	stage.telemetry.record_sample(wall_ms, gpu, cpu, now)
	csv.store_csv_line(PackedStringArray([str(frame_serial), str(now), str(scenario_index), str(item.environment_id), str(item.quality), phase,
		JSON.stringify(wall_ms), JSON.stringify(item.gpu_ms) if item.gpu_ms != null else "", JSON.stringify(item.render_cpu_plus_setup_ms) if item.render_cpu_plus_setup_ms != null else ""]))
	frame_serial += 1
	if frame_serial % 120 == 0: csv.flush()
	if pending.size() >= 2000: flush_chunk()

func flush_chunk() -> void:
	if pending.is_empty(): return
	var name_value := "frames-%04d.json" % chunks.size()
	var path: String = output.path_join(name_value)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		errors.append("Frame archive write failed")
		cancelled = true
		return
	file.store_string(JSON.stringify(pending) + "\n")
	file.flush()
	file.close()
	chunks.append({"path": name_value, "first_serial": pending[0].serial, "last_serial": pending[-1].serial,
		"count": pending.size(), "sha256": FileAccess.get_sha256(path)})
	pending.clear()
	if csv != null: csv.flush()

func write_index(complete: bool) -> void:
	var receipt := {"schema_version": 1, "mission": "ES-006", "source_identity": source_identity,
		"manifest_sha256": manifest_hashes, "renderer": Telemetry.get_renderer_identity(),
		"observation_start_us": started_us,
		"viewport_px": [root.size.x, root.size.y], "requested_total_dwell_s": total_seconds,
		"scenarios": scenarios, "frames_recorded": frame_serial, "chunks": chunks,
		"frame_csv_sha256": FileAccess.get_sha256(output.path_join("frames.csv")) if csv != null else "",
		"complete": complete, "cancelled": cancelled, "cancelled_at_phase": cancelled_at, "errors": errors,
		"headless_smoke": headless_smoke, "hardware_acceptance": false,
		"scope": "Actual displayed frame intervals plus viewport timestamps where available; no whole-GPU utilization claim.",
		"raw_history": "Every sampled frame retained, including transition, warmup, capture and adverse intervals.",
		"timestamp_alignment": "Viewport GPU timings may lag wall frames; use sustained scenario distributions."}
	var file := FileAccess.open(output.path_join("benchmark_index.json"), FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(receipt, "\t") + "\n")
	else: errors.append("Benchmark index write failed")

func finish() -> void:
	flush_chunk()
	if csv != null: csv.flush()
	write_index(true)
	if csv != null: csv.close()
	if is_instance_valid(stage):
		stage.queue_free()
		await process_frame
	print("ES006_BENCHMARK=" + JSON.stringify({"output": output, "frames": frame_serial, "cancelled": cancelled, "errors": errors}))
	quit(0 if errors.is_empty() else 1)

static func elapsed(start: int) -> float:
	return float(Time.get_ticks_usec() - start) / 1000000.0
