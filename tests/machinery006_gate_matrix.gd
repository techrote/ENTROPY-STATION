extends SceneTree
## Execute write/read separately: measured source witnesses, actual native capsules,
## geometric crossover, interrupted motion and stance-preserving staged restoration.

const Scene = preload("res://scenes/laboratories/environmental_006/atlas.tscn")
const CASES := [
	{"id": "curtain", "location": "es:low_bell_bunks", "machine": "low_bell_privacy_curtain", "component": "curtain", "before_ticks": 27, "gate": [1510, 814], "near": [1440, 814], "crouch": false},
	{"id": "divider", "location": "es:inversion_clinic", "machine": "inversion_clinic_divider", "component": "divider_frame", "before_ticks": 76, "gate": [1300, 472], "near": [1235, 486], "crouch": false},
	{"id": "membrane", "location": "es:breath_cistern_study", "machine": "breath_cistern_membrane", "component": "membrane_donor", "before_ticks": 71, "gate": [850, 848.585640907288], "near": [790, 846], "crouch": false},
	{"id": "membrane_crouched", "location": "es:breath_cistern_study", "machine": "breath_cistern_membrane", "component": "membrane_donor", "before_ticks": 44, "gate": [850, 848.585640907288], "near": [790, 846], "crouch": true}]

var process_invocation: String = Crypto.new().generate_random_bytes(16).hex_encode()
var phase: String = "read"
var directory: String = "res://out/es006-machinery-delegated-002/geometric-gate-matrix"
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
		check("Writer and reader have distinct process invocation identities", str(prior.get("process_invocation", "")).length() == 32 and prior.process_invocation != process_invocation)
		check("Writer and reader use identical tested source bytes", prior.get("runtime_sources", {}) == _runtime_sources())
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
	if item.machine == "breath_cistern_membrane": stage.catalogue_path = "res://content/environments_006/studies/catalogue.json"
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

func _pose(point: Array, crouch: bool = false) -> Dictionary:
	var result: Dictionary = stage.spatial.get_actor_pose()
	var position: Vector3 = stage.spatial.pixel_to_art(Vector2(float(point[0]), float(point[1])), -0.45)
	result.position_art_m = [position.x, position.y, position.z]
	result.crouching = crouch
	result.facing = 1.0
	return result

func _point(item: Dictionary) -> Array:
	stage.machinery.apply_interpolation(1.0)
	return stage.machinery.get_registered_point(str(item.machine), str(item.component), _geometry().source_witness_px).get("art_position_m", [])

func _path(item: Dictionary, suffix: String) -> String:
	return directory.path_join(str(item.id) + "-" + suffix + ".json")

func _geometry() -> Dictionary:
	var package: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(stage.current_entry.machinery))
	return package.mechanisms[0].fixture.passage_clearance

func _native_geometry(item: Dictionary) -> Dictionary:
	# This comparison uses the actual rendered carrier transform and live native
	# CapsuleShape3D, independently of authority.passable and its helper fraction.
	var g: Dictionary = _geometry()
	var point: Array = _point(item)
	var witness: Vector2 = stage.spatial.art_to_pixel(Vector3(point[0], point[1], point[2]))
	var actor: CharacterBody3D = stage.spatial.get("_actor")
	var capsule: CapsuleShape3D = actor.get("_shape")
	var pose: Dictionary = stage.spatial.get_actor_pose()
	var foot: Vector2 = stage.spatial.art_to_pixel(Vector3(pose.position_art_m[0], pose.position_art_m[1], pose.position_art_m[2]))
	var scale: float = float(g.binding.dimensions_px[1]) / float(g.binding.extent_m[1])
	var boundary: float = witness.y
	var limit: float = foot.y - capsule.height * scale - float(g.margin_px)
	var signed_clearance: float = limit - boundary
	if g.model == "horizontal_boundary":
		scale = float(g.binding.dimensions_px[0]) / float(g.binding.extent_m[0])
		var direction: float = signf(float(g.open_boundary_px) - float(g.rest_boundary_px))
		boundary = witness.x
		limit = float(item.gate[0]) + direction * (capsule.radius * scale + float(g.margin_px))
		signed_clearance = direction * (boundary - limit)
	return {"registered_boundary_px": boundary, "native_capsule_limit_px": limit,
		"clearance_after_margin_px": signed_clearance, "native_height_m": capsule.height,
		"native_radius_m": capsule.radius, "native_safe_margin_m": actor.safe_margin,
		"native_foot_px": [foot.x, foot.y], "crouching": pose.crouching,
		"authored_margin_px": g.margin_px, "source_witness_px": g.source_witness_px,
		"model": g.model}

