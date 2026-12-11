extends SceneTree
## Execute write/read separately: exact authored scenes, fixed-step thresholds,
## completed presentation poses and the actual native collision actor.

const Scene = preload("res://scenes/laboratories/environmental_006/atlas.tscn")
const CASES := [
	{"id": "curtain", "location": "es:low_bell_bunks", "machine": "low_bell_privacy_curtain", "component": "curtain", "point": [1510, 600], "threshold": 0.85, "before_ticks": 71, "gate": [1510, 814], "near": [1440, 814]},
	{"id": "divider", "location": "es:inversion_clinic", "machine": "inversion_clinic_divider", "component": "divider_frame", "point": [1300, 475], "threshold": 0.85, "before_ticks": 112, "gate": [1300, 472], "near": [1235, 486]},
	{"id": "membrane", "location": "es:breath_cistern_study", "machine": "breath_cistern_membrane", "component": "membrane_donor", "point": [850, 579], "threshold": 0.999, "before_ticks": 89, "gate": [850, 846], "near": [790, 846]}]
var phase: String = "read"
var directory: String = "res://out/es006-machinery-delegated-002/three-gate-matrix"
var capture: bool = false
var checks: Array[Dictionary] = []
var records: Dictionary = {}
var stage: Node3D

func _initialize() -> void:
	call_deferred("_run")

func check(label: String, value: bool, detail: Variant = null) -> void:
	checks.append({"name": label, "ok": value, "detail": detail})
	if not value: printerr("THREE GATE FAIL: " + label + " " + str(detail))

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--phase="): phase = argument.trim_prefix("--phase=")
		if argument.begins_with("--output="): directory = argument.trim_prefix("--output=")
		if argument == "--capture": capture = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	check("Phase is explicitly write or read", phase in ["write", "read"])
	if capture: check("Rendered capture uses actual display", DisplayServer.get_name() != "headless")
	if phase == "read":
		var prior: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("write.json")))
		check("Writer receipt exists and passed", prior is Dictionary and prior.get("status", "") == "PASS")
		if not prior is Dictionary:
			await _finish()
			return
		check("Writer and reader use distinct OS processes", int(prior.get("process_id", -1)) != OS.get_process_id())
		records = prior.get("records", {}).duplicate(true)
	for item: Dictionary in CASES:
		await _load(item)
		if not stage.ready_ok: continue
		if phase == "write": await _write(item)
		elif phase == "read":
			await _capture(item, "closed")
			await _read(item)
		stage.queue_free()
		await process_frame
		stage = null
	await _finish()

func _load(item: Dictionary) -> void:
	stage = Scene.instantiate()
	if item.id == "membrane": stage.catalogue_path = "res://content/environments_006/studies/catalogue.json"
	stage.session_path = directory.path_join("unused-default.json")
	root.add_child(stage)
	await process_frame
	check(item.id + " actual atlas initializes", stage.ready_ok, stage.last_error)
	if not stage.ready_ok: return
	var index: int = -1
	for candidate in stage.catalogue.size():
		if str(stage.catalogue[candidate].id) == str(item.location): index = candidate
	check(item.id + " actual authored location loads", index >= 0 and stage.load_environment_index(index))
	_pause()
	stage.set_presentation_visible(false)
	stage.spatial.set_camera_follow(false)
	stage.set_effects_enabled(false)
	for frame in 3: await physics_frame

func _pause() -> void:
	stage.set_physics_process(false)
	stage.spatial.set_physics_process(false)
	stage.spatial.set_camera_follow(false)

func _command(item: Dictionary, action: String, value: Variant = null) -> bool:
	var request: Dictionary = stage.request_machine_command(str(item.machine), action, value)
	return request.get("ok", false) and stage.last_command.get("accepted", false)

func _advance(ticks: int) -> void:
	for tick in ticks: stage.fixture.advance(1.0 / 60.0)
	stage.machinery.apply_interpolation(1.0)

func _pose(point: Array) -> Dictionary:
	var result: Dictionary = stage.spatial.get_actor_pose()
	var position: Vector3 = stage.spatial.pixel_to_art(Vector2(float(point[0]), float(point[1])), -0.45)
	result.position_art_m = [position.x, position.y, position.z]
	result.crouching = false
	result.facing = 1.0
	return result

func _point(item: Dictionary) -> Array:
	stage.machinery.apply_interpolation(1.0)
	return stage.machinery.get_registered_point(str(item.machine), str(item.component), item.point).get("art_position_m", [])

func _path(item: Dictionary, suffix: String) -> String:
	return directory.path_join(str(item.id) + "-" + suffix + ".json")

