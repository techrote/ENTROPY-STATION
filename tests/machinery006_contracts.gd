extends SceneTree
## Actual native state, command, restore and registered-carrier qualification.

const Gate = preload("res://presentation/machinery_006/machinery_state_gate.gd")
const Presenter = preload("res://presentation/machinery_006/machinery_presenter.gd")
const Fixture = preload("res://presentation/machinery_006/lab_fixture_authority.gd")
var checks: int = 0
var failures: int = 0
var groups: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String, group: String = "state") -> void:
	checks += 1
	groups[group] = int(groups.get(group, 0)) + 1
	if not condition:
		failures += 1
		push_error("MACHINERY006: " + message)

func _sample(sequence: int = 0, generation: int = 0) -> Dictionary:
	return {"schema_version": 1, "entity_id": "fixture:mechanism", "sector_id": "fixture:room",
		"generation": generation, "tick": sequence, "sequence": sequence,
		"state": {"position_fraction": 0.0, "angle_rad": 0.0, "frost_fraction": 0.0,
		"installed": true, "pose": "open", "power_fraction": 1.0}}

func _environment() -> Dictionary:
	return {"environment_id": "fixture_room", "projection": "side", "extent_m": [8.0, 8.0],
		"camera": {"position_m": [0, 0, 32], "target_m": [0, 0, 0], "up_xyz": [0, 1, 0]}}

func _component(id: String, motion: String) -> Dictionary:
	return {"id": id, "albedo": "res://tests/visual/compositor-red.svg", "dimensions_px": [64, 64],
		"extent_m": [8.0, 8.0], "motion": motion, "alpha_mode": "blend", "lit": false,
		"depth_m": 0.0, "parallax": 1.0, "pivot_px": [16.0, 48.0], "field": "position_fraction"}

func _package() -> Dictionary:
	var rotating: Dictionary = _component("arm", "rotation")
	rotating.rotation_rad = [0.0, PI * 0.5]
	var child: Dictionary = _component("child", "rotation")
	child.parent_component = "arm"
	child.pivot_px = [48.0, 48.0]
	child.rotation_rad = [0.0, -PI * 0.5]
	var colour: Dictionary = _component("colour", "colour")
	colour.albedo = "res://tests/visual/compositor-green.svg"
	colour.alternate_albedo = "res://tests/visual/compositor-blue.svg"
	colour.field = "frost_fraction"
	return {"schema_version": 1, "environment_id": "fixture_room", "mechanisms": [{
		"id": "fixture_machine", "binding": {"entity_id": "fixture:mechanism", "sector_id": "fixture:room", "source_kind": "laboratory_fixture"},
		"commands": ["toggle", "toggle_power", "repair", "damage", "remove", "install", "set_position", "set_frost"],
		"fixture": {"kind": "curtain", "actuation_seconds": 0.5}, "components": [rotating, child, colour],
		"lights": [{"position_m": [0, 1, 1], "color_rgb": [0.5, 0.8, 1.0], "range_m": 3.0, "energy": 0.8}]
	}]}