func _settle(item: Dictionary, frames: int = 35) -> void:
	stage.spatial.set_physics_process(true)
	stage.spatial.set_fixture_controls(Vector2.ZERO, item.crouch)
	for frame in frames: await physics_frame
	_pause()

func _write(item: Dictionary) -> void:
	var near: Dictionary = stage.spatial.restore_actor_pose(_pose(item.near, item.crouch))
	check(item.id + " near-side capsule placement admitted", near.ok, near)
	await _settle(item)
	check(item.id + " requested native capsule stance established", stage.spatial.get_actor_pose().crouching == item.crouch)
	if item.machine == "breath_cistern_membrane":
		check(item.id + " initially refuses unsafe pressure motion", not _command(item, "toggle"))
		check(item.id + " accepts declared equalization", _command(item, "equalize"))
	check(item.id + " actual command starts opening", _command(item, "toggle"))
	_advance(int(item.before_ticks))
	var before: Dictionary = stage.fixture.get_state(str(item.machine))
	var below_geometry: Dictionary = _native_geometry(item)
	check(item.id + " registered visible boundary has insufficient native capsule clearance", float(below_geometry.clearance_after_margin_px) < 0.0, below_geometry)
	if item.id == "divider": check("Divider supply can interrupt geometric-crossover travel", _command(item, "toggle_power"))
	check(item.id + " pre-clearance collision rejects capsule", not stage.spatial.restore_actor_pose(_pose(item.gate, item.crouch)).ok)
	check(item.id + " pre-clearance graph refuses actual stance", not stage.spatial.get_passage_admission("exit").ok)
	check(item.id + " saves actual pre-clearance state", stage.save_session(_path(item, "below")).ok)
	records[str(item.id) + "-below"] = {"fraction": before.position_fraction, "visual_point": _point(item), "geometry": below_geometry}
	if item.id == "divider": check("Divider supply restored for next completed step", _command(item, "toggle_power"))
	_advance(1)
	for frame in 2: await physics_frame
	var after: Dictionary = stage.fixture.get_state(str(item.machine))
	var above_geometry: Dictionary = _native_geometry(item)
	check(item.id + " next fixed step visibly clears actual native capsule", float(above_geometry.clearance_after_margin_px) >= 0.0, above_geometry)
	check(item.id + " standing authority is distinct from crouched spatial admission", after.passable == not item.crouch, after)
	var inside: Dictionary = stage.spatial.restore_actor_pose(_pose(item.gate, item.crouch))
	check(item.id + " native collider admits capsule IN newly cleared gate", inside.ok, inside)
	check(item.id + " graph admits actual stance at geometric clearance", stage.spatial.get_passage_admission("exit").ok)
	if item.crouch:
		check("Crouched membrane still rejects standing capsule at same pose", not stage.spatial.restore_actor_pose(_pose(item.gate, false)).ok)
		check("Native overhead collider remains physically enabled", _overhead_enabled())
	check(item.id + " saves capsule occupying newly clear gate", stage.save_session(_path(item, "above")).ok)
	records[str(item.id) + "-above"] = {"fraction": after.position_fraction, "visual_point": _point(item), "geometry": above_geometry}
	if item.id == "membrane":
		check("Membrane unsafe-save actor moved to near side", stage.spatial.restore_actor_pose(_pose(item.near)).ok)
		var unsafe: Dictionary = stage.fixture.export_state()
		unsafe.mechanisms[item.machine].state.pressure_delta_pa = 20000.0
		check("Explicit fixture pressure fault restores open actuator", stage.fixture.restore_state(unsafe).ok)
		check("Open pressure fault retains physical admission and visible pose", stage.fixture.get_state(item.machine).passable and stage.fixture.get_state(item.machine).position_fraction == after.position_fraction)
		check("Save open unsafe pressure fault outside passage", stage.save_session(_path(item, "unsafe")).ok)