func _write(item: Dictionary) -> void:
	var near: Dictionary = stage.spatial.restore_actor_pose(_pose(item.near))
	check(item.id + " near-side capsule placement admitted", near.ok, near)
	if item.id == "membrane":
		check("Membrane initially refuses unsafe pressure motion", not _command(item, "toggle"))
		check("Membrane accepts declared equalization", _command(item, "equalize"))
	check(item.id + " actual command starts opening", _command(item, "toggle"))
	_advance(int(item.before_ticks))
	var before: Dictionary = stage.fixture.get_state(str(item.machine))
	check(item.id + " one step before admission remains closed", not before.passable and before.position_fraction < item.threshold and item.threshold - before.position_fraction < 0.02, before)
	if item.id == "divider": check("Divider supply can interrupt near-threshold travel", _command(item, "toggle_power"))
	check(item.id + " below-threshold collision rejects capsule", not stage.spatial.restore_actor_pose(_pose(item.gate)).ok)
	check(item.id + " below-threshold graph refuses passage", not stage.spatial.get_passage_admission("exit").ok)
	check(item.id + " saves actual near-threshold state", stage.save_session(_path(item, "below")).ok)
	records[str(item.id) + "-below"] = {"fraction": before.position_fraction, "visual_point": _point(item)}
	if item.id == "divider": check("Divider supply restored for next completed step", _command(item, "toggle_power"))
	_advance(1)
	for frame in 2: await physics_frame
	var after: Dictionary = stage.fixture.get_state(str(item.machine))
	check(item.id + " next actual fixed step admits passage", after.passable and after.position_fraction >= item.threshold, after)
	var inside: Dictionary = stage.spatial.restore_actor_pose(_pose(item.gate))
	check(item.id + " open native collider admits capsule IN gate", inside.ok, inside)
	check(item.id + " open graph admits passage", stage.spatial.get_passage_admission("exit").ok)
	check(item.id + " saves capsule occupying newly open gate", stage.save_session(_path(item, "above")).ok)
	records[str(item.id) + "-above"] = {"fraction": after.position_fraction, "visual_point": _point(item)}
	if item.id == "membrane":
		check("Membrane unsafe-save actor moved to near side", stage.spatial.restore_actor_pose(_pose(item.near)).ok)
		var unsafe: Dictionary = stage.fixture.export_state()
		unsafe.mechanisms[item.machine].state.pressure_delta_pa = 20000.0
		check("Explicit fixture pressure fault restores open actuator", stage.fixture.restore_state(unsafe).ok)
		check("Open pressure fault retains physical admission and visible pose", stage.fixture.get_state(item.machine).passable and stage.fixture.get_state(item.machine).position_fraction == after.position_fraction)
		check("Save open unsafe pressure fault outside passage", stage.save_session(_path(item, "unsafe")).ok)

func _read(item: Dictionary) -> void:
	var restored: Dictionary = stage.restore_session(_path(item, "below"))
	check(item.id + " fresh process restores below-threshold session", restored.ok, restored)
	if not restored.ok: return
	_pause()
	var expected: Dictionary = records[str(item.id) + "-below"]
	check(item.id + " restored exact intermediate actuator fraction", stage.fixture.get_state(item.machine).position_fraction == expected.fraction)
	check(item.id + " restored rendered carrier pose matches saved", _near_vector(_point(item), expected.visual_point))
	check(item.id + " restored graph still blocks below threshold", not stage.spatial.get_passage_admission("exit").ok)
	check(item.id + " restored collision rejects gate occupant below threshold", not stage.spatial.restore_actor_pose(_pose(item.gate)).ok)
	await _walk(item, false)
	check(item.id + " actor returns to near side before saved target resumes", stage.spatial.restore_actor_pose(_pose(item.near)).ok)
	if item.id == "divider":
		_advance(60)
		check("Powerless loaded divider stays below threshold", stage.fixture.get_state(item.machine).position_fraction == expected.fraction and not stage.spatial.get_passage_admission("exit").ok)
		check("Loaded divider accepts supply restoration", _command(item, "toggle_power"))
	_advance(1)
	check(item.id + " loaded pending target crosses admission next step", stage.fixture.get_state(item.machine).passable and stage.spatial.get_passage_admission("exit").ok)
	var above: Dictionary = stage.restore_session(_path(item, "above"))
	check(item.id + " fresh process loads saved capsule IN open gate", above.ok, above)
	if not above.ok: return
	_pause()
	expected = records[str(item.id) + "-above"]
	check(item.id + " loaded open actuator preserves exact fraction", stage.fixture.get_state(item.machine).position_fraction == expected.fraction)
	check(item.id + " loaded open rendered pose matches saved", _near_vector(_point(item), expected.visual_point))
	check(item.id + " loaded open collision and graph agree", stage.spatial.get_passage_admission("exit").ok and stage.spatial.restore_actor_pose(_pose(item.gate)).ok)
	await _capture(item, "open")
	await _walk(item, true)
	if item.id == "membrane":
		var unsafe: Dictionary = stage.restore_session(_path(item, "unsafe"))
		check("Fresh process restores visibly open unsafe membrane", unsafe.ok, unsafe)
		if not unsafe.ok: return
		_pause()
		check("Unsafe pressure retains open visual carrier pose", _near_vector(_point(item), expected.visual_point))
		check("Unsafe pressure cannot make an invisible gate collider", stage.spatial.get_passage_admission("exit").ok and stage.spatial.restore_actor_pose(_pose(item.gate)).ok)
		await _walk(item, true)
		check("Unsafe open membrane refuses further actuation", not _command(item, "toggle"))
		check("Equalization of loaded unsafe membrane preserves physical passage", _command(item, "equalize") and stage.spatial.get_passage_admission("exit").ok)
		await _walk(item, true)

