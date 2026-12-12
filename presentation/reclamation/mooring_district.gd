extends Node2D
## Registered visual world. Static collision is built explicitly once by the app.
## All machine transforms are observations of application-owned physical bodies.

const LAYOUT_PATH := "res://world/districts/mooring_loom/geometry.json"
const CAMERA_SCRIPT := preload("res://presentation/reclamation/reclamation_camera.gd")
const ATMOSPHERE_SHADER := preload("res://presentation/reclamation/shaders/atmosphere.gdshader")
const RELIGHT_SHADER := preload("res://presentation/reclamation/shaders/layer_relight.gdshader")
const SPINDLE_SCRIPT := preload("res://presentation/reclamation/gravity_spindle.gd")
const CHANNELS := preload("res://presentation/reclamation/material_channels.gd")
const FX_SCRIPT := preload("res://presentation/reclamation/spatial_fx.gd")
const ART_ROOT := "res://art_source/reclamation/mooring_loom/"
const CONTROL_IDS := ["gate_control","service_control","gate_control_inside","service_control_inside","power","gravity","charge","lift_lower","lift_upper"]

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
var _occluders: Array[Sprite2D] = []
var _fx: Node2D
var _fx_credit: Dictionary = {}
var _last_restoration_serial := -1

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
		_spindle.call("apply_observation",float(_environment.get("gravity_power_fraction",_environment.get("power_fraction",0.15))),float(_environment.get("gravity_mps2",0.0)))
	var serial := int(_environment.get("restoration_serial",0))
	if _last_restoration_serial>=0 and serial>_last_restoration_serial and is_instance_valid(_fx):
		_fx.emit_particles("spark",Vector2(4352,1720),Vector2.UP,1.0,int(24.0*_fx.emission_scale()))
	_last_restoration_serial=maxi(_last_restoration_serial,serial)
	queue_redraw()

func reset_transients(restoration_serial: int=-1) -> void:
	# Called only after the app has accepted a coherent world restore. This
	# resets presentation, not the saved transaction or environmental authority.
	_fx_credit.clear()
	_last_restoration_serial=restoration_serial
	if is_instance_valid(_fx):_fx.clear_ephemeral()

func set_camera(camera: Camera2D) -> void:
	_camera = camera

func set_quality(value: String) -> void:
	_quality = value
	for effect in _relight_materials:
		effect.set_shader_parameter("relief_enabled",value != "low")
	if is_instance_valid(_spindle):
		_spindle.call("set_quality",value)
	if is_instance_valid(_fx):_fx.set_quality(value)
	queue_redraw()

func _build_presentation() -> void:
	for file_name in ["far_orbit", "gallery_backing", "platform_trim", "berth_rib", "pressure_leaf", "console"]:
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
	_foreground = Node2D.new()
	_foreground.name = "ForegroundOcclusion"
	_foreground.z_index = 18
	add_child(_foreground)
	if _textures.has("platform_trim"):
		for entry in _layout.get("static_rects", []):
			if String(entry.surface) not in ["landing","floor"]:
				continue
			var values: Array = entry.rect
			var width := float(values[2])
			var detail_height := minf(width / 3.0,320.0)
			var near_catwalk := float(values[1]) == 1280.0
			var trim := _picture(_textures.platform_trim,Rect2(float(values[0]),float(values[1])-detail_height*0.193,width,detail_height),_foreground if near_catwalk else self,0 if near_catwalk else -4,true)
			trim.name = String(entry.id) + "_registered_trim"
			if near_catwalk:
				trim.modulate = Color(0.84,0.87,0.88,0.9)
				_occluders.append(trim)
	for item in _layout.get("machines", []):
		var marker := Node2D.new()
		marker.name = String(item.id) + "_presentation"
		var at: Array = item.closed_position
		marker.position = Vector2(float(at[0]), float(at[1]))
		marker.z_index = 5
		add_child(marker)
		_machine_visuals[item.id] = marker
		if String(item.id) != "salvage_lift" and _textures.has("pressure_leaf"):
			var atlas := AtlasTexture.new()
			atlas.atlas = _textures.pressure_leaf
			atlas.region = Rect2(375,6,254,1552)
			var size := Vector2(float(item.size[0]),float(item.size[1]))
			var leaf := _picture(atlas,Rect2(-size/2.0,size),marker,0,true)
			leaf.name = "RegisteredMovingPressureLeaf"
		if String(item.id)=="salvage_lift":
			_console_picture(Vector2(0,-76),Vector2(38,62),marker,-6)
	for id in CONTROL_IDS:
		if not _layout.anchors.has(id):continue
		var at: Array = _layout.anchors[id]
		var size := Vector2(22,36) if String(id).begins_with("service") else Vector2(38,62)
		_console_picture(Vector2(float(at[0]),float(at[1])),size,self,-1)
	_spindle = SPINDLE_SCRIPT.new()
	_spindle.position = Vector2(5664,1608)
	_spindle.z_index = -3
	add_child(_spindle)
	_fx = FX_SCRIPT.new()
	_fx.name = "AcceptedInfrastructureFX"
	_fx.z_index = 24
	add_child(_fx)
	_fx.set_quality(_quality)

