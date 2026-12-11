extends Node2D
## Read-only skin for a physical actor. The parent RigidBody2D is sole pose owner.
## Thrusters consume the completed actuator observation; this node applies no force.

const RELIGHT_SHADER := preload("res://presentation/reclamation/shaders/layer_relight.gdshader")
const ART_ROOT := "res://art_source/reclamation/actors/"
const SKINS := {
	"spacecraft": {"file":"spacecraft.png","region":Rect2(17,6,1565,921),"size":Vector2(332.8,204.8),"offset":Vector2.ZERO},
	"drone": {"file":"drone.png","region":Rect2(146,13,1131,1005),"size":Vector2(56.32,40.96),"offset":Vector2.ZERO},
	"gyrocrate": {"file":"gyrocrate.png","region":Rect2(10,6,1234,1242),"size":Vector2(67.84,67.84),"offset":Vector2.ZERO},
	"buggy": {"file":"buggy.png","region":Rect2(15,10,1918,754),"size":Vector2(134,57),"offset":Vector2(0,-14)}
}

var _actor: Node2D
var _family := ""
var _sprite: Sprite2D
var _last_observation: Dictionary = {}
var _visual_time := 0.0
var _material: ShaderMaterial
var _wheel_visuals: Array[Node2D] = []

func configure(actor: Node2D) -> bool:
	_actor = actor
	_family = String(actor.get("family"))
	if not SKINS.has(_family):
		return false
	var spec: Dictionary = SKINS[_family]
	var path: String = ART_ROOT + String(spec.file)
	if not ResourceLoader.exists(path):
		return false
	var source: Texture2D = load(path)
	var atlas := AtlasTexture.new()
	atlas.atlas = source
	atlas.region = spec.region
	_sprite = Sprite2D.new()
	_sprite.name = "NativeRegisteredSkin"
	_sprite.texture = atlas
	_sprite.scale = spec.size / spec.region.size
	_sprite.position = spec.offset
	_sprite.z_index = -1
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_material = ShaderMaterial.new()
	_material.shader = RELIGHT_SHADER
	_material.set_shader_parameter("ambient_strength",0.9)
	_material.set_shader_parameter("relief_strength",0.28)
	_material.set_shader_parameter("emissive_strength",0.5)
	_material.set_shader_parameter("alpha_cutoff",0.12)
	_material.set_shader_parameter("power_fraction",1.0)
	_sprite.material = _material
	add_child(_sprite)
	for property in actor.get_property_list():
		if String(property.name) == "procedural_skin_enabled":
			actor.set("procedural_skin_enabled",false)
			break
	name = "PhysicalActorPresentation"
	z_index = 2
	if _family == "buggy":
		_dress_wheels()
	return true

func _dress_wheels() -> void:
	var path: String = ART_ROOT + "wheel.png"
	if not ResourceLoader.exists(path):
		return
	var texture: Texture2D = load(path)
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(13,9,1228,1234)
	var wheels: Array = _actor.get("wheels")
	for wheel in wheels:
		if not is_instance_valid(wheel):
			continue
		var sprite := Sprite2D.new()
		sprite.name = "NativePhysicalWheelSkin"
		sprite.texture = atlas
		sprite.scale = Vector2(39.68,39.68)/atlas.region.size
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var effect := ShaderMaterial.new()
		effect.shader = RELIGHT_SHADER
		effect.set_shader_parameter("ambient_strength",0.9)
		effect.set_shader_parameter("alpha_cutoff",0.12)
		sprite.material = effect
		wheel.add_child(sprite)
		_wheel_visuals.append(sprite)
		for property in wheel.get_property_list():
			if String(property.name) == "procedural_skin_enabled":
				wheel.set("procedural_skin_enabled",false)
				break

func _process(delta: float) -> void:
	if not is_instance_valid(_actor):
		return
	_visual_time += delta
	if _actor.has_method("observation"):
		_last_observation = _actor.call("observation")
	if _material != null:
		_material.set_shader_parameter("power_fraction",float(_last_observation.get("energy_fraction",1.0)))
	queue_redraw()

func _draw() -> void:
	if _last_observation.is_empty():
		return
	if _family == "gyrocrate":
		var charge := clampf(float(_last_observation.get("actuator",{}).get("flywheel_j",0.0))/887.25,0.0,1.0)
		draw_arc(Vector2.ZERO,9.0,-PI*0.5,-PI*0.5+TAU*charge,32,Color(0.4,0.95,0.9,0.85),1.5,true)
		return
	if _family == "buggy":
		var wheels: Array = _actor.get("wheels")
		for index in range(wheels.size()):
			if not is_instance_valid(wheels[index]):
				continue
			var wheel_position := to_local(wheels[index].global_position)
			var anchor := Vector2(-54.4 if index==0 else 54.4,-9.6)
			draw_line(anchor,wheel_position,Color("ad9971"),3.0,true)
			var axis := wheel_position-anchor
			var cross := axis.normalized().orthogonal()*2.4
			var spring := PackedVector2Array()
			for j in range(9):
				spring.append(anchor+axis*(float(j)/8.0)+cross*(1.0 if j%2==0 else -1.0))
			draw_polyline(spring,Color("b9b8a2"),1.1,true)
		return
	if _family not in ["spacecraft","drone"]:
		return
	var scale_factor := 1.0 if _family == "spacecraft" else 0.17
	var actuator: Dictionary = _last_observation.get("actuator",{})
	var throttle := absf(float(actuator.get("throttle",0.0)))
	var force: Array = actuator.get("force_n",[0.0,0.0])
	var force_size := Vector2(float(force[0]),float(force[1])).length()
	var max_force := 13600.0 if _family == "spacecraft" else 306.0
	throttle = maxf(throttle,clampf(force_size / max_force,0.0,1.0))
	if bool(_last_observation.get("attached",false)) or not bool(actuator.get("powered",false)):
		throttle = 0.0
	if throttle > 0.015:
		var flicker := 0.95 + sin(_visual_time*29.0)*0.05
		for side in [-1.0,1.0]:
			var start := Vector2(side*69.0,66.0)*scale_factor
			var length_px := (20.0+throttle*92.0)*scale_factor*flicker
			var width_px := (8.0+throttle*6.0)*scale_factor
			draw_colored_polygon(PackedVector2Array([start+Vector2(-width_px,0),start+Vector2(width_px,0),start+Vector2(width_px*0.34,length_px*0.72),start+Vector2(0,length_px),start+Vector2(-width_px*0.34,length_px*0.72)]),Color(0.2,0.64,1.0,0.55))
			draw_line(start,start+Vector2(0,length_px*0.74),Color(0.7,0.97,1.0,0.9),maxf(1.2,4.0*scale_factor),true)
	if bool(_last_observation.get("controlled",false)):
		var half: Vector2 = SKINS[_family].size*0.54
		var length_px := 8.0 if scale_factor==1.0 else 4.0
		for sx in [-1.0,1.0]:
			for sy in [-1.0,1.0]:
				var point := Vector2(half.x*sx,half.y*sy)
				draw_line(point,point-Vector2(length_px*sx,0),Color(0.53,0.9,0.86,0.5),1.0,true)
				draw_line(point,point-Vector2(0,length_px*sy),Color(0.53,0.9,0.86,0.5),1.0,true)
