@tool
extends VBoxContainer
## One preview viewport for the entire environment, not one per art layer.

const Importer = preload("res://addons/entropy_authoring/manifest_importer.gd")
const RENDERER_PATH := "res://presentation/layered/layered_environment.gd"
const PreviewDisplay = preload("res://addons/entropy_authoring/preview_display.gd")
const MAP_VIEWS := ["lit", "albedo", "normal", "emissive", "depth", "alpha", "roughness", "ao"]
var _path: LineEdit
var _status: Label
var _report: TextEdit
var _layer_box: VBoxContainer
var _viewport: SubViewport
var _stage: Node3D
var _camera: Camera3D
var _renderer: Node3D
var _worklight: OmniLight3D
var _file_dialog: FileDialog
var _current_report: Dictionary = {}
var _pan := Vector2.ZERO
var _preview_environment: Environment
var _display_policy = PreviewDisplay.new()
var _maps: OptionButton
var _inspection_note: Label
var _selected_view: String = "lit"
var _depth_enabled: bool = false
var _normal_strength: float = 1.0
var _emission_strength: float = 1.0

func _ready() -> void:
	custom_minimum_size = Vector2(330, 600)
	var title := Label.new()
	title.text = "ORBITAL FOUNDRY"
	title.add_theme_font_size_override("font_size", 18)
	add_child(title)
	var hint := Label.new()
	hint.text = "Layered environment import and calibration"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)
	_path = LineEdit.new()
	_path.name = "ManifestPath"
	_path.placeholder_text = "res://content/architecture/.../environment.json"
	_path.text = "res://content/architecture/ossuary_conduit/environment.json"
	_path.text_submitted.connect(func(_text: String): _inspect())
	add_child(_path)
	var buttons := HBoxContainer.new()
	add_child(buttons)
	_button(buttons, "Browse", _browse)
	_button(buttons, "Validate + preview", _inspect).name = "ValidatePreview"
	_button(buttons, "Clear", _clear_preview).name = "ClearPreview"
	_status = Label.new()
	_status.text = "Choose an environment manifest."
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	var container := SubViewportContainer.new()
	container.name = "EnvironmentPreview"
	container.custom_minimum_size = Vector2(320, 180)
	container.stretch = true
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(container)
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(768, 432)
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(_viewport)
	_stage = Node3D.new()
	_viewport.add_child(_stage)
	_camera = Camera3D.new()
	_camera.current = true
	_stage.add_child(_camera)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.008, 0.012, 0.016)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.32, 0.39, 0.45)
	world.environment.ambient_light_energy = 0.5
	world.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_preview_environment = world.environment
	_display_policy.bind(_preview_environment)
	_stage.add_child(world)
	_worklight = OmniLight3D.new()
	_worklight.position = Vector3(-5, 4, 5)
	_worklight.light_color = Color(1.0, 0.66, 0.35)
	_worklight.light_energy = 2.0
	_worklight.omni_range = 20.0
	_stage.add_child(_worklight)
	var view_row := HBoxContainer.new()
	add_child(view_row)
	var view_label := Label.new()
	view_label.text = "Map view"
	view_row.add_child(view_label)
	_maps = OptionButton.new()
	_maps.name = "MapView"
	for view: String in MAP_VIEWS:
		_maps.add_item(view.capitalize())
		_maps.set_item_metadata(_maps.item_count - 1, view)
	_maps.item_selected.connect(func(index: int): set_map_view(str(_maps.get_item_metadata(index))))
	view_row.add_child(_maps)
	_inspection_note = Label.new()
	_inspection_note.name = "InspectionNote"
	_inspection_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspection_note.custom_minimum_size.x = 310
	add_child(_inspection_note)
	_update_inspection_note()
	var depth := CheckBox.new()
	depth.text = "Depth reconstruction experiment"
	depth.tooltip_text = "Tessellated proxy displacement. This is not exact per-pixel geometry."
	depth.toggled.connect(func(on: bool):
		_depth_enabled = on
		if is_instance_valid(_renderer):
			_renderer.call("set_depth_enabled", on))
	add_child(depth)
	_slider("Camera pan X (metres)", -5.0, 5.0, 0.0, func(value: float):
		_pan.x = value
		if is_instance_valid(_renderer):
			_renderer.call("set_camera_pan", _pan))
	_slider("Worklight X (metres)", -15.0, 15.0, -5.0, func(value: float):
		_worklight.position.x = value)
	_slider("Normal response", 0.0, 2.0, 1.0, func(value: float):
		_normal_strength = value
		if is_instance_valid(_renderer):
			_renderer.call("set_normal_strength", value))
	_slider("Emission response", 0.0, 4.0, 1.0, func(value: float):
		_emission_strength = value
		if is_instance_valid(_renderer):
			_renderer.call("set_emission_strength", value))
	var layers_title := Label.new()
	layers_title.text = "Layer visibility / solo"
	add_child(layers_title)
	_layer_box = VBoxContainer.new()
	add_child(_layer_box)
	_report = TextEdit.new()
	_report.editable = false
	_report.custom_minimum_size = Vector2(300, 150)
	_report.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_report.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	add_child(_report)
	_file_dialog = FileDialog.new()
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_RESOURCES
	_file_dialog.filters = PackedStringArray(["*.json ; Environment manifest"])
	_file_dialog.file_selected.connect(func(path: String):
		_path.text = path
		_inspect())
	add_child(_file_dialog)