func _console_picture(at: Vector2, size: Vector2, parent: Node, depth: int) -> void:
	if not _textures.has("console"):return
	var atlas := AtlasTexture.new()
	atlas.atlas = _textures.console
	atlas.region = Rect2(54,13,932,1509)
	var picture := _picture(atlas,Rect2(at-size/2.0,size),parent,depth,true)
	picture.name = "RegisteredControlMaterial"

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
		var source_path: String = (texture as AtlasTexture).atlas.resource_path if texture is AtlasTexture else texture.resource_path
		CHANNELS.bind(effect,source_path)
		sprite.material = effect
		_relight_materials.append(effect)
	parent.add_child(sprite)
	return sprite

func _process(delta: float) -> void:
	_visual_time += delta
	_emit_environment_fx(delta)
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
		var focus = _camera.get("target")
		if is_instance_valid(focus):
			for occluder in _occluders:
				var local_focus: Vector2 = occluder.to_local(focus.global_position)
				var near_actor := occluder.get_rect().grow(180.0).has_point(local_focus)
				occluder.modulate.a = lerpf(occluder.modulate.a,0.19 if near_actor else 0.9,1.0-exp(-5.0*delta))
	queue_redraw()

func fx_diagnostics() -> Dictionary:
	return _fx.diagnostics() if is_instance_valid(_fx) else {}

func _emit_environment_fx(delta: float) -> void:
	if not is_instance_valid(_fx):return
	var connections: Dictionary = _environment.get("connections",{})
	for id in ["main_gate","service_shutter"]:
		var link: Dictionary = connections.get(id,{})
		var flow := float(link.get("signed_flow_mol_s",0.0))
		var pressure := absf(float(link.get("pressure_delta_pa",0.0)))
		var opening := float(link.get("open_fraction",0.0))
		var strength := clampf(absf(flow)/75.0,0.0,1.0)
		if opening<=0.001 or pressure<=30.0 or absf(flow)<=0.001:strength=0.0
		var origin := _pressure_jet_origin(String(id),link)
		# Connection A is berth, B gallery. Negative flow is outward to the left.
		var direction := Vector2.LEFT if flow<0.0 else Vector2.RIGHT
		_emit_rate(id,"steam",strength*28.0,delta,origin,direction,strength,1.0)
	var gravity_power := float(_environment.get("gravity_power_fraction",0.0))
	var active := gravity_power if absf(float(_environment.get("gravity_mps2",0.0)))>0.001 else 0.0
	var angle := _visual_time*2.5
	var radial := Vector2(cos(angle)*41.0,sin(angle)*28.0)
	_emit_rate("spindle","plasma",active*16.0,delta,Vector2(5664,1608)+radial,radial.orthogonal(),active,1.0)

func _pressure_jet_origin(id: String, link: Dictionary) -> Vector2:
	var floor_y := 1792.0 if id=="main_gate" else 1216.0
	var aperture_height := 160.0 if id=="main_gate" else 64.0
	var leaf_bottom := floor_y-aperture_height*float(link.get("open_fraction",0.0))
	var actual: Dictionary = link.get("physical_aperture",{})
	var actual_position = actual.get("position_px",[])
	if actual_position is Array and actual_position.size()==2:
		leaf_bottom=float(actual_position[1])+aperture_height*0.5
	var opening_top := clampf(leaf_bottom,floor_y-aperture_height,floor_y)
	return Vector2(3712,(opening_top+floor_y)*0.5)

