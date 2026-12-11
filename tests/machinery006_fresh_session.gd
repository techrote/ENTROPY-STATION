extends SceneTree
## Run --phase=write then --phase=read in separate Godot processes.
## The real atlas session files carry actors, moving targets and dormant rooms.

const Scene = preload("res://scenes/laboratories/environmental_006/atlas.tscn")
const CURTAIN: String = "low_bell_privacy_curtain"
const DIVIDER: String = "inversion_clinic_divider"
const BUNKS: String = "es:low_bell_bunks"
const CLINIC: String = "es:inversion_clinic"
var phase: String = "read"
var directory: String = "res://out/es006-machinery-delegated-002/fresh-process"
var checks: Array[Dictionary] = []
var stage: Node3D

func _initialize() -> void:
	call_deferred("_run")

func check(label: String, passed: bool, detail: Variant = null) -> void:
	checks.append({"name": label, "ok": passed, "detail": detail})
	if not passed: printerr("FRESH SESSION FAIL: " + label + " " + str(detail))

func _load(id: String) -> bool:
	for index in stage.catalogue.size():
		if str(stage.catalogue[index].id) == id:
			var ok: bool = stage.load_environment_index(index)
			if ok: _pause()
			return ok
	return false

func _pause() -> void:
	stage.set_physics_process(false)
	stage.spatial.set_physics_process(false)

func _command(id: String, action: String, value: Variant = null) -> bool:
	var result: Dictionary = stage.request_machine_command(id, action, value)
	return result.get("ok", false) and stage.last_command.get("accepted", false)

func _advance(ticks: int) -> void:
	for index in ticks: stage.fixture.advance(1.0 / 60.0)

