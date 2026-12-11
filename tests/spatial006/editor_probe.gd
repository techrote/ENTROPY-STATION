@tool
extends EditorPlugin
## Qualification-only plugin, installed in an isolated copy by editor_run.py.
var checks: Array[Dictionary] = []
var captures: Array[Dictionary] = []
var output: String
var _finished: bool = false
func _enter_tree() -> void:
	if OS.get_environment("ES006_SPATIAL_PROBE_ACTIVE")=="1":call_deferred("run")
func check(name: String,ok: bool,detail: Variant=null) -> void:
	checks.append({"name":name,"ok":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+name)
func settle(count: int=4) -> void:
	for index in count:
		await get_tree().process_frame
		RenderingServer.force_draw(false)
func capture(name: String) -> void:
	await settle()
	var picture:=EditorInterface.get_base_control().get_viewport().get_texture().get_image()
	var path:=output.path_join(name+".png")
	check("save_editor_capture:"+name,not picture.is_empty() and picture.save_png(path)==OK)
	captures.append({"file":name+".png","dimensions_px":[picture.get_width(),picture.get_height()]})
func _dock() -> Control:
	return EditorInterface.get_base_control().find_child("SpatialControls006",true,false) as Control
func reveal(control: Control) -> void:
	var child: Node=control
	var parent: Node=control.get_parent()
	while parent!=null:
		if parent is TabContainer and child is Control:
			var index: int=parent.get_tab_idx_from_control(child)
			if index>=0:parent.current_tab=index
		child=parent;parent=parent.get_parent()
func press(dock: Control,name: String) -> void:
	var button:=dock.find_child(name,true,false) as Button
	check("actual_control:"+name,button!=null)
	if button!=null:button.pressed.emit()
func run() -> void:
	output=OS.get_environment("ES006_SPATIAL_PROBE_OUTPUT")
	DirAccess.make_dir_recursive_absolute(output)
	var dock: Control
	for index in 120:
		dock=_dock()
		if dock!=null:break
		await get_tree().process_frame
	check("native_editor_plugin_execution",Engine.is_editor_hint() and DisplayServer.get_name()!="headless")
	check("shipped_spatial_plugin_enabled",EditorInterface.is_plugin_enabled("environment_authoring_006"))
	check("shipped_scrollable_dock_created",dock!=null and dock.get_parent() is ScrollContainer)
	if dock==null:finish();return
	reveal(dock)
	await settle()
	press(dock,"LoadSpatialLayout")
	var state: Dictionary=dock.call("get_dock_state")
	check("actual_load_button_reads_source_and_layout",state.document.get("environment_id")=="es:low_bell_bunks" and state.source_image_available,state)
	await capture("01-spatial-editor-loaded")
	var records:=dock.find_child("SpatialRecord",true,false) as OptionButton
	var chosen: int=-1
	for index in records.item_count:
		var metadata: Dictionary=records.get_item_metadata(index)
		if metadata.section=="anchors" and metadata.id=="machine_control":chosen=index;break
	check("actual_record_selector_has_machine_anchor",chosen>=0)
	if chosen>=0:
		records.select(chosen);records.item_selected.emit(chosen)
	var canvas:=dock.find_child("RegisteredSourceCanvas",true,false) as Control
	var target:=Vector2(1410.25,640.75)
	var local: Vector2=canvas.call("source_to_control",target)
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT;event.pressed=true;event.position=local
	canvas.call("_gui_input",event)
	event.pressed=false;canvas.call("_gui_input",event)
	state=dock.call("get_dock_state")
	var position: Array=[]
	for anchor in state.document.anchors:
		if anchor.id=="machine_control":position=anchor.position_px
	check("actual_canvas_click_maps_fractional_source_pixels",position.size()==2 and absf(position[0]-target.x)<.02 and absf(position[1]-target.y)<.02,position)
	await capture("02-spatial-editor-point-edited")
	var retained: Dictionary=state.document.duplicate(true)
	var editor:=dock.find_child("SpatialDocument",true,false) as TextEdit
	editor.text="{ invalid json"
	press(dock,"ValidateSpatialJson")
	check("actual_validation_button_preserves_good_preview",dock.call("get_dock_state").document==retained)
	dock.call("undo_edit")
	check("actual_undo_restores_original_anchor",dock.call("get_dock_state").document!=retained)
	dock.call("redo_edit")
	check("actual_redo_restores_edited_anchor",dock.call("get_dock_state").document==retained)
	var scroll:=dock.get_parent() as ScrollContainer
	scroll.scroll_vertical=100000
	await settle()
	var save_path: LineEdit=dock.find_child("SpatialPath",true,false) as LineEdit
	save_path.text="res://edited-layout.json"
	press(dock,"SaveSpatialLayout")
	check("actual_save_button_writes_selected_sidecar",FileAccess.file_exists("res://edited-layout.json"))
	await capture("03-spatial-editor-scroll-save")
	var package := EditorInterface.get_base_control().find_child("PackageControls006",true,false) as Control
	check("shipped_package_workbench_created", package != null)
	if package != null:
		reveal(package)
		var selector := package.find_child("EnvironmentPackage",true,false) as OptionButton
		selector.select(1)
		press(package,"LoadEnvironmentPackage")
		var package_state: Dictionary = package.get_package_state()
		check("actual_package_load_validates_all_sidecars", package_state.environment_id == "es:inversion_clinic", package_state.status)
		var inspection := package.find_child("PackageInspectionCanvas",true,false) as Control
		var pivot := Vector2(1234.25,800.75)
		var pivot_event := InputEventMouseButton.new()
		pivot_event.button_index = MOUSE_BUTTON_LEFT
		pivot_event.pressed = true
		pivot_event.position = inspection.source_to_control(pivot)
		inspection._gui_input(pivot_event)
		pivot_event.pressed = false
		inspection._gui_input(pivot_event)
		package_state = package.get_package_state()
		var actual_pivot: Array = package_state.machinery.mechanisms[0].components[0].pivot_px
		check("actual_package_canvas_edits_fractional_pivot", absf(actual_pivot[0]-pivot.x)<0.02 and absf(actual_pivot[1]-pivot.y)<0.02, actual_pivot)
		await capture("04-package-component-pivot")
		var alpha_control := package.find_child("AlphaCoverageView",true,false) as CheckButton
		alpha_control.button_pressed = true
		var native_control := package.find_child("NativePixelView",true,false) as CheckButton
		native_control.button_pressed = true
		check("actual_package_native_alpha_controls", package.get_package_state().alpha and package.get_package_state().native_scale and inspection.image_rect().size == Vector2(1536,1024))
		await capture("05-package-native-alpha")
		package.find_child("MachinerySavePath",true,false).text = "res://edited-machinery.json"
		press(package,"SaveMachineryPackage")
		check("actual_package_metadata_save_roundtrips", FileAccess.file_exists("res://edited-machinery.json") and JSON.parse_string(FileAccess.get_file_as_string("res://edited-machinery.json")) == package.get_package_state().machinery)
		package = null
	var dock_weak:=weakref(dock)
	var wrapper_weak:=weakref(scroll)
	EditorInterface.set_plugin_enabled("environment_authoring_006",false)
	dock=null;scroll=null;records=null;canvas=null;editor=null;save_path=null
	await settle(6)
	check("plugin_disable_retires_dock_and_wrapper",dock_weak.get_ref()==null and wrapper_weak.get_ref()==null)
	EditorInterface.set_plugin_enabled("environment_authoring_006",true)
	await settle(8)
	dock=_dock()
	check("plugin_reenable_creates_fresh_empty_authoring_dock",dock!=null and dock.call("get_dock_state").document.is_empty())
	finish()
func finish() -> void:
	if _finished:return
	_finished=true
	var failed:=0
	for item in checks:
		if not item.ok:failed+=1
	var report: Dictionary={"suite":"ES006-native-editor-spatial-workbench","engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"passed":checks.size()-failed,"failed":failed,"checks":checks,"captures":captures,"claim":"Actual shipped EditorPlugin controls and source-pixel mouse handler in isolated native editor; software-rendered functional evidence."}
	var file:=FileAccess.open(output.path_join("editor.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	print("ES006_NATIVE_EDITOR_RESULT ",checks.size()-failed,"/",checks.size()," passed")
	get_tree().quit(1 if failed else 0)
