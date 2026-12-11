extends "/home/runner/work/ENTROPY-STATION/ENTROPY-STATION/presentation/telemetry/exhibition_benchmark.gd"

func _build_plan() -> String:
	_source_identity["evidence_kind"] = "headless_orchestration_fixture"
	_archive_sample_target = 16
	_capture_capacity = 48
	if _stage.catalogue.size() == 1:
		_stage.catalogue.append(_stage.catalogue[0].duplicate(true))
		_stage.get("_environment_selector").add_item("Repeated manifest for handoff fixture")
		_source_identity["fixture_repeated_manifest"] = true
	return super._build_plan()
