extends SceneTree
const Dock = preload("res://addons/environment_authoring_006/package_dock.gd")
const Document = preload("res://addons/environment_authoring_006/package_document.gd")
var checks: Array[Dictionary] = []
var output := "res://out/spatial006/package-authoring.json"
func _initialize() -> void: call_deferred("run")
func check(name: String, ok: bool, detail: Variant = null) -> void:
	checks.append({"name":name, "ok":ok, "detail":detail})
	print(("PASS " if ok else "FAIL ") + name)
func run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="): output = argument.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output.get_base_dir()))
	var dock := Dock.new()
	root.add_child(dock)
	await process_frame
	var packages := dock.find_child("EnvironmentPackage", true, false) as OptionButton
	check("seven_authored_packages_are_discoverable", packages.item_count == 7)
	for index in packages.item_count:
		check("complete_package_validation_" + str(index), dock.load_package(index).ok)
	check("clinic_working_copy_loads", dock.load_package(1).ok)
	var original: Dictionary = dock.get_package_state().machinery.duplicate(true)
	var path := "res://content/environments_006/inversion_clinic/divider_frame.png"
	var source_digest := FileAccess.get_sha256(path)
	var canvas := dock.find_child("PackageInspectionCanvas", true, false) as Control
	canvas.size = Vector2(360, 300)
	var desired := Vector2(1234.25, 800.75)
	var control: Vector2 = canvas.source_to_control(desired)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = control
	canvas._gui_input(press)
	press.pressed = false
	canvas._gui_input(press)
	var state: Dictionary = dock.get_package_state()
	var pivot: Array = state.machinery.mechanisms[0].components[0].pivot_px
	check("source_mouse_edit_preserves_fractional_pixel_pivot", absf(pivot[0]-desired.x)<0.01 and absf(pivot[1]-desired.y)<0.01, pivot)
	check("pivot_edit_marks_metadata_dirty", state.dirty)
	check("dirty_package_cannot_be_silently_replaced", not dock.load_package(2).ok and dock.get_package_state().environment_id == "es:inversion_clinic")
	dock.find_child("UndoPackageEdit", true, false).pressed.emit()
	check("undo_restores_exact_package_and_clean_state", dock.get_package_state().machinery == original and not dock.get_package_state().dirty)
	dock.find_child("RedoPackageEdit", true, false).pressed.emit()
	check("redo_restores_pivot_edit", dock.get_package_state().machinery == state.machinery)
	var editor := dock.find_child("MachineryPackageDocument", true, false) as TextEdit
	editor.text = "{broken"
	# Evidence may be stored outside the project; editable metadata remains an
	# explicitly project-relative temporary fixture under the ignored out tree.
	var metadata_directory := "res://out/spatial006/package-roundtrip-" + str(OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(metadata_directory))
	var destination := metadata_directory.path_join("roundtrip-machinery.json")
	if FileAccess.file_exists(destination): DirAccess.remove_absolute(destination)
	dock.find_child("MachinerySavePath", true, false).text = destination
	check("invalid_pending_json_cannot_save_or_replace_working_copy", not dock.save_metadata().ok and not FileAccess.file_exists(destination) and dock.get_package_state().machinery == state.machinery)
	editor.text = JSON.stringify(state.machinery, "", true, true)
	var saved: Dictionary = dock.save_metadata()
	check("explicit_validated_save_writes_exact_machine_state", saved.ok and JSON.parse_string(FileAccess.get_file_as_string(destination)) == state.machinery, saved)
	var reloaded = Document.new()
	var entry: Dictionary = dock.document.entry.duplicate(true)
	check("saved_metadata_roundtrips_complete_package", reloaded.load_entry(entry).ok and reloaded.machinery == state.machinery)
	var invalid: Dictionary = state.machinery.duplicate(true)
	invalid.mechanisms[0].components[0].pivot_px = [-1, 600]
	check("out_of_frame_pivot_is_rejected", not reloaded.apply_machinery(invalid).ok and reloaded.machinery == state.machinery)
	var stale_clearance: Dictionary = state.machinery.duplicate(true)
	stale_clearance.mechanisms[0].components[0].translation_m[0] -= 0.01
	var stale_rejected: Dictionary = reloaded.apply_machinery(stale_clearance)
	check("changed_motion_explicitly_invalidates_clearance_metadata", not stale_rejected.ok and str(stale_rejected).contains("Registered carrier changed") and reloaded.machinery == state.machinery, stale_rejected)
	var stale := FileAccess.open(destination, FileAccess.WRITE)
	stale.store_string("{\"external_edit\":true}\n")
	stale.close()
	check("external_file_version_fence_prevents_overwrite", not dock.save_metadata().ok and FileAccess.get_file_as_string(destination).contains("external_edit"))
	check("authoring_rejects_path_escape", not dock.document.save_machinery("res://../escaped.json").ok)
	check("all_edits_preserve_native_image_bytes", FileAccess.get_sha256(path) == source_digest)
	var native := dock.find_child("NativePixelView", true, false) as CheckButton
	native.button_pressed = true
	check("native_one_to_one_canvas_uses_actual_dimensions", canvas.image_rect().size == Vector2(1536, 1024))
	var alpha := dock.find_child("AlphaCoverageView", true, false) as CheckButton
	alpha.button_pressed = true
	check("alpha_inspection_is_independent_of_pixels", dock.get_package_state().alpha and FileAccess.get_sha256(path) == source_digest)
	dock.queue_free()
	await process_frame
	var failed := 0
	for item in checks:
		if not item.ok: failed += 1
	var report := {"suite":"ES006-package-authoring-roundtrip", "engine":Engine.get_version_info().string, "passed":checks.size()-failed, "failed":failed, "checks":checks, "claim":"Actual package workbench controls, source-pixel click, full package validation, persistence conflict and metadata/image round-trip; headless functional evidence."}
	var file := FileAccess.open(output, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	print("ES006_PACKAGE_AUTHORING_RESULT ", checks.size()-failed, "/", checks.size(), " passed")
	quit(1 if failed else 0)
