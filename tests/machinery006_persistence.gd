extends SceneTree
## Fresh recovery regression. Exercise the actual recovered laboratory authority.
## Every assertion is new evidence, never the historical 132-check receipt.

const Fixture = preload("res://presentation/machinery_006/lab_fixture_authority.gd")
const Gate = preload("res://presentation/machinery_006/machinery_state_gate.gd")
var checks: Array[Dictionary] = []
var serial: int = 0
var output: String = "res://out/es006-completion/machinery-persistence.json"

func _initialize() -> void:
	call_deferred("_run")

func check(label: String, passed: bool, detail: Variant = null) -> void:
	checks.append({"name": label, "ok": passed, "detail": detail})
	if not passed:
		printerr("MACHINERY PERSISTENCE FAIL: " + label)

func package(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func request(fixture: RefCounted, id: String, action: String, value: Variant = null) -> Dictionary:
	var snapshot: Dictionary = fixture.snapshots()[id]
	serial += 1
	return {"schema_version": 1, "command_id": "persistence-regression/%d" % serial,
		"machine_id": id, "entity_id": snapshot.entity_id, "sector_id": snapshot.sector_id,
		"expected_generation": snapshot.generation, "expected_sequence": snapshot.sequence,
		"source_kind": "laboratory_fixture", "command": action, "value": value}

func command(fixture: RefCounted, id: String, action: String, value: Variant = null) -> Dictionary:
	return fixture.command(request(fixture, id, action, value))

func accepted(result: Dictionary) -> bool:
	return result.get("ok", false) and result.get("accepted", false)

func settle(fixture: RefCounted, seconds: float = 4.0) -> void:
	for index in ceili(seconds * 60.0):
		fixture.advance(1.0 / 60.0)

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="): output = argument.trim_prefix("--output=")
	var paths: Array[String] = [
		"res://content/environments_006/white_keel_yard/machinery.json",
		"res://content/environments_006/brine_conservatory/machinery.json",
		"res://content/environments_006/cartographers_wake/machinery.json",
		"res://content/environments_006/inversion_clinic/machinery.json",
		"res://content/environments_006/low_bell_bunks/machinery.json",
		"res://content/environments_006/studies/pale_switchyard/machinery.json",
		"res://content/environments_006/studies/breath_cistern/machinery.json"]
	for path: String in paths:
		var source: Dictionary = package(path)
		var fixture := Fixture.new()
		check(source.environment_id + " configures", fixture.configure(source).ok)
		for definition: Dictionary in source.mechanisms:
			var id: String = definition.id
			if definition.fixture.kind == "membrane":
				check(id + " refuses initial unsafe operation", not accepted(command(fixture, id, "toggle")))
				check(id + " accepts equalization", accepted(command(fixture, id, "equalize")))
			check(id + " accepts actual default command", accepted(command(fixture, id, str(definition.get("default_command", "toggle")))))
			fixture.advance(0.25)
			var interrupted: Dictionary = fixture.export_state()
			var saved_state: Dictionary = fixture.get_state(id)
			var before_generation: int = int(fixture.snapshots()[id].generation)
			check(id + " restores interrupted state", fixture.restore_state(interrupted).ok)
			check(id + " keeps current actuator position across restore", fixture.get_state(id).position_fraction == saved_state.position_fraction)
			check(id + " advances generation on restore", int(fixture.snapshots()[id].generation) > before_generation)
			settle(fixture)
			var completed: Dictionary = fixture.export_state()
			var completed_state: Dictionary = fixture.get_state(id)
			check(id + " completes pending target after restore", not completed_state.operating)
			for iteration in 3:
				var delayed_request: Dictionary = request(fixture, id, str(definition.get("default_command", "toggle")))
				var new_fixture := Fixture.new()
				check(id + " new authority configures %d" % iteration, new_fixture.configure(source).ok)
				check(id + " repeated fresh authority restore %d" % iteration, new_fixture.restore_state(completed).ok)
				var next_state: Dictionary = new_fixture.get_state(id)
				check(id + " new lifetime preserves completed values %d" % iteration, next_state == completed_state)
				var next_before: Dictionary = new_fixture.export_state()
				var delayed_result: Dictionary = new_fixture.command(delayed_request)
				check(id + " rejects prior-lifetime command %d" % iteration, not accepted(delayed_result), delayed_result.get("receipt", {}))
				check(id + " stale command leaves saved state unchanged %d" % iteration, new_fixture.export_state() == next_before)
				fixture = new_fixture
			var snapshot_before: Dictionary = fixture.export_state()
			for bad_value: Variant in [NAN, INF, -0.01, 1.01, true, "0.5"]:
				var corrupt: Dictionary = snapshot_before.duplicate(true)
				corrupt.mechanisms[id].targets.position_fraction = bad_value
				check(id + " corrupt target rejects atomically " + str(bad_value), not fixture.restore_state(corrupt).ok and fixture.export_state() == snapshot_before)
	_membrane_admission()
	var failures: Array[Dictionary] = []
	for item: Dictionary in checks:
		if not item.ok: failures.append(item)
	var report := {"schema_version": 1, "suite": "ES006-new-machinery-persistence-regression",
		"engine": Engine.get_version_info().string, "checks": checks.size(), "failures": failures,
		"assertions": checks, "scope": "actual recovered laboratory authority, seven authored mechanism packages",
		"render_evidence": false, "physical_game_integration": false,
		"status": "PASS" if failures.is_empty() else "FAIL"}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output.get_base_dir()))
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t") + "\n")
	else:
		failures.append({"name": "write evidence", "ok": false})
	print("ES006_MACHINERY_PERSISTENCE=" + JSON.stringify({"checks": checks.size(), "failures": failures.size()}))
	quit(0 if failures.is_empty() else 1)

func _membrane_admission() -> void:
	var source: Dictionary = package("res://content/environments_006/studies/breath_cistern/machinery.json")
	var id: String = source.mechanisms[0].id
	var fixture := Fixture.new()
	fixture.configure(source)
	command(fixture, id, "equalize")
	command(fixture, id, "toggle")
	settle(fixture)
	check("Safe completed membrane admits traversal", fixture.get_state(id).passable)
	var opened: Dictionary = fixture.export_state()
	var unsafe: Dictionary = opened.duplicate(true)
	unsafe.mechanisms[id].state.pressure_delta_pa = 20000.0
	unsafe.mechanisms[id].state.passable = true
	check("Structurally valid unsafe membrane restores", fixture.restore_state(unsafe).ok)
	check("Restored unsafe open membrane retains physical clearance", fixture.get_state(id).passable, fixture.get_state(id))
	check("Unsafe restoration retains actual open pose for diagnosis", fixture.get_state(id).position_fraction == 1.0)
	check("Unsafe restored membrane refuses actuation", not accepted(command(fixture, id, "toggle")))
	check("Equalizing restored membrane preserves existing physical clearance", accepted(command(fixture, id, "equalize")) and fixture.get_state(id).passable)
	var closed: Dictionary = opened.duplicate(true)
	closed.mechanisms[id].state.position_fraction = 0.0
	closed.mechanisms[id].targets.position_fraction = 0.0
	closed.mechanisms[id].state.passable = true
	closed.mechanisms[id].state.pressure_boundary = "open"
	check("Closed actuator with forged open flags restores derived state", fixture.restore_state(closed).ok)
	check("Restored closed membrane refuses admission despite old flags", not fixture.get_state(id).passable and fixture.get_state(id).pressure_boundary == "sealed")