func _read(item: Dictionary) -> void:
	var restored: Dictionary = stage.restore_session(_path(item, "below"))
	check(item.id + " fresh process restores pre-clearance session", restored.ok, restored)
	if not restored.ok: return
	_pause()
	var expected: Dictionary = records[str(item.id) + "-below"]
	check(item.id + " restored exact intermediate actuator fraction", stage.fixture.get_state(item.machine).position_fraction == expected.fraction)
	check(item.id + " restored rendered carrier pose matches saved", _near_vector(_point(item), expected.visual_point))
	check(item.id + " restored actual capsule stance matches saved", stage.spatial.get_actor_pose().crouching == item.crouch)
	check(item.id + " restored graph still blocks insufficient clearance", not stage.spatial.get_passage_admission("exit").ok)
	check(item.id + " restored collision rejects premature gate occupant", not stage.spatial.restore_actor_pose(_pose(item.gate, item.crouch)).ok)
	await _walk(item, false)
	check(item.id + " actor returns to near side before saved target resumes", stage.spatial.restore_actor_pose(_pose(item.near, item.crouch)).ok)
	await _settle(item)
	if item.id == "divider":
		_advance(60)
		check("Powerless loaded divider stays below geometric clearance", stage.fixture.get_state(item.machine).position_fraction == expected.fraction and not stage.spatial.get_passage_admission("exit").ok)
		check("Loaded divider accepts supply restoration", _command(item, "toggle_power"))
	_advance(1)
	check(item.id + " loaded pending target clears actual stance next step", stage.spatial.get_passage_admission("exit").ok)
	var above: Dictionary = stage.restore_session(_path(item, "above"))
	check(item.id + " fresh process loads saved capsule IN clear gate", above.ok, above)
	if not above.ok: return
	_pause()
	expected = records[str(item.id) + "-above"]
	check(item.id + " loaded actuator preserves exact fraction", stage.fixture.get_state(item.machine).position_fraction == expected.fraction)
	check(item.id + " loaded rendered pose matches saved", _near_vector(_point(item), expected.visual_point))
	check(item.id + " loaded capsule stance is preserved", stage.spatial.get_actor_pose().crouching == item.crouch)
	check(item.id + " loaded native collision and graph agree", stage.spatial.get_passage_admission("exit").ok and stage.spatial.restore_actor_pose(_pose(item.gate, item.crouch)).ok)
	if item.crouch:
		check("Fresh crouched restoration leaves standing admission blocked", not stage.spatial.get_gate_passability(_pose(item.gate, false)).get(item.machine, true))
		check("Fresh crouched restoration rejects standing native capsule", not stage.spatial.restore_actor_pose(_pose(item.gate, false)).ok)
		check("Fresh crouched restoration retains native overhead obstruction", _overhead_enabled())
		stage.spatial.set_physics_process(true)
		stage.spatial.set_fixture_controls(Vector2.ZERO, false)
		for frame in 8: await physics_frame
		_pause()
		var actor: CharacterBody3D = stage.spatial.get("_actor")
		check("Native standing request is refused beneath visible membrane", stage.spatial.get_actor_pose().crouching and not actor.can_stand(), stage.spatial.get_actor_pose())
		check("Refused standing does not remove crouched route admission", stage.spatial.get_passage_admission("exit").ok)
	await _capture(item, "open")
	await _walk(item, true)
	if item.crouch:
		stage.spatial.set_physics_process(true)
		stage.spatial.set_fixture_controls(Vector2.ZERO, false)
		for frame in 8: await physics_frame
		_pause()
		check("Native actor stands again after leaving overhead membrane", not stage.spatial.get_actor_pose().crouching, stage.spatial.get_actor_pose())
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

func _overhead_enabled() -> bool:
	var bodies: Dictionary = stage.spatial.get("_obstacles")
	var body: StaticBody3D = bodies.get("membrane_passage")
	return body != null and body.collision_layer != 0 and body.get_meta("overhead_gate", false)