func _pose(x: float) -> Dictionary:
	var result: Dictionary = stage.spatial.get_actor_pose()
	var point: Vector3 = stage.spatial.pixel_to_art(Vector2(x, 814), -0.45)
	result.position_art_m = [point.x, point.y, point.z]
	result.crouching = false
	result.facing = 1.0
	result.lane = "floor"
	return result

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--phase="): phase = argument.trim_prefix("--phase=")
		if argument.begins_with("--session-dir="): directory = argument.trim_prefix("--session-dir=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	stage = Scene.instantiate()
	stage.session_path = directory.path_join("unused-default.json")
	root.add_child(stage)
	await process_frame
	check("Actual atlas initializes in fresh process", stage.ready_ok, stage.last_error)
	if not stage.ready_ok:
		await _finish()
		return
	_pause()
	if phase == "write":
		await _write()
	elif phase == "read":
		await _read()
	else:
		check("Phase is explicitly write or read", false, phase)
	await _finish()

func _write() -> void:
	check("Writer loads original Low-Bell package", _load(BUNKS))
	for frame in 3: await physics_frame
	check("Writer places actor immediately before curtain", stage.spatial.restore_actor_pose(_pose(1400)).ok)
	check("Writer starts actual curtain travel", _command(CURTAIN, "set_position", 1.0))
	_advance(20)
	var partial: Dictionary = stage.fixture.get_state(CURTAIN)
	check("Save occurs while curtain is moving and still blocks", partial.operating and partial.position_fraction > 0.0 and not partial.passable, partial)
	check("Writer saves partial travel through actual session path", stage.save_session(directory.path_join("curtain-travel.json")).ok)
	_advance(120)
	for frame in 2: await physics_frame
	check("Writer curtain finishes before open-passage save", stage.fixture.get_state(CURTAIN).passable)
	check("Writer places native capsule IN open passage", stage.spatial.restore_actor_pose(_pose(1510)).ok)
	check("Writer saves occupied open passage", stage.save_session(directory.path_join("curtain-open.json")).ok)
	check("Writer loads actual clinic while retaining dormant bunk state", _load(CLINIC))
	for frame in 3: await physics_frame
	check("Writer starts powered clinic divider", _command(DIVIDER, "set_position", 1.0))
	_advance(30)
	check("Writer interrupts divider supply during travel", _command(DIVIDER, "toggle_power"))
	var divider: Dictionary = stage.fixture.get_state(DIVIDER)
	check("Divider stopped between endpoints with pending target", divider.position_fraction > 0.0 and divider.position_fraction < 0.85 and not divider.operating and divider.power_fraction == 0.0, divider)
	check("Writer saves moving-target clinic and dormant open passage", stage.save_session(directory.path_join("clinic-travel.json")).ok)

func _read() -> void:
	var writer: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("write.json")))
	check("Reader consumes completed writer receipt", writer is Dictionary and writer.get("status", "") == "PASS")
	if not writer is Dictionary: return
	check("Writer and reader are distinct OS processes", int(writer.get("process_id", -1)) != OS.get_process_id(), {"writer": writer.get("process_id"), "reader": OS.get_process_id()})
	var partial: Dictionary = _saved("curtain-travel.json", BUNKS, CURTAIN)
	var restored: Dictionary = stage.restore_session(directory.path_join("curtain-travel.json"))
	check("Fresh process loads actual saved curtain travel", restored.ok, restored)
	if not restored.ok: return
	_pause()
	check("Fresh load retains intermediate curtain position", stage.fixture.get_state(CURTAIN).position_fraction == partial.state.position_fraction)
	check("Fresh load retains pending open target", stage.fixture.export_state().mechanisms[CURTAIN].targets == partial.targets)
	check("Intermediate restored curtain still blocks actual passage graph", not stage.spatial.get_passage_admission("exit").ok)
	for frame in 2: await physics_frame
	check("Intermediate restored curtain collision rejects passage occupant", not stage.spatial.restore_actor_pose(_pose(1510)).ok)
	_advance(120)
	for frame in 2: await physics_frame
	check("Restored interrupted curtain completes pending target", stage.fixture.get_state(CURTAIN).position_fraction == 1.0 and stage.spatial.get_passage_admission("exit").ok)
	check("Completed restored curtain admits actual capsule", stage.spatial.restore_actor_pose(_pose(1510)).ok)
	var open_result: Dictionary = stage.restore_session(directory.path_join("curtain-open.json"))
	check("Fresh process restores capsule saved IN open passage", open_result.ok, open_result)
	if open_result.ok:
		_pause()
		for frame in 3: await physics_frame
		check("Open restoration aligns graph and capsule collision", stage.spatial.get_passage_admission("exit").ok and stage.spatial.restore_actor_pose(_pose(1510)).ok)
		var before: Dictionary = stage.spatial.get_actor_pose()
		stage.spatial.set_physics_process(true)
		stage.spatial.set_fixture_controls(Vector2.RIGHT)
		for frame in 35: await physics_frame
		stage.spatial.clear_fixture_controls()
		_pause()
		var after: Dictionary = stage.spatial.get_actor_pose()
		check("Fresh-process loaded native actor walks through passage", float(after.position_art_m[0]) > float(before.position_art_m[0]) + 0.3, after)
	var clinic: Dictionary = _saved("clinic-travel.json", CLINIC, DIVIDER)
	var clinic_result: Dictionary = stage.restore_session(directory.path_join("clinic-travel.json"))
	check("Fresh process restores clinic and validates dormant occupied open passage", clinic_result.ok, clinic_result)
	if not clinic_result.ok: return
	_pause()
	check("Clinic partial position and glass state survive fresh load", stage.fixture.get_state(DIVIDER).position_fraction == clinic.state.position_fraction and stage.fixture.get_state(DIVIDER).insert_state == clinic.state.insert_state)
	check("Clinic supply remains interrupted after fresh load", stage.fixture.get_state(DIVIDER).power_fraction == 0.0)
	_advance(120)
	check("Powerless restored divider remains at saved intermediate position", stage.fixture.get_state(DIVIDER).position_fraction == clinic.state.position_fraction)
	check("Restored divider accepts restored supply", _command(DIVIDER, "toggle_power"))
	_advance(180)
	check("Powered divider resumes saved target and completes travel", stage.fixture.get_state(DIVIDER).position_fraction == 1.0 and stage.fixture.get_state(DIVIDER).passable)
	check("Fresh reader revisits dormant Low-Bell location", _load(BUNKS))
	check("Re-entry retains saved-open passage and admitted actor pose", stage.fixture.get_state(CURTAIN).passable and stage.spatial.get_passage_admission("exit").ok)

func _saved(name_value: String, location: String, machine: String) -> Dictionary:
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(name_value)))
	return saved.locations[location].machinery.mechanisms[machine]

func _finish() -> void:
	if is_instance_valid(stage): stage.queue_free()
	await process_frame
	var failed: Array[Dictionary] = []
	for item: Dictionary in checks:
		if not item.ok: failed.append(item)
	var report := {"schema_version": 1, "suite": "ES006-fresh-process-machinery-session", "phase": phase,
		"engine": Engine.get_version_info().string, "process_id": OS.get_process_id(), "checks": checks.size(),
		"failures": failed, "assertions": checks, "status": "PASS" if failed.is_empty() else "FAIL",
		"scope": "Actual atlas session, interrupted actuators, collision actor and dormant open passage",
		"render_evidence": false, "physical_game_integration": false}
	var file := FileAccess.open(directory.path_join(phase + ".json"), FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(report, "\t") + "\n")
	else: failed.append({"name": "write evidence", "ok": false})
	print("ES006_FRESH_SESSION=" + JSON.stringify({"phase": phase, "checks": checks.size(), "failures": failed.size()}))
	quit(0 if failed.is_empty() else 1)