func _run() -> void:
	var gate := Gate.new()
	_check(not gate.apply_snapshot("m", _sample()).ok, "unbound snapshot rejected")
	_check(not gate.bind_source("m", "e", "s", "implicit", []).ok, "ambiguous authority rejected")
	_check(gate.bind_source("m", "fixture:mechanism", "fixture:room", "external_authority", ["toggle", "set_position"]).ok, "explicit external source binds")
	_check(not gate.request_command("m", "toggle").ok, "no command before current source snapshot")
	var sample: Dictionary = _sample()
	_check(gate.apply_snapshot("m", sample).ok, "first completed snapshot accepted")
	sample.state.position_fraction = 0.8
	_check(gate.get_snapshot("m").state.position_fraction == 0.0, "caller mutation cannot modify display cache")
	var returned: Dictionary = gate.get_snapshot("m")
	returned.state.position_fraction = 0.9
	_check(gate.get_snapshot("m").state.position_fraction == 0.0, "getter returns independent snapshot")
	_check(not gate.apply_snapshot("m", _sample()).ok, "duplicate snapshot rejected")
	for key: String in ["schema_version", "generation", "tick", "sequence"]:
		for value: Variant in [NAN, INF, -1.0, 1.5, true, "1"]:
			var invalid: Dictionary = _sample(1)
			invalid[key] = value
			_check(not gate.apply_snapshot("m", invalid).ok, "invalid envelope counter " + key)
	for field: String in Gate.NUMERIC_FIELDS:
		for value: Variant in [NAN, INF, "1", true]:
			var invalid: Dictionary = _sample(1)
			invalid.state[field] = value
			_check(not gate.apply_snapshot("m", invalid).ok, "nonfinite/wrong type display field " + field)
	var wrong: Dictionary = _sample(1)
	wrong.entity_id = "different"
	_check(not gate.apply_snapshot("m", wrong).ok, "wrong identity cannot seize source")
	wrong = _sample(1)
	wrong.sector_id = "different"
	_check(not gate.apply_snapshot("m", wrong).ok, "wrong sector cannot seize source")
	wrong = _sample(1)
	wrong.state["pressure"] = 1.0
	_check(not gate.apply_snapshot("m", wrong).ok, "ambiguous units rejected")
	var requested: Dictionary = gate.request_command("m", "set_position", 1.0)
	_check(requested.ok and gate.get_snapshot("m").state.position_fraction == 0.0, "request has no display authority", "commands")
	_check(not gate.request_command("m", "set_position", INF).ok, "bad command fraction rejected", "commands")
	_check(not gate.request_command("m", "unlisted").ok, "undeclared command rejected", "commands")
	var receipt: Dictionary = {"schema_version": 1, "command_id": requested.request.command_id,
		"entity_id": "fixture:mechanism", "sector_id": "fixture:room", "generation": 0, "accepted": true, "reason": "Completed by owning authority"}
	_check(gate.apply_receipt("m", receipt).ok, "matching command receipt accepted", "commands")
	_check(gate.get_snapshot("m").state.position_fraction == 0.0, "accepted receipt alone cannot invent completed state", "commands")
	_check(not gate.apply_receipt("m", receipt).ok, "duplicate receipt rejected", "commands")
	var replacement := Gate.new()
	replacement.bind_source("m", "fixture:mechanism", "fixture:room", "external_authority", ["set_position"])
	replacement.apply_snapshot("m", _sample())
	var replacement_request: Dictionary = replacement.request_command("m", "set_position", 1.0)
	_check(replacement_request.request.command_id != requested.request.command_id, "new package gate cannot reuse a retired request ID", "commands")
	_check(not replacement.apply_receipt("m", receipt).ok, "same-identity same-generation retired receipt cannot complete replacement request", "commands")
	_check(replacement.get_statistics().pending_commands == 1, "retired receipt cannot erase new pending request", "commands")
	var next: Dictionary = _sample(1)
	next.state.position_fraction = 1.0
	_check(gate.apply_snapshot("m", next).ok and gate.get_snapshot("m").state.position_fraction == 1.0, "completed state has sole display authority", "commands")
	var pending: Dictionary = gate.request_command("m", "toggle")
	var generation: Dictionary = _sample(0, 1)
	_check(gate.apply_snapshot("m", generation).ok, "generation change admits fresh completed sequence")
	receipt.command_id = pending.request.command_id
	_check(not gate.apply_receipt("m", receipt).ok, "old pending command cancelled across generation", "commands")
	_check(not gate.apply_snapshot("m", _sample(20, 0)).ok, "old generation cannot overwrite restored state")
	for i in 16:
		_check(gate.request_command("m", "toggle").ok, "bounded command queue capacity", "commands")
	_check(not gate.request_command("m", "toggle").ok, "bounded command queue prevents unbounded pending state", "commands")

	var package: Dictionary = _package()
	var environment: Dictionary = _environment()
	var presenter := Presenter.new()
	root.add_child(presenter)
	presenter.set_process(false)
	var loaded: Dictionary = presenter.load_package(package, environment)
	_check(loaded.ok, "valid registered package loads: " + str(loaded), "carriers")
	if not loaded.ok:
		quit(1)
		return
	_check(presenter.get_diagnostics().components.size() == 3 and presenter.get_diagnostics().full_resolution_viewports == 0, "mechanisms reuse spatial carriers with no layer viewport", "carriers")
	_check(not presenter.get_diagnostics().components[0].visible, "unbound source is hidden until a completed snapshot", "carriers")
	_check(presenter.apply_snapshot("fixture_machine", _sample()).ok, "presenter seeds snapshot", "carriers")
	var origin: Array = presenter.get_diagnostics().components[0].pivot_art_m
	_check(Vector3(origin[0], origin[1], origin[2]).is_equal_approx(Vector3(-2, -2, 0)), "source pixel pivot converts exactly to art metres", "carriers")
	var moved: Dictionary = _sample(1)
	moved.state.position_fraction = 1.0
	_check(presenter.apply_snapshot("fixture_machine", moved).ok, "rotation snapshot accepted", "carriers")
	presenter.apply_interpolation(0.5)
	var diagnostics: Dictionary = presenter.get_diagnostics()
	_check(absf(float(diagnostics.components[0].rotation_rad) - PI * 0.25) < 0.00001, "continuous completed-snapshot rotation interpolation", "carriers")
	_check(diagnostics.components[0].pivot_art_m == origin, "fixed base pivot cannot slide during rotation", "carriers")
	var elbow: Array = diagnostics.components[1].pivot_art_m
	_check(Vector3(elbow[0], elbow[1], elbow[2]).distance_to(Vector3(-2 + sqrt(8.0), -2 + sqrt(8.0), 0)) < 0.00001, "child hinge follows parent rigid transform", "carriers")
	presenter.apply_interpolation(1.0)
	diagnostics = presenter.get_diagnostics()
	var endpoint: Array = diagnostics.components[1].pivot_art_m
	_check(Vector3(endpoint[0], endpoint[1], endpoint[2]).distance_to(Vector3(-2, 2, 0)) < 0.00001, "articulated hierarchy reaches registered endpoint", "carriers")
	presenter.advance_presentation(5.0)
	_check(presenter.get_diagnostics().components[0].rotation_rad == diagnostics.components[0].rotation_rad, "missing source samples hold final pose", "carriers")
	_check(not presenter.apply_interpolation(NAN) and not presenter.set_camera_pan(Vector2(INF, 0)), "nonfinite display commands rejected", "carriers")
	_check(presenter.set_debug_view("alpha") and presenter.get_diagnostics().debug_view == "alpha", "neutral alpha view reaches machinery materials", "carriers")
	_check(presenter.set_debug_view("lit"), "inspection returns to authored presentation", "carriers")
	var invalid_package: Dictionary = package.duplicate(true)
	invalid_package.mechanisms[0].components[2].alternate_albedo = "res://tests/visual/compositor-alpha.svg"
	_check(not presenter.load_package(invalid_package, environment).ok, "differing material coverage rejected at runtime", "carriers")
	_check(presenter.get_diagnostics().package_generation == loaded.generation and presenter.get_diagnostics().components.size() == 3, "failed replacement preserves accepted visible package", "carriers")
	invalid_package = package.duplicate(true)
	invalid_package.mechanisms[0].components[0].parent_component = "child"
	_check(not presenter.load_package(invalid_package, environment).ok, "cyclic or out-of-order pivot parent rejected", "carriers")
	invalid_package = package.duplicate(true)
	invalid_package.mechanisms[0].components[0].albedo = "res://project.godot"
	_check(not presenter.load_package(invalid_package, environment).ok, "resource path cannot load executable code", "carriers")
	invalid_package = package.duplicate(true)
	invalid_package.mechanisms[0].components[0].dimensions_px = [128, 64]
	_check(not presenter.load_package(invalid_package, environment).ok, "false source dimensions rejected", "carriers")

	var fixture := Fixture.new()
	_check(fixture.configure(package).ok, "explicit laboratory fixture configures", "fixture")
	var external: Dictionary = package.duplicate(true)
	external.mechanisms[0].binding.source_kind = "external_authority"
	_check(not fixture.configure(external).ok, "fixture cannot claim external infrastructure authority", "fixture")
	var configured: Dictionary = fixture.export_state()
	for angle: Variant in [NAN, INF, true, "0.2", TAU * 17.0]:
		var malformed: Dictionary = package.duplicate(true)
		malformed.mechanisms[0].fixture.aligned_angle_rad = angle
		_check(not fixture.configure(malformed).ok and fixture.export_state() == configured, "invalid authored fixture angle rejects transactionally", "fixture")
	for invalid_power: Variant in [1, "true", null]:
		var malformed: Dictionary = package.duplicate(true)
		malformed.mechanisms[0].fixture.powered = invalid_power
		_check(not fixture.configure(malformed).ok and fixture.export_state() == configured, "ambiguous fixture power policy rejects transactionally", "fixture")
	var duplicate_command: Dictionary = package.duplicate(true)
	duplicate_command.mechanisms[0].commands.append("toggle")
	_check(not fixture.configure(duplicate_command).ok and fixture.export_state() == configured, "duplicate fixture command names reject before mutation", "fixture")
	presenter.load_package(package, environment)
	fixture.snapshot_ready.connect(presenter.apply_snapshot)
	for id: String in fixture.snapshots():
		_check(presenter.apply_snapshot(id, fixture.snapshots()[id]).ok, "fixture initial state seeds actual presenter", "fixture")
	var command_request: Dictionary = presenter.request_command("fixture_machine", "toggle")
	var command_result: Dictionary = fixture.command(command_request.request)
	_check(command_result.ok and command_result.accepted, "fixture accepts powered machinery request", "fixture")
	_check(presenter.apply_receipt("fixture_machine", command_result.receipt).ok, "fixture accepted receipt passes pending command fence", "fixture")
	_check(not fixture.command(command_request.request).ok, "duplicate fixture command cannot apply twice", "fixture")
	for i in 90:
		fixture.advance(1.0 / 120.0)
	_check(is_equal_approx(float(fixture.get_state("fixture_machine").position_fraction), 1.0), "fixed60Hz fixture reaches mechanical target", "fixture")
	_check(fixture.get_state("fixture_machine").passable, "accepted fixture state explicitly opens traversal proxy", "fixture")
	_check(fixture.set_group_condition(0.0, 0.0).ok, "lab power control publishes completed state", "fixture")
	command_request = presenter.request_command("fixture_machine", "toggle")
	command_result = fixture.command(command_request.request)
	_check(command_result.ok and not command_result.accepted, "powerless actuator request is visibly rejected", "fixture")
	_check(presenter.apply_receipt("fixture_machine", command_result.receipt).ok, "negative receipt clears pending request", "fixture")
	_check(fixture.set_group_condition(1.0, 0.9).ok, "lab damage state publishes", "fixture")
	command_result = fixture.command(presenter.request_command("fixture_machine", "toggle").request)
	_check(not command_result.accepted, "damaged mechanism interlock rejects motion", "fixture")
	presenter.apply_receipt("fixture_machine", command_result.receipt)
	command_result = fixture.command(presenter.request_command("fixture_machine", "repair").request)
	_check(command_result.accepted and fixture.get_state("fixture_machine").damage_fraction == 0, "repair fixture restores command eligibility", "fixture")
	presenter.apply_receipt("fixture_machine", command_result.receipt)
	var saved: Dictionary = fixture.export_state()
	var corrupted: Dictionary = saved.duplicate(true)
	corrupted.mechanisms.fixture_machine.targets.position_fraction = INF
	_check(not fixture.restore_state(corrupted).ok and fixture.export_state() == saved, "corrupt restore is transactional", "restore")
	corrupted = saved.duplicate(true)
	corrupted.schema_version = true
	_check(not fixture.restore_state(corrupted).ok and fixture.export_state() == saved, "boolean version cannot bypass restore schema", "restore")
	command_result = fixture.command(presenter.request_command("fixture_machine", "toggle").request)
	presenter.apply_receipt("fixture_machine", command_result.receipt)
	fixture.advance(0.25)
	_check(fixture.get_state("fixture_machine").position_fraction < 1.0, "fixture moved away from saved pose", "restore")
	var old_generation: int = int(presenter.get_snapshot("fixture_machine").generation)
	_check(fixture.restore_state(saved).ok, "valid lab state restores", "restore")
	_check(fixture.get_state("fixture_machine").position_fraction == 1.0 and int(presenter.get_snapshot("fixture_machine").generation) > old_generation, "restore cuts presentation with advanced generation", "restore")
	var saved_again: Dictionary = fixture.export_state()
	_check(saved_again.classification == "laboratory_fixture_only", "persistent record cannot be mistaken for gameplay save", "restore")
	var report: Dictionary = {"suite": "machinery006-contracts", "checks": checks, "failures": failures,
		"groups": groups, "render_evidence": false, "physics_claim": false, "engine": Engine.get_version_info()}
	var output: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output = argument.substr(9)
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output.get_base_dir())
		var file := FileAccess.open(output, FileAccess.WRITE)
		file.store_string(JSON.stringify(report, "\t"))
	print(JSON.stringify(report))
	presenter.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
