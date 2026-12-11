extends Node2D
## Registered visual world. Static collision is built explicitly once by the app.
## All machine transforms are observations of application-owned physical bodies.

const LAYOUT_PATH := "res://world/districts/mooring_loom/geometry.json"
const CAMERA_SCRIPT := preload("res://presentation/reclamation/reclamation_camera.gd")
const ATMOSPHERE_SHADER := preload("res://presentation/reclamation/shaders/atmosphere.gdshader")
const RELIGHT_SHADER := preload("res://presentation/reclamation/shaders/layer_relight.gdshader")
const SPINDLE_SCRIPT := preload("res://presentation/reclamation/gravity_spindle.gd")
const ART_ROOT := "res://art_source/reclamation/mooring_loom/"

var _layout: Dictionary = {}
var _machines: Dictionary = {}
var _machine_visuals: Dictionary = {}
var _environment: Dictionary = {"pressure_pa": 12000.0, "power_fraction": 0.15, "gravity_mps2": 0.0, "salvage_collected": false, "light_level": 1.0}
var _collision_bodies: Array = []
var _collision_built := false
var _background: Node2D
var _foreground: Node2D
var _camera: Camera2D
var _last_camera_position := Vector2.ZERO
var _visual_time := 0.0
var _quality := "high"
var _textures: Dictionary = {}
var _relight_materials: Array[ShaderMaterial] = []
var _gallery_layer: Sprite2D
var _far_layer: Sprite2D
var _spindle: Node2D

func _init() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	if parsed is Dictionary:
		_layout = parsed

func _ready() -> void:
	name = "MooringLoom"
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_build_presentation()
	queue_redraw()

func get_layout() -> Dictionary:
	return _layout.duplicate(true)

func build_collision(parent: Node2D) -> Dictionary:
	if _collision_built:
		return {"bodies": _collision_bodies, "already_built": true}
	_collision_built = true
	for entry in _layout.get("static_rects", []):
		var values: Array = entry.rect
		var body := StaticBody2D.new()
		body.name = "World_" + String(entry.id)
		body.collision_layer = 1
		body.collision_mask = 2
		body.position = Vector2(float(values[0]) + float(values[2]) * 0.5, float(values[1]) + float(values[3]) * 0.5)
		var collider := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(float(values[2]), float(values[3]))
		collider.shape = shape
		body.add_child(collider)
		body.set_meta("district_geometry_id", entry.id)
		parent.add_child(body)
		_collision_bodies.append(body)
	for entry in _layout.get("static_polygons", []):
		var body := StaticBody2D.new()
		body.name = "World_" + String(entry.id)
		body.collision_layer = 1
		body.collision_mask = 2
		var collider := CollisionPolygon2D.new()
		var points := PackedVector2Array()
		for point in entry.points:
			points.append(Vector2(float(point[0]), float(point[1])))
		collider.polygon = points
		body.add_child(collider)
		body.set_meta("district_geometry_id", entry.id)
		parent.add_child(body)
		_collision_bodies.append(body)
	return {"bodies": _collision_bodies, "already_built": false}

func bind_machine(id: String, body: Node2D) -> void:
	_machines[id] = body

func apply_environment_state(state: Dictionary) -> void:
	for key in state:
		_environment[key] = state[key]
	for item in _relight_materials:
		item.set_shader_parameter("power_fraction",clampf(float(_environment.get("power_fraction",0.15)),0.0,1.0))
	if is_instance_valid(_spindle):
		_spindle.call("apply_observation",float(_environment.get("power_fraction",0.15)),float(_environment.get("gravity_mps2",0.0)))
	queue_redraw()

func set_camera(camera: Camera2D) -> void:
	_camera = camera

func set_quality(value: String) -> void:
	_quality = value
	if is_instance_valid(_spindle):
		_spindle.call("set_quality",value)
	queue_redraw()

