@tool
extends VBoxContainer
## Source-registered point editing with explicit save and an optimistic file-version fence.
const Guard = preload("res://presentation/spatial_006/layout_guard.gd")
const Canvas = preload("res://addons/environment_authoring_006/route_canvas.gd")
var _document: Dictionary = {}
var _path: LineEdit
var _json: TextEdit
var _status: Label
var _canvas: Control
var _records: OptionButton
var _points: SpinBox
var _dialog: FileDialog
var _loaded_path: String = ""
var _loaded_hash: String = ""
var _texture: Texture2D
var _selection: Dictionary = {}
var _history: Array[Dictionary] = []
var _future: Array[Dictionary] = []
var _refreshing: bool = false

func _ready() -> void:
	custom_minimum_size = Vector2(340, 600)
	var title := Label.new()
	title.text = "ENTROPY SPATIAL WORKBENCH ·006"
	title.add_theme_font_size_override("font_size", 17)
	add_child(title)
	var intro := Label.new()
	intro.text = "Registered routes, independent proxies and interaction anchors. Image-plane estimates remain labelled."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(intro)
	_path = LineEdit.new()
	_path.name = "SpatialPath"
	_path.text = "res://content/spatial_006/low_bell_bunks.json"
	add_child(_path)
	var controls := HBoxContainer.new()
	add_child(controls)
	_button(controls, "Browse", func(): _dialog.popup_centered(Vector2i(900, 600)))
	_button(controls, "Load", func(): load_path(_path.text)).name = "LoadSpatialLayout"
	_button(controls, "Save", func(): save_to_path(_path.text)).name = "SaveSpatialLayout"
	_status = Label.new()
	_status.name = "SpatialStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = "Choose a spatial sidecar; the original compositor needs no edits."
	add_child(_status)
	_canvas = Canvas.new()
	_canvas.name = "RegisteredSourceCanvas"
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size = Vector2(320, 240)
	_canvas.drag_started.connect(_push_history)
	_canvas.point_edited.connect(_edit_point)
	add_child(_canvas)
	_records = OptionButton.new()
	_records.name = "SpatialRecord"
	_records.item_selected.connect(_select_index)
	add_child(_records)
	var point_row := HBoxContainer.new()
	add_child(point_row)
	var point_text := Label.new()
	point_text.text = "Point index"
	point_row.add_child(point_text)
	_points = SpinBox.new()
	_points.min_value = 0
	_points.max_value = 511
	_points.step = 1
	_points.value_changed.connect(func(value: float):
		if not _selection.is_empty(): _canvas.call("set_selection", _selection.section, _selection.id, int(value)))
	point_row.add_child(_points)
	_button(point_row, "Undo", undo_edit)
	_button(point_row, "Redo", redo_edit)
	var add_row := HBoxContainer.new()
	add_child(add_row)
	_button(add_row, "+ Anchor", func(): add_record("anchors"))
	_button(add_row, "+ Surface", func(): add_record("surfaces"))
	_button(add_row, "+ Ladder", func(): add_record("ladders"))
	_button(add_row, "Delete", delete_selection)
	var hint := Label.new()
	hint.text = "Select a record and point, then click or drag in the source image. JSON exposes doors, reach, lights, FX, volumes, navigation and calibration. Validate before saving."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)
	_json = TextEdit.new()
	_json.name = "SpatialDocument"
	_json.custom_minimum_size = Vector2(320, 200)
	_json.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_json.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	add_child(_json)
	_button(self, "Validate + apply JSON", apply_json).name = "ValidateSpatialJson"
	_dialog = FileDialog.new()
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.access = FileDialog.ACCESS_RESOURCES
	_dialog.filters = PackedStringArray(["*.json ; Spatial layout"])
	_dialog.file_selected.connect(func(path: String):
		_path.text = path
		load_path(path))
	add_child(_dialog)