func _button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _slider(label: String, minimum: float, maximum: float, initial: float, callback: Callable) -> void:
	var text := Label.new()
	text.text = label
	add_child(text)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 0.001
	slider.value = initial
	slider.value_changed.connect(callback)
	add_child(slider)

func _browse() -> void:
	_file_dialog.popup_centered(Vector2i(800, 600))

func _inspect() -> void:
	_current_report = Importer.inspect_file(_path.text.strip_edges(), true)
	_report.text = JSON.stringify(_current_report, "\t")
	if not _current_report["ok"]:
		_status.text = "Rejected — %d actionable errors. Previous preview retained." % _current_report["errors"].size()
		return
	if not ResourceLoader.exists(RENDERER_PATH):
		_status.text = "Valid pack. Integrate the layered compositor to enable the 3D preview."
		return
	var script = load(RENDERER_PATH)
	if script == null:
		_status.text = "Valid pack, but compositor script could not load."
		return
	if not is_instance_valid(_renderer):
		_renderer = script.new()
		_stage.add_child(_renderer)
	var loaded: Dictionary = _renderer.call("load_manifest", _current_report["manifest"])
	if not loaded.get("ok", false):
		_status.text = "Compositor rejected pack. Inspect report."
		_report.text = JSON.stringify(loaded, "\t")
		return
	_renderer.call("configure_camera", _camera, 16.0 / 9.0)
	_renderer.call("set_camera_pan", _pan)
	_renderer.call("set_normal_strength", _normal_strength)
	_renderer.call("set_emission_strength", _emission_strength)
	_renderer.call("set_depth_enabled", _depth_enabled)
	set_map_view(_selected_view)
	for child in _layer_box.get_children():
		child.queue_free()
	for layer in _current_report["manifest"]["layers"]:
		var row := HBoxContainer.new()
		var show := CheckBox.new()
		var layer_id: String = layer["id"]
		show.text = "%s · %.2f m" % [layer_id, layer["depth_m"]]
		show.button_pressed = true
		show.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		show.toggled.connect(func(on: bool):
			if is_instance_valid(_renderer):
				_renderer.call("set_layer_visible", layer_id, on))
		row.add_child(show)
		_button(row, "Solo", func():
			if is_instance_valid(_renderer):
				_renderer.call("solo_layer", layer_id))
		_layer_box.add_child(row)
	_button(_layer_box, "Show all layers", func():
		if is_instance_valid(_renderer):
			_renderer.call("solo_layer", ""))
	var stats: Dictionary = _current_report["texture_stats"]
	_status.text = "Valid · %d layers · %.1f MiB estimated RGBA + mips\n%s" % [
		_current_report["manifest"]["layers"].size(), float(stats["estimated_rgba_mip_bytes"]) / 1048576.0,
		_current_report["manifest"].get("title", _current_report["manifest"]["environment_id"])]

func _clear_preview() -> void:
	if is_instance_valid(_renderer):
		_renderer.call("clear_environment")
	for child in _layer_box.get_children():
		child.queue_free()
	_status.text = "Preview resources retired. Selected map view retained."

func set_map_view(view: String) -> bool:
	if view not in MAP_VIEWS:
		return false
	if is_instance_valid(_renderer) and not bool(_renderer.call("set_debug_view", view)):
		return false
	_selected_view = view
	_maps.select(MAP_VIEWS.find(view))
	_display_policy.set_active(view != "lit")
	_update_inspection_note()
	return true

func _update_inspection_note() -> void:
	if not is_instance_valid(_inspection_note):
		return
	match _selected_view:
		"lit":
			_inspection_note.text = "Lit preview uses the ordinary Filmic look. Baked illumination remains in source colour."
		"albedo":
			_inspection_note.text = "Source colour composite · neutral display. Authored colour may already contain baked illumination."
		"emissive":
			_inspection_note.text = "Emission response composite · current multiplier; values above display white clip. This is not raw HDR radiometry."
		"depth":
			_inspection_note.text = "Depth composite · normalized codes use each layer's declared range, not one shared metric grayscale. No tone curve, exposure 1. Solo a layer for inspection."
		_:
			_inspection_note.text = "Composited map data · no tone curve, exposure 1. Layer coverage and texture filtering remain active. Solo a layer for inspection."

func get_preview_state() -> Dictionary:
	var state: Dictionary = _display_policy.get_state()
	state["view"] = _selected_view
	state["last_validation_ok"] = bool(_current_report.get("ok", false))
	state["renderer_available"] = is_instance_valid(_renderer)
	state["renderer"] = _renderer.call("get_statistics") if is_instance_valid(_renderer) else {}
	state["note"] = _inspection_note.text if is_instance_valid(_inspection_note) else ""
	return state