func _emit_rate(key: String, kind: String, rate: float, delta: float, at: Vector2, direction: Vector2, strength: float, spatial_scale: float) -> void:
	if rate<=0.0:
		_fx_credit[key]=0.0
		return
	var credit: float = float(_fx_credit.get(key,0.0))+rate*delta*float(_fx.emission_scale())
	var count := mini(int(credit),8)
	_fx_credit[key]=credit-float(count)
	if count>0:_fx.emit_particles(kind,at,direction,strength,count,Vector2.ZERO,spatial_scale)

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
	# Clean recesses remain in place while the independent leaves move. Nothing
	# painted into this backing claims the opening is physically passable.
	for spec in _layout.get("machines", []):
		if String(spec.id) == "salvage_lift":continue
		var centre := Vector2(float(spec.closed_position[0]),float(spec.closed_position[1]))
		var size := Vector2(float(spec.size[0]),float(spec.size[1]))
		for side in [-1.0,1.0]:
			var x: float = centre.x+float(side)*(size.x/2.0+5.0)
			draw_line(Vector2(x,float(spec.open_position[1])-size.y/2.0),Vector2(x,centre.y+size.y/2.0),Color("302e2b"),5.0,true)
			draw_line(Vector2(x+side*2.0,float(spec.open_position[1])-size.y/2.0),Vector2(x+side*2.0,centre.y+size.y/2.0),Color("9c8057"),1.2,true)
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
			var x := rect.position.x
			while x < rect.end.x:
				var width := minf(rect.end.x-x,128.0)
				draw_texture_rect_region(_textures.gallery_backing,Rect2(x,y,width,height),Rect2(1120,256,width*2.0,height*2.0),Color(0.72,0.72,0.72,1.0))
				x += width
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
		if String(spec.id) != "salvage_lift":
			if not _textures.has("pressure_leaf"):
				draw_rect(rect,Color("66594b"))
				draw_rect(rect,Color("b39a70"),false,2.0)
		else:
			if _textures.has("platform_trim"):
				draw_texture_rect_region(_textures.platform_trim,rect,Rect2(0,140,768,72))
			else:draw_rect(rect,Color("66594b"))
			draw_line(rect.position,rect.position+Vector2(size.x,0),Color("c6b891"),3.0,true)
			var button := pose+Vector2(0,-76)
			draw_line(pose-Vector2(0,12),button+Vector2(0,15),Color("665e4d"),4.0,true)
			_draw_control(button,Color("7bddd2"),false)

func _draw_control(pos: Vector2, colour: Color, compact: bool) -> void:
	var size := Vector2(22,36) if compact else Vector2(38,62)
	# Native console sprites carry registered material channels behind these
	# accepted-state screen traces; the moving car sprite inherits its body.
	if not _textures.has("console"):draw_rect(Rect2(pos-size/2.0,size),Color("253338"))
	var at := pos+Vector2(0,-size.y*0.24)
	var width := size.x*0.48
	var power := clampf(float(_environment.get("power_fraction",0.0)),0.0,1.0)
	var pressure := clampf(float(_environment.get("pressure_pa",12000.0))/101325.0,0.0,1.0)
	draw_line(at-Vector2(width/2.0,2),at+Vector2(width*(power-0.5),-2),Color(colour,0.85),1.5,true)
	draw_line(at-Vector2(width/2.0,-2),at+Vector2(width*(pressure-0.5),2),Color(0.45,0.73,0.76,0.72),1.0,true)
	draw_circle(pos+Vector2(size.x*0.2,size.y*0.03),1.6,colour,true,-1.0,true)

func _draw_anchors() -> void:
	for id in CONTROL_IDS:
		if not _layout.anchors.has(id):continue
		var a: Array = _layout.anchors[id]
		var pos := Vector2(float(a[0]),float(a[1]))
		var colour := Color("58bdc0") if id in ["charge","service_control"] else Color("e3af68")
		_draw_control(pos,colour,String(id).begins_with("service"))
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
