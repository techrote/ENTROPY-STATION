extends SceneTree
## Actual rendering of explicit donor laboratories and completed-state interlocks.
## These receipts do not admit the donors as registered production environments.
const Scene = preload("res://scenes/laboratories/environmental_006/atlas.tscn")
const Catalogue: String = "res://content/environments_006/studies/catalogue.json"
var output: String = "out/es006-machinery/studies-render"
var checks: Array[Dictionary] = []
var captures: Array[Dictionary] = []
var commands: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, name_value: String, detail: Variant = null) -> void:
	checks.append({"passed": ok, "name": name_value, "detail": detail})
	if not ok:
		push_error("MACHINERY006 STUDIES: " + name_value)

func _command(stage: Node, machine_id: String, command: String, accepted: bool) -> void:
	var result: Dictionary = stage.request_machine_command(machine_id, command)
	_check(result.ok, machine_id + " issues request: " + command)
	_check(bool(stage.last_command.get("accepted", false)) == accepted, machine_id + " fixture response: " + command, stage.last_command)
	commands.append(stage.last_command.duplicate(true))

func _complete(stage: Node, seconds: float = 2.0) -> void:
	for tick in int(seconds * 60.0):
		stage.fixture.advance(1.0 / 60.0)
	stage.machinery.apply_interpolation(1.0)

func _capture(stage: Node, name_value: String) -> Image:
	for frame in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var path: String = output.path_join(name_value + ".png")
	_check(image.save_png(path) == OK, "study capture: " + name_value)
	captures.append({"name": name_value, "path": path, "sha256": FileAccess.get_sha256(path),
		"state": stage.fixture.export_state(), "diagnostics": stage.machinery.get_diagnostics()})
	return image

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output = argument.substr(9)
	DirAccess.make_dir_recursive_absolute(output)
	if DisplayServer.get_name() == "headless":
		push_error("Actual rendered display required for study evidence.")
		quit(2)
		return
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	var stage = Scene.instantiate()
	stage.catalogue_path = Catalogue
	stage.session_path = "user://environmental_006/tests/isolated-studies.json"
	root.add_child(stage)
	await process_frame
	_check(stage.ready_ok and stage.catalogue.size() == 2, "isolated two-study catalogue loads", stage.last_error)
	if not stage.ready_ok:
		_finish(stage)
		return
	stage.set_presentation_visible(false)
	stage.set_paused(true)
	stage.spatial.set_camera_follow(false)
	stage.set_quality("balanced")
	stage.set_effects_enabled(true)
	stage.set_debug_view("lit")
	var mirror: String = "pale_switchyard_mirror"
	var base_before: Dictionary = stage.machinery.get_registered_point(mirror, "mirror_donor", [866, 408])
	var unaligned: Image = await _capture(stage, "pale_unaligned_receiver_off")
	_command(stage, mirror, "toggle", true)
	_complete(stage)
	var base_after: Dictionary = stage.machinery.get_registered_point(mirror, "mirror_donor", [866, 408])
	_check(_distance(base_before.art_position_m, base_after.art_position_m) < 0.00001, "mirror pivot stays fixed in actual carrier transform")
	var aligned_state: Dictionary = stage.fixture.get_state(mirror)
	_check(aligned_state.sensor_accessible and aligned_state.illumination_fraction > 0.9, "completed mirror angle enables explicit receiver")
	var aligned: Image = await _capture(stage, "pale_aligned_receiver_on")
	var alignment_difference: Dictionary = _difference(unaligned, aligned)
	_check(alignment_difference.changed_samples > 100, "mirror orientation and receiver change actual rendered pixels", alignment_difference)
	var restore: Dictionary = stage.fixture.export_state()
	_command(stage, mirror, "toggle_power", true)
	_check(not stage.fixture.get_state(mirror).sensor_accessible, "power loss disables the angle-gated receiver")
	var without_power: Image = await _capture(stage, "pale_power_lost_receiver_off")
	_check(_difference(aligned, without_power).changed_samples > 4, "receiver power loss changes actual rendered pixels at fixed angle")
	_command(stage, mirror, "toggle", false)
	_command(stage, mirror, "toggle_power", true)
	_command(stage, mirror, "damage", true)
	_command(stage, mirror, "toggle", false)
	_command(stage, mirror, "repair", true)
	var old_generation: int = int(stage.machinery.get_snapshot(mirror).generation)
	_check(stage.fixture.restore_state(restore).ok, "validated lab restore succeeds")
	_check(int(stage.machinery.get_snapshot(mirror).generation) > old_generation, "restore advances the presentation source generation")
	_check(stage.fixture.get_state(mirror).sensor_accessible, "restored accepted state re-enables receiver")
	await _capture(stage, "pale_restored_aligned")
	_check(stage.load_environment_index(1), "isolated membrane study loads", stage.last_error)
	stage.set_paused(true)
	stage.spatial.set_camera_follow(false)
	var membrane: String = "breath_cistern_membrane"
	var pressurized_state: Dictionary = stage.fixture.get_state(membrane)
	_check(pressurized_state.pressure_delta_pa == 20000.0 and pressurized_state.pressure_boundary == "sealed", "declared fixture starts sealed at 20 kPa differential")
	var pressurized: Image = await _capture(stage, "breath_pressurized_extended")
	_command(stage, membrane, "toggle", false)
	_complete(stage)
	_check(stage.fixture.get_state(membrane) == pressurized_state, "refused pressure command leaves accepted state unchanged")
	var refused: Image = await _capture(stage, "breath_refused_same_state")
	_check(_difference(pressurized, refused).changed_samples == 0, "pressure rejection holds actual graphical pose without predicted movement")
	_command(stage, membrane, "equalize", true)
	_check(stage.fixture.get_state(membrane).pressure_delta_pa == 0.0, "explicit lab equalization clears only declared pressure differential")
	_command(stage, membrane, "toggle", true)
	_complete(stage)
	var open: Dictionary = stage.fixture.get_state(membrane)
	_check(open.pressure_boundary == "open" and open.passable and open.position_fraction == 1.0, "accepted completion opens declared boundary and laboratory gate")
	var retracted: Image = await _capture(stage, "breath_equalized_retracted")
	_check(_difference(pressurized, retracted).changed_samples > 100, "membrane translation and boundary indicator change actual rendered pixels")
	stage.set_presentation_visible(true)
	stage.set_lab_visible(true)
	await _capture(stage, "breath_labelled_controls")
	_finish(stage)

