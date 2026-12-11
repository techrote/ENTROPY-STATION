extends SceneTree
const Dock = preload("res://addons/entropy_authoring/authoring_dock.gd")
const Probe = preload("res://tests/visual/foundry_dock_harness.gd")
var done: bool = false
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	root.size = Vector2i(720,1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size = Vector2i.ZERO
	var scroll := ScrollContainer.new()
	root.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dock := Dock.new()
	dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(dock)
	await process_frame
	var probe = Probe.new()
	var output: String = OS.get_environment("ES_FOUNDRY_EVIDENCE_DIR")
	var report: Dictionary = await probe.run(dock,output)
	dock.queue_free()
	await process_frame
	var file := FileAccess.open(output.path_join("dock-result.json"),FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report,"  ")+"\n")
	print("ES_FOUNDRY_DOCK="+JSON.stringify(report))
	quit(0 if report.failures.is_empty() else 1)
