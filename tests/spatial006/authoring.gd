extends SceneTree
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