func _finish(stage: Node) -> void:
	var failed: int = 0
	for check: Dictionary in checks:
		if not check.passed:
			failed += 1
	var report: Dictionary = {"suite": "machinery006-studies-render", "checks": checks,
		"passed": checks.size() - failed, "failed": failed, "captures": captures, "commands": commands,
		"renderer": RenderingServer.get_current_rendering_method(), "device": RenderingServer.get_video_adapter_name(),
		"render_evidence": true, "production_location_admission": false, "physical_authority_claim": false,
		"limits": ["Isolated unchanged atlas donors retain their documented alpha and registration defects.",
			"Fixed pivot is laboratory image-plane staging, not recovered geometry or ray-traced mirror optics.",
			"Pressure interlock belongs to a declared standalone fixture; translucent donor art is not a pressure seal."]}
	var file := FileAccess.open(output.path_join("studies-render.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	print(JSON.stringify({"suite": report.suite, "passed": report.passed, "failed": failed, "captures": captures.size()}))
	stage.queue_free()
	await process_frame
	quit(0 if failed == 0 else 1)

static func _distance(a: Array, b: Array) -> float:
	return Vector3(a[0], a[1], a[2]).distance_to(Vector3(b[0], b[1], b[2]))

static func _difference(before: Image, after: Image) -> Dictionary:
	var changed: int = 0
	var maximum: float = 0.0
	for y in range(0, before.get_height(), 3):
		for x in range(0, before.get_width(), 3):
			var a: Color = before.get_pixel(x, y)
			var b: Color = after.get_pixel(x, y)
			var distance: float = maxf(absf(a.r-b.r), maxf(absf(a.g-b.g), absf(a.b-b.b)))
			if distance > 0.025:
				changed += 1
			maximum = maxf(maximum, distance)
	return {"changed_samples": changed, "maximum_rgb_difference": maximum, "stride_px": 3, "threshold": 0.025}