func _walk(item: Dictionary, should_pass: bool) -> void:
	for frame in 3: await physics_frame
	var gate_position: Dictionary = _pose(item.gate, item.crouch)
	stage.spatial.set_physics_process(true)
	stage.spatial.set_fixture_controls(Vector2.RIGHT, item.crouch)
	var held_positions: Array[float] = []
	for frame in 65:
		await physics_frame
		if frame >= 45: held_positions.append(float(stage.spatial.get_actor_pose().position_art_m[0]))
	stage.spatial.set_fixture_controls(Vector2.ZERO, item.crouch)
	_pause()
	var actual: Dictionary = stage.spatial.get_actor_pose()
	var crosses: bool = float(actual.position_art_m[0]) > float(gate_position.position_art_m[0]) + 0.25
	var held_range_m: float = float(held_positions.max()) - float(held_positions.min())
	# CharacterBody3D.velocity is the solver's velocity parameter, not measured
	# displacement. Curved-cap/floor contact can retain a slide component while
	# native recovery holds the capsule. Measure sustained motion under input.
	var stops: bool = float(actual.position_art_m[0]) < float(gate_position.position_art_m[0]) - 0.005 and held_range_m <= 0.01 and int(actual.contacts) > 0
	actual["held_input_last20_x_range_m"] = held_range_m
	actual["held_input_last20_net_x_m"] = held_positions.back() - held_positions.front()
	check(item.id + (" native capsule walks through restored clearance" if should_pass else " native capsule stops at restored geometric obstruction"), crosses if should_pass else stops, actual)
	if not should_pass: await _capture(item, "blocked")

func _capture(item: Dictionary, suffix: String) -> void:
	if not capture or DisplayServer.get_name() == "headless": return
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
	var report := {"schema_version": 2, "suite": "ES006-geometric-gates-and-crouch-fresh-process", "phase": phase,
		"geometry_source_commit": "b1b2508e3ea8d4609a09b4847b00ed4f3f5ff5c2", "hybrid_spatial_commit": "d322c7cce901e61e26bbc495216e29acad16daa2", "runtime_sources": _runtime_sources(), "engine": Engine.get_version_info().string,
		"process_id": OS.get_process_id(), "process_invocation": process_invocation, "checks": checks.size(), "failures": failed, "assertions": checks,
		"status": "PASS" if failed.is_empty() else "FAIL", "records": records,
		"render_evidence": capture and DisplayServer.get_name() != "headless", "renderer": RenderingServer.get_current_rendering_method(),
		"device": RenderingServer.get_video_adapter_name(), "physical_game_integration": false}
	var file := FileAccess.open(directory.path_join(phase + ".json"), FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(report, "\t", true, true) + "\n")
	else: failed.append({"name": "write evidence", "ok": false})
	print("ES006_THREE_GATES=" + JSON.stringify({"phase": phase, "checks": checks.size(), "failures": failed.size()}))
	quit(0 if failed.is_empty() else 1)

static func _runtime_sources() -> Dictionary:
	var hashes: Dictionary = {}
	for path: String in ["res://content/environments_006/studies/breath_cistern/neutral_stage.svg", "res://presentation/atlas_006/session_store.gd", "res://tests/machinery006_gate_matrix.gd", "res://presentation/machinery_006/passage_clearance.gd", "res://content/environments_006/low_bell_bunks/machinery.json", "res://content/environments_006/inversion_clinic/machinery.json", "res://presentation/machinery_006/lab_fixture_authority.gd", "res://presentation/machinery_006/machinery_presenter.gd", "res://presentation/spatial_006/spatial_stage.gd", "res://presentation/spatial_006/traversal_fixture.gd", "res://scenes/laboratories/environmental_006/atlas.gd", "res://content/spatial_006/low_bell_bunks.json", "res://content/spatial_006/inversion_clinic.json", "res://content/spatial_006/breath_cistern_study.json", "res://content/environments_006/studies/breath_cistern/machinery.json"]:
		hashes[path] = FileAccess.get_sha256(path)
	return hashes
