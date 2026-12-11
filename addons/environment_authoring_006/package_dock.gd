@tool
extends VBoxContainer
## Package inspection and machinery metadata editing in native source coordinates.
const Document = preload("res://addons/environment_authoring_006/package_document.gd")
const Canvas = preload("res://addons/environment_authoring_006/inspection_canvas.gd")
var document = Document.new()
var _entries: Array[Dictionary] = []
var _packages: OptionButton
var _components: OptionButton
var _view: OptionButton
var _canvas: Control
var _json: TextEdit
var _status: Label
var _save_path: LineEdit
var _native: CheckButton
var _alpha: CheckButton
var _pivot_x: SpinBox
var _pivot_y: SpinBox
var _selection: Dictionary = {}
var _refreshing := false

func _ready() -> void:
	custom_minimum_size = Vector2(350, 650)
	var title := Label.new()
	title.text = "ENVIRONMENT PACKAGE ·006"
	title.add_theme_font_size_override("font_size", 17)
	add_child(title)
	var intro := Label.new()
	intro.text = "Inspect original pixels, alpha and registered components. Edit a rig pivot or its JSON, validate the entire package, then save metadata explicitly."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(intro)
	_packages = OptionButton.new()
	_packages.name = "EnvironmentPackage"
	add_child(_packages)
	for catalogue_path in ["res://content/environments_006/catalogue.json", "res://content/environments_006/studies/catalogue.json"]:
		var loaded: Dictionary = Document.read_json(catalogue_path)
		if not loaded.ok: continue
		for entry in loaded.document.get("environments", []):
			_entries.append(entry.duplicate(true))
			_packages.add_item(str(entry.title))
	_button(self, "Load selected package", func(): load_package(_packages.selected)).name = "LoadEnvironmentPackage"
	_status = Label.new()
	_status.name = "PackageStatus"
	_status.text = "Choose a location. Source images remain unchanged by metadata editing."
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_components = OptionButton.new()
	_components.name = "RegisteredComponent"
	_components.item_selected.connect(_select_component)
	add_child(_components)
	_view = OptionButton.new()
	_view.name = "PackageImageView"
	for name in ["Component", "Source plate", "Clean backing", "Near occluder", "Normal control", "Emissive control", "Roughness control"]: _view.add_item(name)
	_view.item_selected.connect(func(_index: int): _refresh_image())
	add_child(_view)
	var row := HBoxContainer.new()
	add_child(row)
	_native = CheckButton.new()
	_native.name = "NativePixelView"
	_native.text = "Native 1:1"
	_native.toggled.connect(func(_value: bool): _refresh_image())
	row.add_child(_native)
	_alpha = CheckButton.new()
	_alpha.name = "AlphaCoverageView"
	_alpha.text = "Alpha"
	_alpha.toggled.connect(func(_value: bool): _refresh_image())
	row.add_child(_alpha)
	var viewport := ScrollContainer.new()
	viewport.name = "PackageImageScroll"
	viewport.custom_minimum_size = Vector2(330, 300)
	viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(viewport)
	_canvas = Canvas.new()
	_canvas.name = "PackageInspectionCanvas"
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.pivot_requested.connect(_set_pivot)
	viewport.add_child(_canvas)
	var pivot_row := HBoxContainer.new()
	add_child(pivot_row)
	var label := Label.new()
	label.text = "Pivot px"
	pivot_row.add_child(label)
	_pivot_x = _spin(pivot_row, "PivotSourceX")
	_pivot_y = _spin(pivot_row, "PivotSourceY")
	_button(pivot_row, "Apply", func(): _set_pivot(Vector2(_pivot_x.value, _pivot_y.value))).name = "ApplyComponentPivot"
	var history := HBoxContainer.new()
	add_child(history)
	_button(history, "Undo", func():
		if document.undo(): _refresh()).name = "UndoPackageEdit"
	_button(history, "Redo", func():
		if document.redo(): _refresh()).name = "RedoPackageEdit"
	_json = TextEdit.new()
	_json.name = "MachineryPackageDocument"
	_json.custom_minimum_size = Vector2(330, 220)
	_json.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	add_child(_json)
	_button(self, "Validate + apply machinery JSON", apply_json).name = "ValidateMachineryPackage"
	_save_path = LineEdit.new()
	_save_path.name = "MachinerySavePath"
	_save_path.placeholder_text = "res://…/machinery.json"
	add_child(_save_path)
	_button(self, "Save machinery metadata", save_metadata).name = "SaveMachineryPackage"

