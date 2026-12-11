extends SceneTree
const Stage = preload("res://presentation/spatial_006/spatial_stage.gd")
const Dock = preload("res://addons/environment_authoring_006/spatial_dock.gd")
var checks: Array[Dictionary] = []
func _initialize() -> void:
	call_deferred("run")
func check(name: String, ok: bool, detail: Variant = null) -> void:
	checks.append({"name":name,"ok":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+name)
func run() -> void:
	var dock: Control = Dock.new()
	root.add_child(dock)
	await process_frame
	var loaded: Dictionary = dock.call("load_path", "res://content/spatial_006/low_bell_bunks.json")
	check("authoring_loads_actual_sidecar", loaded.ok, loaded)
	var state: Dictionary = dock.call("get_dock_state")
	var original: Dictionary = state.document.duplicate(true)
	check("authoring_original_source_image_available", state.source_image_available)
	check("select_registered_anchor", dock.call("select_record", "anchors", "machine_control"))
	check("edit_fractional_pixel_anchor", dock.call("move_selected_point", Vector2(1400.25, 629.75)))
	state = dock.call("get_dock_state")
	var target: Dictionary = {}
	for anchor in state.document.anchors:
		if anchor.id == "machine_control": target = anchor
	check("anchor_edit_preserves_subpixel_value", target.position_px == [1400.25,629.75])
	dock.call("undo_edit")
	check("undo_restores_exact_document", dock.call("get_dock_state").document == original)
	dock.call("redo_edit")
	check("redo_reapplies_edit", dock.call("get_dock_state").document != original)
	var invalid: Dictionary = original.duplicate(true)
	invalid.anchors[1].id = invalid.anchors[0].id
	var rejected: Dictionary = dock.call("set_working_document", invalid)
	check("invalid_metadata_retains_good_document", not rejected.ok and dock.call("get_dock_state").document != invalid)
	DirAccess.make_dir_recursive_absolute("res://out/spatial006")
	var destination := "res://out/spatial006/authoring_saved.json"
	if FileAccess.file_exists(destination): DirAccess.remove_absolute(destination)
	var saved: Dictionary = dock.call("save_to_path", destination)
	check("explicit_save_writes_valid_json", saved.ok and FileAccess.file_exists(destination), saved)
	var reopened: Control = Dock.new()
	root.add_child(reopened)
	await process_frame
	check("saved_spatial_sidecar_reopens_in_authoring", reopened.load_path(destination).ok and reopened.get_dock_state().document == dock.get_dock_state().document)
	var runtime := Stage.new()
	root.add_child(runtime)
	runtime.set_enabled_input(false)
	var admitted: Dictionary = runtime.load_layout(destination)
	check("saved_sidecar_admits_actual_runtime_collision_fixture", admitted.ok and runtime.get_layout() == reopened.get_dock_state().document)
	var requests: Array[Dictionary] = []
	runtime.interaction_requested.connect(func(anchor_id: String, machine_id: String, command: String): requests.append({"anchor":anchor_id, "machine":machine_id, "command":command}))
	for tick in 40: await physics_frame
	runtime.set_fixture_controls(Vector2.RIGHT)
	for tick in 600:
		await physics_frame
		var nearest: Dictionary = runtime.get_nearest_interaction()
		if nearest.get("id") == "machine_control" and nearest.get("in_reach", false):
			runtime.request_nearest_interaction()
			break
	runtime.clear_fixture_controls()
	check("reopened_fractional_anchor_is_physically_reachable_and_emits_machine_request", requests.size() == 1 and requests[0].anchor == "machine_control" and requests[0].machine == "low_bell_privacy_curtain" and requests[0].command == "toggle", requests)
	runtime.queue_free()
	reopened.queue_free()
	await process_frame
	var file := FileAccess.open(destination,FileAccess.WRITE)
	file.store_string("{\"external_edit\": true}\n")
	file.close()
	var conflict: Dictionary = dock.call("save_to_path", destination)
	check("external_edit_fence_prevents_overwrite", not conflict.ok and FileAccess.get_file_as_string(destination).contains("external_edit"), conflict)
	var unsafe: Dictionary = dock.call("save_to_path", "res://../invalid.json")
	check("authoring_rejects_path_escape", not unsafe.ok)
	dock.queue_free()
	await process_frame
	var failed := 0
	for item in checks:
		if not item.ok: failed+=1
	var report := {"suite":"ES006-spatial-authoring", "engine":Engine.get_version_info().string,"passed":checks.size()-failed,"failed":failed,"checks":checks,"claim":"Actual shipped editor-dock methods; headless functional UI, not editor rendering"}
	file=FileAccess.open("res://out/spatial006/authoring.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	print("ES006_AUTHORING_RESULT ",checks.size()-failed,"/",checks.size()," passed")
	quit(1 if failed else 0)
