extends SceneTree
## Full environment intake and presentation integration. Headless evidence only.
const Scene = preload("res://scenes/laboratories/visual/exhibition.tscn")
const Preflight = preload("res://presentation/exhibition/manifest_preflight.gd")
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
	for broken_catalogue in [{}, {"environments":[]}, {"environments":["not an entry"]}, {"environments":[{"id":"x","manifest":"../outside.json"}]}, {"environments":[{"id":"x","manifest":"res://tests/fixtures/environment.json","title":5}]}]:
		check(not Preflight.inspect_catalogue(broken_catalogue).ok, "Malformed catalogue is rejected before UI construction")
	check(Preflight.inspect_catalogue({"environments":exhibition.catalogue}).ok, "Authenticated catalogue passes entry-level validation")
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
	check(exhibition.load_environment_index(0), "Reset fixture before external snapshot handoff")
	var external: Dictionary = exhibition.mock.snapshot()
	external.entity_id = "physical_probe:astronaut"
	external.physics_domain = "3d"
	external.state = {}
	external.generation = 1
	external.erase("tick")
	external.erase("sequence")
	check(not exhibition.apply_actor_snapshot(external), "Bare physical record requires completed transport timing")
	check(exhibition.mock.enabled, "Rejected handoff retains fixture binding")
	check(exhibition.apply_actor_snapshot(external,10,20), "Actual entity shape accepts external completed tick/sequence")
	check(not exhibition.mock.enabled, "Accepted physical record retires fixture motion")
	var first_position: Vector3 = exhibition.actor.position
	external.pose_m.position_xyz[0] = first_position.x + 1.0
	check(exhibition.apply_actor_snapshot(external,11,21), "Next completed record accepted")
	exhibition.actor.advance_presentation(1.0/120.0)
	check(exhibition.actor.position.x > first_position.x and exhibition.actor.position.x < first_position.x+1.0, "External transforms interpolate at sub-tick intervals")
	check(not exhibition.apply_actor_snapshot(external,11,21), "Duplicate completed transport record rejected")
	var wrong_entity: Dictionary = external.duplicate(true)
	wrong_entity.entity_id = "physical_probe:other"
	check(not exhibition.apply_actor_snapshot(wrong_entity,12,22), "Unannounced external entity replacement rejected")
	var before_hold: Vector3 = exhibition.actor.position
	exhibition.actor.advance_presentation(1.0)
	var held_pose: Vector3 = exhibition.actor.position
	exhibition.actor.advance_presentation(1.0)
	check(exhibition.actor.position == held_pose and held_pose.x > before_hold.x, "Missing updates hold the completed pose without extrapolation or rewind")
	check(exhibition.load_environment_index(0) and exhibition.mock.enabled, "Explicit environment transition restores labelled exhibition fixture")
	var malformed_fields: Array = [
		["lights", "string instead of an array"],
		["lights", ["string instead of a descriptor"]],
		["lights", [{"position_m":[0,1]}]],
		["lights", [{"position_m":[0,1,2],"energy":"bright"}]],
		["lights", [{"position_m":[0,1,2],"color":[-1,0,0]}]],
		["traversal", "invalid object"],
		["traversal", {"bounds_m":[1,-1,-5,5]}],
		["traversal", {"bounds_m":[-1,1,-5,5],"floor_y_m":100}],
		["fx_regions", ["invalid descriptor"]],
		["fx_regions", [{"id":"bad","kind":"steam","position_m":[NAN,0,0]}]],
		["title", ["not a string"]]
	]
	for field in malformed_fields:
		var candidate: Dictionary = exhibition.current_manifest.duplicate(true)
		candidate[field[0]] = field[1]
		check(not Preflight.inspect(candidate).ok, "Malformed consumed metadata rejected: " + str(field[0]))
	var previous_id: String = str(exhibition.current_manifest.environment_id)
	var previous_generation: int = int(exhibition.compositor.get_statistics().generation)
	var invalid_metadata: Dictionary = exhibition.current_manifest.duplicate(true)
	invalid_metadata["lights"] = ["This formerly reached _rebuild_lights after replacing artwork"]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out"))
	var invalid_path := "res://out/exhibition-invalid-intake.json"
	var invalid_file := FileAccess.open(invalid_path, FileAccess.WRITE)
	invalid_file.store_string(JSON.stringify(invalid_metadata))
	invalid_file.close()
	check(not await exhibition._request_manifest(invalid_path), "Threaded UI path rejects malformed light metadata")
	check(str(exhibition.current_manifest.environment_id) == previous_id, "Malformed preview retains current environment")
	check(int(exhibition.compositor.get_statistics().generation) == previous_generation, "Malformed preview does not publish a partial scene")
	check(exhibition.spatial_fx.environment_id == previous_id, "Effects and art remain in the same environment after rejection")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(invalid_path))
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

