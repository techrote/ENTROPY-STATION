@tool
extends Control
## Single source-image view with editable registered geometry; no per-layer viewport.
signal drag_started
signal point_edited(section: String, record_id: String, point_index: int, source_pixel: Vector2)
var document: Dictionary = {}
var background: Texture2D
var selected_section: String = ""
var selected_id: String = ""
var selected_point: int = 0
var _dragging: bool = false

func _ready() -> void:
	custom_minimum_size = Vector2(320, 225)
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(queue_redraw)

func set_document(value: Dictionary, texture: Texture2D = null) -> void:
	document = value.duplicate(true)
	background = texture
	queue_redraw()

func set_selection(section: String, id: String, point_index: int = 0) -> void:
	selected_section = section
	selected_id = id
	selected_point = point_index
	queue_redraw()

func image_rect() -> Rect2:
	var pixels := Vector2(1536, 1024)
	if document.has("image_size_px"):
		pixels = Vector2(document.image_size_px[0], document.image_size_px[1])
	var scale_factor := minf(size.x / maxf(pixels.x, 1.0), size.y / maxf(pixels.y, 1.0))
	var visible := pixels * scale_factor
	return Rect2((size - visible) * 0.5, visible)

func source_to_control(value: Vector2) -> Vector2:
	var rect := image_rect()
	var pixels := Vector2(document.image_size_px[0], document.image_size_px[1])
	return rect.position + value * rect.size / pixels

func control_to_source(value: Vector2) -> Vector2:
	var rect := image_rect()
	var pixels := Vector2(document.image_size_px[0], document.image_size_px[1])
	return (value - rect.position) * pixels / rect.size

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#12191e"))
	if document.is_empty():
		return
	var rect := image_rect()
	if background != null:
		draw_texture_rect(background, rect, false)
	else:
		draw_rect(rect, Color("#263039"))
	for section in ["surfaces", "obstacles", "ladders", "anchors", "volumes", "fx_regions"]:
		for record in document.get(section, []):
			var chosen: bool = section == selected_section and record.id == selected_id
			var colour := Color(0.19, 0.96, 0.68) if section == "surfaces" else Color(1.0, 0.49, 0.28)
			if section in ["anchors", "fx_regions"]: colour = Color(1.0, 0.85, 0.36)
			if section == "volumes": colour = Color(0.85, 0.48, 1.0)
			if section == "ladders": colour = Color(0.36, 0.74, 1.0)
			if not record.get("fixture_collision", true): colour = Color(0.65, 0.72, 0.76)
			if chosen: colour = Color(0.20, 0.96, 1.0)
			var points := record_points(section, record)
			var local := PackedVector2Array()
			for point in points: local.append(source_to_control(point))
			if local.size() > 1:
				draw_polyline(local, colour, 2.5 if chosen else 1.25, true)
			for index in local.size():
				draw_circle(local[index], 5.5 if chosen and index == selected_point else 3.0, colour)
			if not local.is_empty():
				draw_string(ThemeDB.fallback_font, local[0] + Vector2(6, -5), str(record.id), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, colour)
	draw_rect(rect, Color(0.75, 0.85, 0.9, 0.6), false, 1.0)

func _gui_input(event: InputEvent) -> void:
	if document.is_empty() or selected_id.is_empty():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and image_rect().has_point(event.position):
			_dragging = true
			drag_started.emit()
			_emit_edit(event.position)
			accept_event()
		elif not event.pressed:
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		_emit_edit(event.position)
		accept_event()

func _emit_edit(at: Vector2) -> void:
	var pixel := control_to_source(at)
	pixel.x = clampf(pixel.x, 0.0, float(document.image_size_px[0]))
	pixel.y = clampf(pixel.y, 0.0, float(document.image_size_px[1]))
	point_edited.emit(selected_section, selected_id, selected_point, pixel)

static func record_points(section: String, record: Dictionary) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if section in ["surfaces", "obstacles"]:
		for point in record.get("points_px", []): result.append(Vector2(point[0], point[1]))
	elif section in ["anchors", "fx_regions"]:
		result.append(Vector2(record.position_px[0], record.position_px[1]))
	elif section == "ladders":
		result.append(Vector2(record.bottom_px[0], record.bottom_px[1]))
		result.append(Vector2(record.top_px[0], record.top_px[1]))
	elif section == "volumes":
		var rect: Array = record.rect_px
		result.append(Vector2(rect[0], rect[1]))
		result.append(Vector2(rect[0]+rect[2], rect[1]+rect[3]))
	return result