func _build_presentation() -> void:
	for file_name in ["far_orbit", "gallery_backing", "platform_trim", "berth_rib"]:
		var path: String = ART_ROOT + String(file_name) + ".png"
		if ResourceLoader.exists(path):
			_textures[file_name] = load(path)
	_background = Node2D.new()
	_background.name = "DistantDepth"
	_background.z_index = -100
	add_child(_background)
	var sky := Polygon2D.new()
	sky.polygon = PackedVector2Array([Vector2(-2048,-1024),Vector2(8192,-1024),Vector2(8192,4096),Vector2(-2048,4096)])
	sky.uv = PackedVector2Array([Vector2.ZERO,Vector2(1,0),Vector2.ONE,Vector2(0,1)])
	var shader_material := ShaderMaterial.new()
	shader_material.shader = ATMOSPHERE_SHADER
	sky.material = shader_material
	_background.add_child(sky)
	if _textures.has("far_orbit"):
		# Child z is relative to _background (-100). The plate must be ABOVE its
		# opaque sky, not -99 again (which would put it at -199 and hide it).
		_far_layer = _picture(_textures.far_orbit,Rect2(-128,256,6400,6400.0/3.0),_background,1,false)
	if _textures.has("gallery_backing"):
		_gallery_layer = _picture(_textures.gallery_backing,Rect2(3744,1088,2336,704),self,-8,true)
	if _textures.has("berth_rib"):
		_picture(_textures.berth_rib,Rect2(2152,-96,1552,2656),self,-12,true)
	if _textures.has("platform_trim"):
		for entry in _layout.get("static_rects", []):
			if String(entry.surface) not in ["landing","floor"]:
				continue
			var values: Array = entry.rect
			var width := float(values[2])
			var detail_height := minf(width / 3.0,320.0)
			var trim := _picture(_textures.platform_trim,Rect2(float(values[0]),float(values[1])-detail_height*0.193,width,detail_height),self,-4,true)
			trim.name = String(entry.id) + "_registered_trim"
	_foreground = Node2D.new()
	_foreground.name = "ForegroundOcclusion"
	_foreground.z_index = 18
	add_child(_foreground)
	for item in _layout.get("machines", []):
		var marker := Node2D.new()
		marker.name = String(item.id) + "_presentation"
		var at: Array = item.closed_position
		marker.position = Vector2(float(at[0]), float(at[1]))
		marker.z_index = 5
		add_child(marker)
		_machine_visuals[item.id] = marker
	_spindle = SPINDLE_SCRIPT.new()
	_spindle.position = Vector2(5664,1608)
	_spindle.z_index = -3
	add_child(_spindle)

func _picture(texture: Texture2D, rect: Rect2, parent: Node, depth: int, relight: bool) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.position = rect.get_center()
	sprite.scale = rect.size / texture.get_size()
	sprite.z_index = depth
	if relight:
		var effect := ShaderMaterial.new()
		effect.shader = RELIGHT_SHADER
		effect.set_shader_parameter("power_fraction",float(_environment.power_fraction))
		sprite.material = effect
		_relight_materials.append(effect)
	parent.add_child(sprite)
	return sprite

func _process(delta: float) -> void:
	_visual_time += delta
	for id in _machines:
		var body: Node2D = _machines[id]
		if is_instance_valid(body) and _machine_visuals.has(id):
			_machine_visuals[id].global_transform = body.global_transform
	if is_instance_valid(_camera):
		# Continuous floating-point parallax. Never quantise to source texture pixels.
		_background.position = (_camera.global_position - Vector2(3072,1280)) * 0.09
		_last_camera_position = _camera.global_position
		for material in _relight_materials:
			material.set_shader_parameter("actor_light_position",_camera.global_position)
	queue_redraw()

func _draw() -> void:
	if _layout.is_empty():
		return
	_draw_architectural_backing()
	for entry in _layout.get("static_rects", []):
		if String(entry.surface) == "boundary":
			continue
		var rect: Array = entry.rect
		_draw_surface(Rect2(float(rect[0]), float(rect[1]), float(rect[2]), float(rect[3])), String(entry.surface))
	for entry in _layout.get("static_polygons", []):
		var points := PackedVector2Array()
		for p in entry.points:
			points.append(Vector2(float(p[0]), float(p[1])))
		if _textures.has("gallery_backing"):
			var bounds := Rect2(points[0],Vector2.ZERO)
			for p in points:
				bounds = bounds.expand(p)
			var uv := PackedVector2Array()
			for p in points:
				uv.append((p-bounds.position)/Vector2(maxf(bounds.size.x,1.0),maxf(bounds.size.y,1.0)))
			draw_polygon(points,PackedColorArray([Color(0.58,0.60,0.61,1.0)]),uv,_textures.gallery_backing)
		else:
			draw_colored_polygon(points, Color("333333"))
		draw_polyline(points, Color("71675a"), 3.0, true)
	_draw_machine_observations()
	_draw_anchors()

func _draw_architectural_backing() -> void:
	# Structural backing remains behind actors; playable edges are drawn separately.
	if not _textures.has("gallery_backing"):
		draw_rect(Rect2(3744,1088,2336,704), Color("121d23"))
	for x in [3584.0, 6016.0]:
		draw_line(Vector2(x,640), Vector2(x,2304), Color(0.13,0.16,0.17,0.75), 24.0, true)
		draw_line(Vector2(x+12,640), Vector2(x+12,2304), Color(0.28,0.25,0.2,0.65), 5.0, true)
	# Lift rails are backing, not extra collision or fictitious passage.
	for x in [5254.0,5498.0]:
		draw_line(Vector2(x,1136), Vector2(x,1904), Color("4f5b5b"), 8.0, true)
		draw_line(Vector2(x-3,1136), Vector2(x-3,1904), Color("b39c72"), 2.0, true)
	for x in range(2500, 6030, 384):
		var intensity := float(_environment.get("power_fraction",0.15))
		var lamp_colour := Color(1.0,0.55,0.23,0.24+intensity*0.7)
		draw_circle(Vector2(x,1510), 22.0, Color(lamp_colour,0.025), false, 15.0, true)
		draw_rect(Rect2(x-10,1504,20,8),lamp_colour)