func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _spin(parent: Node, node_name: String) -> SpinBox:
	var spin := SpinBox.new()
	spin.name = node_name
	spin.min_value = 0
	spin.max_value = 32768
	spin.step = 0.01
	spin.custom_minimum_size.x = 90
	parent.add_child(spin)
	return spin

func load_package(index: int) -> Dictionary:
	if index < 0 or index >= _entries.size(): return Document.rejected("Select an existing package.")
	if document.dirty:
		return _report(Document.rejected("Unsaved package edits remain. Save or undo them before loading another package."))
	var result: Dictionary = document.load_entry(_entries[index])
	if not result.ok: return _report(result)
	_packages.select(index)
	_selection.clear()
	_save_path.text = str(document.entry.machinery)
	_refresh()
	_status.text = "Loaded %s; native source pixels and metadata hashes verified." % document.environment.title
	return result

func _refresh() -> void:
	_refreshing = true
	_json.text = JSON.stringify(document.machinery, "\t", true, true)
	_components.clear()
	for machine in document.machinery.get("mechanisms", []):
		for component in machine.components:
			_components.add_item(str(machine.id) + " / " + str(component.id))
			_components.set_item_metadata(_components.item_count-1, {"machine":machine.id, "component":component.id})
	var index := 0
	for candidate in _components.item_count:
		if _components.get_item_metadata(candidate) == _selection: index = candidate
	if _components.item_count > 0:
		_components.select(index)
		_select_component(index)
	_refreshing = false

func _select_component(index: int) -> void:
	if index < 0 or index >= _components.item_count: return
	_selection = _components.get_item_metadata(index).duplicate()
	var component := _component()
	var pivot: Array = component.get("pivot_px", [0, 0])
	_pivot_x.value = pivot[0]
	_pivot_y.value = pivot[1]
	_refresh_image()

func _component() -> Dictionary:
	for machine in document.machinery.get("mechanisms", []):
		if machine.id != _selection.get("machine"): continue
		for component in machine.components:
			if component.id == _selection.get("component"): return component
	return {}

func _refresh_image() -> void:
	if not is_instance_valid(_canvas) or document.entry.is_empty(): return
	var component := _component()
	var path := str(component.get("albedo", ""))
	if _view.selected > 0:
		var names := ["", "source.png", "backing.png", "near_occluder.png", "normal_control.png", "emissive_control.png", "roughness_control.png"]
		path = str(document.entry.manifest).get_base_dir().path_join(names[_view.selected])
	var texture: Texture2D
	if FileAccess.file_exists(path):
		var picture := Image.new()
		if picture.load(ProjectSettings.globalize_path(path)) == OK: texture = ImageTexture.create_from_image(picture)
	_canvas.call("set_inspection", _native.button_pressed, _alpha.button_pressed)
	var pivot: Array = component.get("pivot_px", [0, 0])
	_canvas.call("set_texture", texture, Vector2(pivot[0], pivot[1]), _view.selected == 0 and component.has("pivot_px"))
	if texture == null: _status.text = "This package has no image for the selected channel; no auxiliary data is invented."

func _set_pivot(pixel: Vector2) -> void:
	if _selection.is_empty(): return
	var result: Dictionary = document.set_pivot(str(_selection.machine), str(_selection.component), pixel)
	if result.ok:
		_refresh()
		_status.text = "Unsaved pivot [%.2f, %.2f]. Moving-pose registration needs fresh qualification." % [pixel.x, pixel.y]
	else: _report(result)

func apply_json() -> Dictionary:
	var parser := JSON.new()
	if parser.parse(_json.text) != OK or not parser.data is Dictionary:
		return _report(Document.rejected("Invalid machinery JSON; the previous package is retained."))
	var result: Dictionary = document.apply_machinery(parser.data)
	if result.ok:
		_refresh()
		_status.text = "Valid unsaved machinery metadata. Source images remain unchanged."
	return _report(result) if not result.ok else result

func save_metadata() -> Dictionary:
	var applied := apply_json()
	if not applied.ok: return applied
	var result: Dictionary = document.save_machinery(_save_path.text)
	_status.text = "Saved metadata atomically: " + str(result.path) if result.ok else str(result.get("reason", "Rejected"))
	return result

func _report(result: Dictionary) -> Dictionary:
	_status.text = str(result.get("reason", result.get("errors", "Rejected")))
	return result

func get_package_state() -> Dictionary:
	return {"loaded":not document.entry.is_empty(), "environment_id":document.environment.get("environment_id", ""), "machinery":document.machinery.duplicate(true), "selection":_selection.duplicate(), "dirty":document.dirty, "native_scale":_native.button_pressed, "alpha":_alpha.button_pressed, "status":_status.text}