func _button(parent: Node, title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func load_path(path: String) -> Dictionary:
	var receipt := Guard.read(path)
	if not receipt.ok:
		_status.text = "Rejected; previous layout retained. " + str(receipt.errors)
		return receipt
	_document = receipt.layout
	_loaded_path = path
	_loaded_hash = FileAccess.get_sha256(path)
	_path.text = path
	_history.clear()
	_future.clear()
	_texture = _load_source_texture()
	_refresh()
	_status.text = "Loaded %s. Source-pixel registration; %s." % [_document.environment_id, _document.calibration.truth]
	return {"ok": true, "errors": [], "warnings": receipt.warnings}

func set_working_document(value: Dictionary) -> Dictionary:
	var checked := Guard.inspect(value)
	if not checked.ok:
		return checked
	_push_history()
	_document = checked.layout
	_texture = _load_source_texture()
	_refresh()
	return {"ok": true, "errors": [], "warnings": checked.warnings}

func apply_json() -> Dictionary:
	var parser := JSON.new()
	if parser.parse(_json.text) != OK or not parser.data is Dictionary:
		_status.text = "JSON rejected; the valid preview is retained."
		return {"ok": false, "errors": [parser.get_error_message()]}
	var result := set_working_document(parser.data)
	_status.text = "Valid document applied. Save explicitly to write it." if result.ok else "Rejected; previous layout retained. " + str(result.errors)
	return result

func save_to_path(path: String) -> Dictionary:
	if not Guard.safe_path(path):
		return _save_rejection("Use a project-relative JSON path without traversal.")
	var parsed := JSON.new()
	if parsed.parse(_json.text) != OK or not parsed.data is Dictionary:
		return _save_rejection("Pending JSON edits are invalid; nothing saved.")
	var checked := Guard.inspect(parsed.data)
	if not checked.ok:
		return _save_rejection("Pending JSON validation failed: " + str(checked.errors))
	if FileAccess.file_exists(path):
		if path != _loaded_path or FileAccess.get_sha256(path) != _loaded_hash:
			return _save_rejection("File changed externally or has not been loaded. Reload before replacing it.")
	# Write sibling temporary file, then atomically rename within the same project directory.
	var temporary := path + ".spatial006.tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return _save_rejection("Cannot write the selected directory.")
	file.store_string(JSON.stringify(checked.layout, "\t", true, true) + "\n")
	file.close()
	var result := DirAccess.rename_absolute(temporary, path)
	if result != OK:
		DirAccess.remove_absolute(temporary)
		return _save_rejection("Atomic save failed; original file retained.")
	_document = checked.layout
	_loaded_path = path
	_loaded_hash = FileAccess.get_sha256(path)
	_path.text = path
	_refresh()
	_status.text = "Saved %s. Calibration and authority labels retained." % path.get_file()
	return {"ok": true, "path": path, "sha256": _loaded_hash}

func _save_rejection(reason: String) -> Dictionary:
	_status.text = reason
	return {"ok": false, "errors": [reason]}

func _load_source_texture() -> Texture2D:
	var image_path := str(_document.get("preview_image", ""))
	if not image_path.begins_with("res://") or ".." in image_path or "\\" in image_path or "%" in image_path:
		return null
	if not FileAccess.file_exists(image_path):
		return null
	var picture := Image.new()
	if picture.load(ProjectSettings.globalize_path(image_path)) != OK:
		return null
	if picture.get_width() != int(_document.image_size_px[0]) or picture.get_height() != int(_document.image_size_px[1]):
		return null
	return ImageTexture.create_from_image(picture)

func _refresh() -> void:
	if not is_instance_valid(_json):
		return
	_refreshing = true
	_json.text = JSON.stringify(_document, "\t", true, true)
	_canvas.call("set_document", _document, _texture)
	_records.clear()
	for section in ["surfaces", "obstacles", "ladders", "anchors", "volumes", "fx_regions"]:
		for record in _document.get(section, []):
			_records.add_item("%s / %s" % [section, record.id])
			_records.set_item_metadata(_records.item_count - 1, {"section":section,"id":record.id})
	if not _selection.is_empty():
		select_record(_selection.section, _selection.id)
	elif _records.item_count > 0:
		_select_index(0)
	_refreshing = false

func select_record(section: String, id: String) -> bool:
	for index in _records.item_count:
		var metadata: Dictionary = _records.get_item_metadata(index)
		if metadata.section == section and metadata.id == id:
			_records.select(index)
			_select_index(index)
			return true
	return false

func _select_index(index: int) -> void:
	if index < 0 or index >= _records.item_count:
		return
	_selection = _records.get_item_metadata(index).duplicate()
	var record := _selected_record()
	var count: int = Canvas.record_points(_selection.section, record).size()
	_points.max_value = maxi(count - 1, 0)
	_points.value = minf(_points.value, _points.max_value)
	_canvas.call("set_selection", _selection.section, _selection.id, int(_points.value))

func _selected_record() -> Dictionary:
	for record in _document.get(_selection.get("section", ""), []):
		if record.id == _selection.get("id"): return record
	return {}

func move_selected_point(point: Vector2, index: int = 0) -> bool:
	if _selection.is_empty(): return false
	_push_history()
	return _edit_point(_selection.section, _selection.id, index, point)

func _edit_point(section: String, id: String, index: int, point: Vector2) -> bool:
	if not is_finite(point.x) or not is_finite(point.y): return false
	for record in _document.get(section, []):
		if record.id != id: continue
		var value := [snappedf(point.x, 0.01), snappedf(point.y, 0.01)]
		if section in ["surfaces", "obstacles"]:
			if index < 0 or index >= record.points_px.size(): return false
			record.points_px[index] = value
		elif section in ["anchors", "fx_regions"]: record.position_px = value
		elif section == "ladders": record["bottom_px" if index == 0 else "top_px"] = value
		elif section == "volumes":
			if index == 0:
				record.rect_px[0] = value[0]
				record.rect_px[1] = value[1]
			else:
				record.rect_px[2] = maxf(1.0, value[0] - float(record.rect_px[0]))
				record.rect_px[3] = maxf(1.0, value[1] - float(record.rect_px[1]))
		_canvas.call("set_document", _document, _texture)
		_json.text = JSON.stringify(_document, "\t", true, true)
		_status.text = "Unsaved source-pixel edit: %s [%0.2f, %0.2f]." % [id, point.x, point.y]
		return true
	return false

func add_record(section: String) -> void:
	if _document.is_empty(): return
	_push_history()
	var id := "authored_%s_%d" % [section, Time.get_ticks_msec()]
	var centre := Vector2(_document.image_size_px[0], _document.image_size_px[1]) * 0.5
	var record := {"id":id}
	match section:
		"anchors": record.merge({"kind":"inspection","position_px":[centre.x,centre.y],"reach_m":1.2,"z_m":-0.45})
		"surfaces": record.merge({"points_px":[[centre.x-60,centre.y],[centre.x+60,centre.y]],"thickness_m":0.08,"z_m":-0.45,"truth":"manually_authored_proxy"})
		"ladders": record.merge({"bottom_px":[centre.x,centre.y+80],"top_px":[centre.x,centre.y-80],"reach_m":0.32,"z_m":-0.45})
		_: return
	if not _document.has(section): _document[section] = []
	_document[section].append(record)
	_selection = {"section":section,"id":id}
	_refresh()

func delete_selection() -> void:
	if _selection.is_empty(): return
	_push_history()
	var retained: Array = []
	for record in _document.get(_selection.section, []):
		if record.id != _selection.id: retained.append(record)
	_document[_selection.section] = retained
	_selection.clear()
	_refresh()
	_status.text = "Deleted record. Validate to catch navigation references before saving."

func _push_history() -> void:
	if _document.is_empty(): return
	_history.append(_document.duplicate(true))
	if _history.size() > 64: _history.pop_front()
	_future.clear()

func undo_edit() -> void:
	if _history.is_empty(): return
	_future.append(_document.duplicate(true))
	_document = _history.pop_back()
	_refresh()

func redo_edit() -> void:
	if _future.is_empty(): return
	_history.append(_document.duplicate(true))
	_document = _future.pop_back()
	_refresh()

func get_dock_state() -> Dictionary:
	return {"loaded_path":_loaded_path,"loaded_sha256":_loaded_hash,"document":_document.duplicate(true),"selection":_selection.duplicate(),"source_image_available":_texture!=null,"undo_count":_history.size(),"status":_status.text}