func _draw_surface(rect: Rect2, kind: String) -> void:
	var base := Color("53504a") if kind in ["landing","floor","duct"] else Color("454344")
	draw_rect(rect, base)
	if kind == "wall" and _textures.has("gallery_backing"):
		# Square native material patches preserve texel aspect on tall wall faces;
		# squeezing a 2172px horizontal trim into an80px column made streaks.
		var y := rect.position.y
		while y < rect.end.y:
			var height := minf(128.0,rect.end.y-y)
			var width := minf(rect.size.x,128.0)
			draw_texture_rect_region(_textures.gallery_backing,Rect2(rect.position.x,y,width,height),Rect2(1120,256,width*2.0,height*2.0),Color(0.72,0.72,0.72,1.0))
			y += height
	elif _textures.has("platform_trim"):
		draw_texture_rect_region(_textures.platform_trim,rect,Rect2(0,140,2172,72),Color(0.8,0.8,0.8,1.0))
	draw_rect(rect, Color("1d252b"), false, 3.0)
	draw_line(rect.position, rect.position+Vector2(rect.size.x,0), Color("a59c82"), 3.0, true)
	var count := maxi(1, int(rect.size.x / 96.0))
	for index in range(count):
		var x := rect.position.x + index * rect.size.x / count
		draw_line(Vector2(x,rect.position.y+6),Vector2(x,rect.end.y-6),Color("272b2b"),2.0,true)
		draw_circle(Vector2(x+12,rect.position.y+12),2.5,Color("b4a582"),true,-1.0,true)
		if rect.size.y > 40.0:
			draw_circle(Vector2(x+12,rect.end.y-12),2.5,Color("b4a582"),true,-1.0,true)
	if kind in ["landing","floor"]:
		draw_rect(Rect2(rect.position+Vector2(0,7),Vector2(rect.size.x,4)),Color("70664d"))

func _draw_machine_observations() -> void:
	for spec in _layout.get("machines", []):
		var pose: Vector2 = _machine_visuals[spec.id].position if _machine_visuals.has(spec.id) else Vector2(float(spec.closed_position[0]),float(spec.closed_position[1]))
		var size := Vector2(float(spec.size[0]),float(spec.size[1]))
		var rect := Rect2(pose-size/2.0,size)
		draw_rect(rect,Color("66594b"))
		draw_rect(rect,Color("b39a70"),false,2.0)
		if String(spec.id) != "salvage_lift":
			for y in range(int(rect.position.y)+8,int(rect.end.y),18):
				draw_line(Vector2(rect.position.x+4,y),Vector2(rect.end.x-4,y-6),Color("b79255"),3.0,true)
		else:
			draw_line(rect.position,rect.position+Vector2(size.x,0),Color("c6b891"),3.0,true)
			var button := pose+Vector2(0,-76)
			draw_line(pose-Vector2(0,12),button+Vector2(0,15),Color("665e4d"),4.0,true)
			draw_rect(Rect2(button-Vector2(12,15),Vector2(24,30)),Color("263e40"))
			draw_rect(Rect2(button-Vector2(7,10),Vector2(14,12)),Color("7bddd2"))

func _draw_anchors() -> void:
	for id in ["gate_control","service_control","gate_control_inside","service_control_inside","power","gravity","charge"]:
		var a: Array = _layout.anchors[id]
		var pos := Vector2(float(a[0]),float(a[1]))
		var colour := Color("58bdc0") if id in ["charge","service_control"] else Color("e3af68")
		draw_rect(Rect2(pos-Vector2(13,20),Vector2(26,40)),Color("253338"))
		draw_rect(Rect2(pos-Vector2(9,15),Vector2(18,15)),Color(colour,0.65))
		draw_circle(pos+Vector2(0,10),3.0,colour,true,-1.0,true)
	if not bool(_environment.get("salvage_collected",false)):
		var a: Array = _layout.anchors.salvage
		var pos := Vector2(float(a[0]),float(a[1]))
		draw_rect(Rect2(pos-Vector2(22,20),Vector2(44,38)),Color("696653"))
		draw_rect(Rect2(pos-Vector2(22,20),Vector2(44,38)),Color("d5b67c"),false,2.0)
		draw_line(pos+Vector2(-16,-12),pos+Vector2(16,11),Color("343e40"),5.0,true)
	# Berth lights remain fixed to the actual pad surface, not camera coordinates.
	for x in [2420.0,2600.0,2780.0,2960.0,3140.0,3320.0]:
		var at := Vector2(x,1784)
		draw_rect(Rect2(at-Vector2(7,4),Vector2(14,8)),Color("eac47e"))
		draw_line(at-Vector2(0,2),at-Vector2(0,32),Color(0.9,0.66,0.32,0.17),3.0,true)
