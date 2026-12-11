extends SceneTree
## Native full-asset admission and completed-state exercise, separate from rendered evidence.
const Presenter = preload("res://presentation/machinery_006/machinery_presenter.gd")
const Fixture = preload("res://presentation/machinery_006/lab_fixture_authority.gd")
var checks: int = 0
var failures: int = 0
var observations: Array[Dictionary] = []
func _initialize() -> void:
	call_deferred("_run")
func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("MACHINERY006 ASSETS: " + message)
func _run() -> void:
	var output: String = "out/es006-machinery/assets.json"
	var include_studies: bool = false
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output = argument.substr(9)
		if argument == "--studies":
			include_studies = true
	var catalogue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/environments_006/catalogue.json"))
	var entries: Array = catalogue.environments.duplicate(true)
	if include_studies:
		var studies: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/environments_006/studies/catalogue.json"))
		entries.append_array(studies.environments)
	var presenter := Presenter.new()
	presenter.set_process(false)
	root.add_child(presenter)
	for entry: Dictionary in entries:
		var environment: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(entry.manifest))
		var package: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(entry.machinery))
		var loaded: Dictionary = presenter.load_package(package, environment)
		_check(loaded.ok, str(entry.id) + " complete asset package loads: " + str(loaded))
		if not loaded.ok:
			continue
		var fixture := Fixture.new()
		_check(fixture.configure(package).ok, str(entry.id) + " explicit fixture configures")
		fixture.snapshot_ready.connect(presenter.apply_snapshot)
		for id: String in fixture.snapshots():
			_check(presenter.apply_snapshot(id, fixture.snapshots()[id]).ok, id + " seeds completed state")
			var before: Dictionary = presenter.get_snapshot(id)
			var command_name: String = str(package.mechanisms[0].get("default_command", "toggle"))
			if id == "breath_cistern_membrane":
				var early: Dictionary = presenter.request_command(id, command_name)
				var blocked: Dictionary = fixture.command(early.request)
				_check(not blocked.accepted, "membrane declared pressure interlock rejects opening")
				presenter.apply_receipt(id, blocked.receipt)
				var equalize: Dictionary = fixture.command(presenter.request_command(id, "equalize").request)
				_check(equalize.accepted, "explicit laboratory equalization command accepted")
				presenter.apply_receipt(id, equalize.receipt)
			var requested: Dictionary = presenter.request_command(id, command_name)
			_check(requested.ok, id + " produces command without direct presentation mutation")
			var command: Dictionary = fixture.command(requested.request)
			_check(command.ok and command.accepted, id + " command accepted by fixture")
			_check(presenter.apply_receipt(id, command.receipt).ok, id + " matches command receipt")
			for i in 300:
				fixture.advance(1.0 / 60.0)
				presenter.advance_presentation(1.0 / 60.0)
			_check(presenter.get_snapshot(id).state != before.state, id + " visible state changed from completed source")
			var saved: Dictionary = fixture.export_state()
			_check(fixture.restore_state(saved).ok, id + " persistent fixture state restores")
			_check(int(presenter.get_snapshot(id).generation) > int(before.generation), id + " restored generation fences old display")
			observations.append({"id": entry.id, "machine_id": id, "display": presenter.get_diagnostics(), "final_state": fixture.get_state(id)})
		fixture.snapshot_ready.disconnect(presenter.apply_snapshot)
		presenter.clear_package()
		await process_frame
	var report: Dictionary = {"suite": "machinery006-assets", "checks": checks, "failures": failures,
		"observations": observations, "render_evidence": false, "physical_authority": false,
		"engine": Engine.get_version_info()}
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var file := FileAccess.open(output, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	print(JSON.stringify({"suite": report.suite, "checks": checks, "failures": failures, "environments": observations.size(), "output": output}))
	presenter.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
