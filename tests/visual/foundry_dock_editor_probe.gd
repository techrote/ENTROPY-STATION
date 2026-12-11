@tool
extends EditorPlugin
## Qualification-only automation plugin. Enabled only in an isolated generated project.
const Probe = preload("res://tests/visual/foundry_dock_harness.gd")
var _finished: bool = false
func _enter_tree() -> void:
	if OS.get_environment("ES_FOUNDRY_PROBE_ACTIVE") == "1":
		call_deferred("_run")

func _dock() -> Control:
	return EditorInterface.get_base_control().find_child("FoundryControls",true,false) as Control

func _reveal(control: Control) -> void:
	var child: Node = control
	var parent: Node = child.get_parent()
	while parent != null:
		if parent is TabContainer and child is Control:
			var index: int = parent.get_tab_idx_from_control(child)
			if index >= 0:
				parent.current_tab = index
		child = parent
		parent = parent.get_parent()

func _run() -> void:
	var probe = Probe.new()
	var output: String = OS.get_environment("ES_FOUNDRY_EVIDENCE_DIR")
	var mode: String = OS.get_environment("ES_FOUNDRY_MODE")
	var dock: Control
	for index in 90:
		dock = _dock()
		if dock != null:
			break
		await get_tree().process_frame
	probe.check(Engine.is_editor_hint(), "actual native EditorPlugin execution")
	probe.check(EditorInterface.is_plugin_enabled("entropy_authoring"), "actual shipped authoring plugin enabled")
	probe.check(dock != null, "actual plugin creates its dock")
	if dock == null:
		_finish(probe.report(mode),output)
		return
	_reveal(dock)
	await get_tree().process_frame
	if mode == "standalone":
		await probe.run_standalone(dock,output)
	elif mode == "editor-scroll":
		await probe.run_scroll(dock,output)
	else:
		await probe.run(dock,output)
	# Exercise the actual Clear control before actual plugin retirement.
	probe.press("ClearPreview")
	await probe.settle()
	var weak: WeakRef = weakref(dock)
	var wrapper_weak: WeakRef = weakref(dock.get_parent())
	var old_id: int = dock.get_instance_id()
	EditorInterface.set_plugin_enabled("entropy_authoring",false)
	dock = null
	probe.dock = null
	await probe.settle(3)
	probe.check(weak.get_ref() == null, "disabling actual plugin retires its dock")
	probe.check(wrapper_weak.get_ref() == null, "disabling actual plugin retires its scroll wrapper")
	EditorInterface.set_plugin_enabled("entropy_authoring",true)
	for index in 90:
		dock = _dock()
		if dock != null:
			break
		await get_tree().process_frame
	probe.check(dock != null and dock.get_instance_id() != old_id, "reenabling actual plugin creates a fresh dock")
	if dock != null:
		probe.check(dock.get_preview_state().view == "lit", "new plugin instance begins with ordinary Lit view")
		probe.check(dock.get_parent() is ScrollContainer, "reenabled plugin restores its scroll wrapper")
	var report: Dictionary = probe.report(mode)
	if mode == "editor-scroll":
		report["plugin_lifecycle"] = "valid load, neutral map selection, vertical reachability, last-layer toggle, Clear, disable, reenable"
	elif mode == "standalone":
		report["plugin_lifecycle"] = "validation without compositor, selected map retention, invalid rejection, Clear, disable, reenable"
	else:
		report["plugin_lifecycle"] = "valid load, selected-map reload, invalid retention, Clear, disable, reenable"
	_finish(report,output)

func _finish(report: Dictionary, output: String) -> void:
	if _finished:
		return
	_finished = true
	DirAccess.make_dir_recursive_absolute(output)
	var file := FileAccess.open(output.path_join("dock-result.json"),FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report,"  ")+"\n")
	print("ES_FOUNDRY_DOCK_EDITOR="+JSON.stringify(report))
	get_tree().quit(0 if report.failures.is_empty() else 1)
