@tool
extends Control
## Direct native-pixel source inspection; no resampling or rewritten image artifacts.
signal pivot_requested(source_pixel: Vector2)
var texture: Texture2D
var source_size := Vector2.ONE
var pivot := Vector2.ZERO
var show_pivot := false
var native_scale := false
var alpha_view := false
var _material: ShaderMaterial
var _image: TextureRect
var _dragging := false
var _overlay: Control

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_image = TextureRect.new()
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(_image)
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; uniform bool coverage = false; void fragment(){ vec4 c=texture(TEXTURE, UV); if(coverage){COLOR=vec4(vec3(c.a),1.0);}else{COLOR=c;} }"
	_material = ShaderMaterial.new()
	_material.shader = shader
	_image.material = _material
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_pivot)
	add_child(_overlay)
	resized.connect(_layout_image)
	_layout_image()

func set_texture(value: Texture2D, pivot_px: Vector2 = Vector2.ZERO, editable_pivot: bool = false) -> void:
	texture = value
	source_size = texture.get_size() if texture != null else Vector2.ONE
	pivot = pivot_px
	show_pivot = editable_pivot
	_layout_image()

func set_inspection(native: bool, alpha: bool) -> void:
	native_scale = native
	alpha_view = alpha
	_layout_image()

func image_rect() -> Rect2:
	var factor := 1.0 if native_scale else minf(size.x / maxf(1,source_size.x), size.y / maxf(1,source_size.y))
	var extent := source_size * factor
	return Rect2((size-extent)*0.5, extent)

func source_to_control(value: Vector2) -> Vector2:
	var rect := image_rect()
	return rect.position + value * rect.size / source_size

func _layout_image() -> void:
	custom_minimum_size = source_size if native_scale else Vector2(360,300)
	if is_instance_valid(_image):
		var rect := image_rect()
		_image.position = rect.position
		_image.size = rect.size
		_image.texture = texture
		_material.set_shader_parameter("coverage",alpha_view)
	queue_redraw()
	if is_instance_valid(_overlay): _overlay.queue_redraw()

func _draw() -> void:
	var tile := 20.0
	for row in ceili(size.y/tile):
		for column in ceili(size.x/tile):
			var tone := 0.22 if (row+column)%2 else 0.12
			draw_rect(Rect2(Vector2(column,row)*tile,Vector2.ONE*tile),Color(tone,tone,tone))

func _draw_pivot() -> void:
	if not show_pivot: return
	var at := source_to_control(pivot)
	_overlay.draw_circle(at, 7.0, Color(0.02, 0.04, 0.05, 0.9))
	_overlay.draw_line(at-Vector2(14,0), at+Vector2(14,0), Color(1.0,0.78,0.2), 2.0)
	_overlay.draw_line(at-Vector2(0,14), at+Vector2(0,14), Color(1.0,0.78,0.2), 2.0)

func _gui_input(event: InputEvent) -> void:
	if not show_pivot or texture == null: return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed and image_rect().has_point(event.position)
		if _dragging: _request(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_request(event.position)
		accept_event()

func _request(point: Vector2) -> void:
	var rect := image_rect()
	var value := (point-rect.position)*source_size/rect.size
	value = value.clamp(Vector2.ZERO,source_size)
	pivot_requested.emit(value)