func _walk(item: Dictionary, should_pass: bool) -> void:
	for frame in 3: await physics_frame
	var gate_position: Dictionary = _pose(item.gate)
	stage.spatial.set_physics_process(true)
	stage.spatial.set_fixture_controls(Vector2.RIGHT)
	for frame in 65: await physics_frame
	stage.spatial.clear_fixture_controls()
	_pause()
	var actual: Dictionary = stage.spatial.get_actor_pose()
	var crosses: bool = float(actual.position_art_m[0]) > float(gate_position.position_art_m[0]) + 0.25
	var stops: bool = float(actual.position_art_m[0]) < float(gate_position.position_art_m[0]) - 0.1
	check(item.id + (" native capsule walks through restored opening" if should_pass else " native capsule is stopped by restored closed collider"), crosses if should_pass else stops, actual)
	if not should_pass: await _capture(item, "blocked")

func _capture(item: Dictionary, suffix: String) -> void:
	if not capture or DisplayServer.get_name() == "headless" or item.id == "curtain": return
	for frame in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var path: String = directory.path_join(str(item.id) + "-" + suffix + ".png")
	check(item.id + " rendered " + suffix + " capture saved", image.save_png(path) == OK)

static func _near_vector(a: Array, b: Array) -> bool:
	if a.size() != 3 or b.size() != 3: return false
	return Vector3(a[0], a[1], a[2]).distance_to(Vector3(b[0], b[1], b[2])) < 0.00001

func _finish() -> void:
	if is_instance_valid(stage): stage.queue_free()
	await process_frame
	var failed: Array[Dictionary] = []
	for item: Dictionary in checks:
		if not item.ok: failed.append(item)
	var report := {"schema_version": 1, "suite": "ES006-three-real-gates-fresh-process", "phase": phase,
		"reference_base_commit": "259df6a212008dc0366fe3ab3ee750a565da50e3", "reference_correction_commit": "a3637a58866333330b1403cd16e7093d68adb226", "runtime_sources": _runtime_sources(), "engine": Engine.get_version_info().string,
		"process_id": OS.get_process_id(), "checks": checks.size(), "failures": failed, "assertions": checks,
		"status": "PASS" if failed.is_empty() else "FAIL", "records": records,
		"render_evidence": capture and DisplayServer.get_name() != "headless", "renderer": RenderingServer.get_current_rendering_method(),
		"device": RenderingServer.get_video_adapter_name(), "physical_game_integration": false}
	var file := FileAccess.open(directory.path_join(phase + ".json"), FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(report, "\t") + "\n")
	else: failed.append({"name": "write evidence", "ok": false})
	print("ES006_THREE_GATES=" + JSON.stringify({"phase": phase, "checks": checks.size(), "failures": failed.size()}))
	quit(0 if failed.is_empty() else 1)

static func _runtime_sources() -> Dictionary:
	var hashes: Dictionary = {}
	for path: String in ["res://presentation/machinery_006/lab_fixture_authority.gd", "res://presentation/machinery_006/machinery_presenter.gd", "res://presentation/spatial_006/spatial_stage.gd", "res://presentation/spatial_006/traversal_fixture.gd", "res://scenes/laboratories/environmental_006/atlas.gd", "res://content/spatial_006/low_bell_bunks.json", "res://content/spatial_006/inversion_clinic.json", "res://content/spatial_006/breath_cistern_study.json", "res://content/environments_006/studies/breath_cistern/machinery.json"]:
		hashes[path] = FileAccess.get_sha256(path)
	return hashes
