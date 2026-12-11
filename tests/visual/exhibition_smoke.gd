extends SceneTree
## Full environment intake and presentation integration. Headless evidence only.
const Scene = preload("res://scenes/laboratories/visual/exhibition.tscn")
var checks: int = 0
var failures: Array[String] = []
func _initialize() -> void:
	call_deferred("_run")
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error(message)
func _run() -> void:
	var exhibition = Scene.instantiate()
	root.add_child(exhibition)
	await process_frame
	check(exhibition.ready_ok, "Exhibition loads an actual authored environment")
	check(exhibition.catalogue.size() >= 1, "Catalogue has usable environment entries")
	var expected := OS.get_environment("ES_VISUAL_EXPECTED_ENVIRONMENTS")
	if not expected.is_empty():
		check(exhibition.catalogue.size() == int(expected), "Expected complete collection is present")
	if not exhibition.ready_ok:
		_finish(exhibition)
		return
	for index in exhibition.catalogue.size():
		check(exhibition.load_environment_index(index), "Environment %d load" % index)
		await process_frame
		var stats: Dictionary = exhibition.compositor.get_statistics()
		check(int(stats.layer_count) >= 4, "Environment %d has independent depth layers" % index)
		check(int(stats.full_resolution_layer_viewports) == 0, "No per-layer viewport allocation")
		check(exhibition.current_manifest.get("anchors", []).size() >= 2, "Traversal anchors survive import")
		for quality in ["performance","balanced","full"]:
			check(exhibition.set_quality(quality), "Quality preset " + quality)
			check(exhibition.compositor.get_statistics().quality == quality, "Compositor receives quality")
		for debug in ["lit","normal","emissive","depth","alpha","roughness"]:
			check(exhibition.compositor.set_debug_view(debug), "Map inspection " + debug)
		exhibition.compositor.set_debug_view("lit")
		var records: Array = exhibition.compositor.get_layer_records()
		var id: String = str(records.back().id)
		check(exhibition.compositor.set_layer_visible(id,false), "Hide actual foreground")
		check(exhibition.compositor.solo_layer(id), "Solo actual foreground")
		check(exhibition.compositor.solo_layer(""), "Restore every layer")
		var path: String = str(exhibition.catalogue[index].manifest)
		check(await exhibition._request_manifest(path), "Threaded user-flow environment request")
		check(exhibition.streamer.get_status().inflight_texture_requests == 0, "Completed loads release in-flight slots")
		exhibition.mock.enabled = true
		var before: Vector3 = exhibition.mock.position_m
		var snapshot: Dictionary = exhibition.mock.advance(.02,Vector3.RIGHT)
		check(float(snapshot.pose_m.position_xyz[0]) > before.x, "Continuous presentation motion")
		check(exhibition.actor.apply_snapshot(snapshot), "Live model consumes completed snapshot")
		var stale: Dictionary = snapshot.duplicate(true)
		stale.generation = int(snapshot.generation)-1
		check(not exhibition.actor.apply_snapshot(stale), "Stale pose is rejected")
		var invalid: Dictionary = snapshot.duplicate(true)
		invalid.pose_m.position_xyz = [NAN,0,0]
		check(not exhibition.actor.apply_snapshot(invalid), "Nonfinite pose is rejected")
	check(not exhibition.set_quality("unknown"), "Invalid quality rejected")
	var current: String = str(exhibition.compositor.get_manifest().environment_id)
	var invalid_load: Dictionary = exhibition.compositor.load_manifest({"schema_version":999})
	check(not invalid_load.ok, "Malformed environment rejected")
	check(exhibition.compositor.get_manifest().environment_id == current, "Malformed input preserves live environment")
	for cycle in 12:
		check(exhibition.load_environment_index(cycle % exhibition.catalogue.size()), "Repeated sector cycle %d" % cycle)
		await process_frame
		check(exhibition.compositor.get_child_count() == 1, "One active layer container after retirement")
	await exhibition.streamer.cancel_and_drain()
	check(exhibition.streamer.is_idle(), "Streaming jobs drain before shutdown")
	_finish(exhibition)
func _finish(exhibition: Node) -> void:
	exhibition.queue_free()
	print("ES_EXHIBITION_SMOKE=" + JSON.stringify({"schema_version":1,"classification":"headless_functional",
		"checks":checks,"failures":failures,"hardware_acceptance":false}))
	quit(0 if failures.is_empty() else 1)

