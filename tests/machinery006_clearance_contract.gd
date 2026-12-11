extends SceneTree
## Reject stale geometry at the actual authority boundary before scene admission.
const Fixture = preload("res://presentation/machinery_006/lab_fixture_authority.gd")
const Clearance = preload("res://presentation/machinery_006/passage_clearance.gd")
var checks: Array[Dictionary] = []
var output: String = "res://out/es006-machinery-delegated-002/clearance-contract.json"

func _initialize() -> void:
	call_deferred("_run")

func check(label: String, ok: bool, detail: Variant = null) -> void:
	checks.append({"name": label, "ok": ok, "detail": detail})
	if not ok: printerr("CLEARANCE CONTRACT FAIL: " + label)

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="): output = argument.trim_prefix("--output=")
	var paths: Array[String] = ["res://content/environments_006/low_bell_bunks/machinery.json", "res://content/environments_006/inversion_clinic/machinery.json", "res://content/environments_006/studies/breath_cistern/machinery.json"]
	for path: String in paths:
		var package: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var definition: Dictionary = package.mechanisms[0]
		var name_value: String = definition.id
		var fixture := Fixture.new()
		check(name_value + " measured geometry configures actual authority", fixture.configure(package).ok)
		var before: Dictionary = fixture.export_state()
		var g: Dictionary = definition.fixture.passage_clearance
		var qualified: Dictionary = Clearance.validate_definition(definition)
		check(name_value + " runtime validates complete bound geometry", qualified.ok, qualified)
		check(name_value + " source artwork SHA agrees with retained original bytes", FileAccess.get_sha256(g.binding.albedo) == g.source_albedo_sha256)
		var standing: float = Clearance.threshold_for_height(g, float(g.binding.standing_capsule.height_m))
		var crouched: float = Clearance.threshold_for_height(g, float(g.binding.standing_capsule.crouch_height_m))
		check(name_value + " supported stance thresholds are finite", is_finite(standing) and is_finite(crouched))
		check(name_value + " crouching changes only overhead admission", crouched < standing if g.model == "overhead_boundary" else is_equal_approx(crouched, standing))
		for bad_height: float in [NAN, INF, -1.0, 0.1, 5.0]:
			check(name_value + " unsupported capsule height fails closed", is_nan(Clearance.threshold_for_height(g, bad_height)))
		var mutations: Array[Dictionary] = [
			{"path": ["schema_version"], "value": true},
			{"path": ["model"], "value": "pixel_mask"},
			{"path": ["rest_boundary_px"], "value": NAN},
			{"path": ["open_boundary_px"], "value": float(g.open_boundary_px) + 10.0},
			{"path": ["capsule_limit_px"], "value": float(g.capsule_limit_px) + 2.0},
			{"path": ["margin_px"], "value": 10.0},
			{"path": ["source_witness_px", 0], "value": INF},
			{"path": ["source_alpha_threshold"], "value": 0},
			{"path": ["source_albedo_sha256"], "value": "unqualified"},
			{"path": ["binding", "translation_m", 0], "value": 999.0},
			{"path": ["binding", "offset_m", 1], "value": 999.0},
			{"path": ["binding", "extent_m", 0], "value": 999.0},
			{"path": ["binding", "gate_points_px", 0, 0], "value": 999.0},
			{"path": ["binding", "standing_capsule", "height_m"], "value": 1.8},
			{"path": ["binding", "standing_capsule", "crouch_height_m"], "value": 0.8},
			{"path": ["binding", "standing_capsule", "radius_m"], "value": 0.3},
			{"path": ["binding", "standing_capsule", "native_safe_margin_m"], "value": 0.02},
			{"path": ["binding", "support_surface", "points_px", 0, 1], "value": 999.0}]
		for mutation: Dictionary in mutations:
			var bad: Dictionary = package.duplicate(true)
			var at: Variant = bad.mechanisms[0].fixture.passage_clearance
			for index in mutation.path.size() - 1: at = at[mutation.path[index]]
			at[mutation.path.back()] = mutation.value
			var result: Dictionary = fixture.configure(bad)
			check(name_value + " stale/invalid geometry rejects atomically: " + str(mutation.path), not result.ok and fixture.export_state() == before, result)
		var actual_change: Dictionary = package.duplicate(true)
		for component: Dictionary in actual_change.mechanisms[0].components:
			if component.id == g.component_id: component.translation_m[0] = float(component.translation_m[0]) + 0.1
		check(name_value + " changed carrier cannot reuse old clearance", not fixture.configure(actual_change).ok and fixture.export_state() == before)
	var failed: Array[Dictionary] = []
	for item: Dictionary in checks:
		if not item.ok: failed.append(item)
	var report := {"schema_version": 1, "suite": "ES006-bound-clearance-contract", "engine": Engine.get_version_info().string,
		"checks": checks.size(), "failures": failed, "assertions": checks, "status": "PASS" if failed.is_empty() else "FAIL",
		"scope": "Actual fixture configuration, offline original-art hash and stale input rejection", "render_evidence": false}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output.get_base_dir()))
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(report, "\t") + "\n")
	else: failed.append({"name": "write evidence", "ok": false})
	print("ES006_CLEARANCE_CONTRACT=" + JSON.stringify({"checks": checks.size(), "failures": failed.size()}))
	quit(0 if failed.is_empty() else 1)
