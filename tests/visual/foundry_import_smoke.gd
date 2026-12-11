extends SceneTree

const Importer = preload("res://addons/entropy_authoring/manifest_importer.gd")
const Dock = preload("res://addons/entropy_authoring/authoring_dock.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func _run() -> void:
	var valid := Importer.inspect_file("res://tests/fixtures/environment.json", true)
	_check(valid["ok"], "v1 foundation fixture remains importable")
	_check(valid["assets"].size() == 1, "real SVG dimensions decoded")
	_check(valid["assets"]["res://tests/fixtures/layer.svg"]["dimensions_px"] == [128, 64], "actual SVG dimensions")
	var baseline: Dictionary = valid["manifest"].duplicate(true)
	baseline["schema_version"] = 2
	baseline["provenance"] = {"type":"test_original","rights":"project test fixture","alpha":"straight"}
	baseline["layers"][0]["dimensions_px"] = [128, 64]
	_check(Importer.inspect_dictionary(baseline, true)["ok"], "v2 explicit dimensions and provenance accepted")
	for unsafe in ["../file", "user://secret", "https://external/image.png", "res://a/../b.png", "res://a/%2e%2e/b.png", "res://a//b.png", "res://.godot/cache", "res://a/.hidden", "res://a/b.png?x=1", "res://a\\b.png"]:
		_check(not Importer.safe_path(unsafe), "reject unsafe path " + unsafe)
	var bad := baseline.duplicate(true)
	bad["layers"].append(bad["layers"][0].duplicate(true))
	_check(not Importer.inspect_dictionary(bad, false)["ok"], "duplicate layer rejected")
	bad = baseline.duplicate(true)
	bad["layers"][0]["dimensions_px"] = [64, 64]
	_check(not Importer.inspect_dictionary(bad, true)["ok"], "dimension mismatch rejected")
	bad = baseline.duplicate(true)
	bad["layers"][0]["parallax"] = INF
	_check(not Importer.inspect_dictionary(bad, false)["ok"], "nonfinite parallax rejected")
	bad = baseline.duplicate(true)
	bad["layers"][0]["maps"] = {"depth":"res://tests/fixtures/layer.svg"}
	_check(not Importer.inspect_dictionary(bad, false)["ok"], "depth without calibration rejected")
	bad = baseline.duplicate(true)
	bad["anchors"].append(bad["anchors"][0].duplicate(true))
	_check(not Importer.inspect_dictionary(bad, false)["ok"], "duplicate anchor rejected")
	bad = baseline.duplicate(true)
	bad["camera"] = {"near_m":5, "far_m":1}
	_check(not Importer.inspect_dictionary(bad, false)["ok"], "invalid clip interval rejected")
	bad = baseline.duplicate(true)
	bad["layers"][0]["dimensions_px"] = [1.5, 64]
	_check(not Importer.inspect_dictionary(bad, false)["ok"], "fractional pixel dimensions rejected")
	for metadata in [
		{"lights":[{"id":"lamp","position_m":[0,1,2],"color":"orange"}]},
		{"fx_regions":[{"id":"dust","kind":"dust","position_m":[0,0,0],"extent_m":[1,1000,1]}]},
		{"traversal":{"bounds_m":[4,-4,0,10]}},
		{"title":{"unexpected":"object"}}
	]:
		bad = baseline.duplicate(true)
		bad.merge(metadata, true)
		_check(not Importer.inspect_dictionary(bad, false)["ok"], "malformed presentation descriptor rejected")
	var fake_exr := PackedByteArray()
	fake_exr.resize(8)
	fake_exr.encode_u32(0, 20000630)
	fake_exr.encode_u32(4, 0x1002)
	_check(not Importer._exr_header_error(fake_exr).is_empty(), "multipart EXR rejected before decode")
	fake_exr.encode_u32(4, 2)
	_check(not Importer._exr_header_error(fake_exr).is_empty(), "missing EXR dataWindow rejected before decode")
	var header_path := "res://tests/visual/temporary_oversize_header.png"
	var header_file := FileAccess.open(header_path, FileAccess.WRITE)
	header_file.store_buffer(PackedByteArray([137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82]))
	header_file.big_endian = true
	header_file.store_32(100000)
	header_file.store_32(100000)
	header_file.store_buffer(PackedByteArray([8,6,0,0,0,0,0,0,0]))
	header_file.close()
	bad = baseline.duplicate(true)
	bad["layers"][0]["albedo"] = header_path
	_check(not Importer.inspect_dictionary(bad, true)["ok"], "oversized PNG rejected before decode")
	DirAccess.remove_absolute(header_path)
	var dock := Dock.new()
	root.add_child(dock)
	await process_frame
	_check(dock.get_child_count() >= 10, "authoring dock builds actual UI")
	dock.queue_free()
	await process_frame
	print("ES_FOUNDRY_IMPORT ", JSON.stringify({"checks":checks,"failures":failures,"engine":Engine.get_version_info()["string"],"evidence_class":"headless_functional"}))
	quit(0 if failures == 0 else 1)
