extends Node2D
## Read-only skin for a physical actor. The parent RigidBody2D is sole pose owner.
## Thrusters consume the completed actuator observation; this node applies no force.

const RELIGHT_SHADER := preload("res://presentation/reclamation/shaders/layer_relight.gdshader")
const CHANNELS := preload("res://presentation/reclamation/material_channels.gd")
const FX_SCRIPT := preload("res://presentation/reclamation/spatial_fx.gd")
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
var _selection_strength := 0.0
var _contact_shadow: Node2D
var _fx: Node2D
var _fx_credit: Dictionary = {}
var _active_jets: Array[Dictionary] = []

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
	CHANNELS.bind(_material,path)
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
	_contact_shadow = Node2D.new()
	_contact_shadow.name = "ObservedSupportContactAccent"
	_contact_shadow.top_level = true
	_contact_shadow.z_index = -2
	add_child(_contact_shadow)
	_contact_shadow.draw.connect(_draw_contact_shadow)
	_fx = FX_SCRIPT.new()
	_fx.name = "CompletedActuatorFX"
	_fx.small_pool = true
	_fx.top_level = true
	_fx.z_index = 3
	add_child(_fx)
	_fx.global_position=Vector2.ZERO
	return true

func set_quality(value: String) -> void:
	if is_instance_valid(_fx):_fx.set_quality(value)
	if _material!=null:_material.set_shader_parameter("relief_enabled",value!="low")
	for wheel in _wheel_visuals:
		if is_instance_valid(wheel) and wheel.material is ShaderMaterial:wheel.material.set_shader_parameter("relief_enabled",value!="low")

func fx_diagnostics() -> Dictionary:
	var report: Dictionary = _fx.diagnostics() if is_instance_valid(_fx) else {}
	report.active_jets=_active_jets.size()
	report.jet_authority="completed energy-scaled actuator force_n and torque_nm; actual body-local nozzle anchors"
	return report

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
		CHANNELS.bind(effect,path)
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
	_active_jets = _completed_nozzles()
	_emit_actor_fx(delta)
	_selection_strength = lerpf(_selection_strength,1.0 if bool(_last_observation.get("controlled",false)) else 0.0,1.0-exp(-7.0*delta))
	if _material != null:
		_material.set_shader_parameter("power_fraction",float(_last_observation.get("energy_fraction",1.0)))
		_material.set_shader_parameter("selection_contrast",_selection_strength)
	if is_instance_valid(_contact_shadow):
		# Native support is already in world coordinates, including wheel contacts.
		# Skip stale points when support disappears; this is a visual accent only.
		_contact_shadow.visible = bool(_last_observation.get("grounded",false)) and is_instance_valid(_actor.get("_support_body"))
		if _contact_shadow.visible:
			_contact_shadow.global_position = _actor.get("_support_point")
			var normal: Vector2 = _actor.get("support_normal")
			_contact_shadow.global_rotation = normal.angle()+PI*0.5
			_contact_shadow.queue_redraw()
	queue_redraw()

func _completed_nozzles() -> Array[Dictionary]:
	var jets: Array[Dictionary] = []
	if _family not in ["spacecraft","drone"]:return jets
	var actuator: Dictionary = _last_observation.get("actuator",{})
	if bool(_last_observation.get("attached",false)) or not bool(actuator.get("powered",false)):return jets
	var force: Array = actuator.get("force_n",[0.0,0.0])
	var local_force := Vector2(float(force[0]),-float(force[1])).rotated(-_actor.global_rotation)
	var scale_factor := 1.0 if _family=="spacecraft" else 0.17
	var max_force := 13600.0 if _family=="spacecraft" else 306.0
	var vertical := clampf(absf(local_force.y)/max_force,0.0,1.0)
	var lateral := clampf(absf(local_force.x)/max_force,0.0,1.0)
	if vertical>0.005:
		if local_force.y<0.0:
			for side in [-1.0,1.0]:jets.append({"id":"main"+str(side),"at":Vector2(float(side)*69.0,66.0)*scale_factor,"direction":Vector2.DOWN,"strength":vertical,"scale":scale_factor})
		else:jets.append({"id":"reverse","at":Vector2(0,-83)*scale_factor,"direction":Vector2.UP,"strength":vertical,"scale":scale_factor*0.65})
	if lateral>0.005:
		var side := -1.0 if local_force.x>0.0 else 1.0
		jets.append({"id":"lateral","at":Vector2(side*129,4)*scale_factor,"direction":Vector2(side,0),"strength":lateral,"scale":scale_factor*0.65})
	var torque := float(actuator.get("torque_nm",0.0))
	var inertia := float(_last_observation.get("inertia_kg_m2",1.0))
	var actor_profile: Dictionary = _actor.get("profile")
	var torque_fraction := clampf(absf(torque)/maxf(0.1,inertia*float(actor_profile.get("turn_accel_rad_s2",4.0))),0.0,1.0)
	if torque_fraction>0.015:
		for side in [-1.0,1.0]:
			jets.append({"id":"attitude"+str(side),"at":Vector2(float(side)*123,18)*scale_factor,"direction":Vector2(0,float(side)*signf(torque)),"strength":torque_fraction,"scale":scale_factor*0.3})
	return jets

func _emit_actor_fx(delta: float) -> void:
	if not is_instance_valid(_fx):return
	var velocity := Vector2.ZERO
	if _actor is RigidBody2D:velocity=(_actor as RigidBody2D).linear_velocity
	var live_keys: Array[String] = []
	for jet in _active_jets:
		var key := String(jet.id)
		live_keys.append(key)
		var credit: float = float(_fx_credit.get(key,0.0))+delta*(8.0+float(jet.strength)*24.0)*float(_fx.emission_scale())
		var count := mini(4,int(credit))
		_fx_credit[key]=credit-float(count)
		if count>0:_fx.emit_particles("thrust",_actor.global_transform*Vector2(jet.at),Vector2(jet.direction).rotated(_actor.global_rotation),float(jet.strength),count,velocity,float(jet.scale))
	for key in _fx_credit.keys():
		if key!="smoke" and key not in live_keys:_fx_credit[key]=0.0
	var heat := clampf((float(_last_observation.get("temperature_k",293.15))-480.0)/140.0,0.0,1.0)
	var damage := clampf((0.8-float(_last_observation.get("integrity",1.0)))/0.75,0.0,1.0)
	var severity := maxf(heat,damage)
	if severity>0.001:
		var credit: float = float(_fx_credit.get("smoke",0.0))+delta*severity*12.0*float(_fx.emission_scale())
		var count := mini(4,int(credit))
		_fx_credit.smoke=credit-float(count)
		var scale_factor := 0.3 if _family=="drone" else (1.0 if _family=="spacecraft" else 0.65)
		if count>0:_fx.emit_particles("smoke",_actor.global_position,_actor.global_transform.y*-1.0,severity,count,velocity*0.25,scale_factor)
	else:_fx_credit.smoke=0.0

func _draw_contact_shadow() -> void:
	var width := float({"spacecraft":50.0,"drone":12.0,"gyrocrate":28.0,"buggy":20.0}.get(_family,12.0))
	for scale_value in [1.0,0.66]:
		var points := PackedVector2Array()
		for index in range(32):
			var angle := TAU*float(index)/32.0
			points.append(Vector2(cos(angle)*width*scale_value,sin(angle)*3.2*scale_value))
		_contact_shadow.draw_colored_polygon(points,Color(0.015,0.02,0.023,0.13))

func _draw() -> void:
	if _last_observation.is_empty():
		return
	_draw_selection()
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
	for jet in _active_jets:
		var start: Vector2 = jet.at
		var direction: Vector2 = jet.direction
		var side := direction.orthogonal()
		var scale_factor := float(jet.scale)
		var strength := float(jet.strength)
		var length_px := (12.0+strength*86.0)*scale_factor*(0.95+sin(_visual_time*29.0)*0.05)
		var width_px := (5.0+strength*6.0)*scale_factor
		draw_colored_polygon(PackedVector2Array([start-side*width_px,start+side*width_px,start+direction*length_px+side*width_px*0.16,start+direction*length_px-side*width_px*0.16]),Color(0.2,0.64,1.0,0.45))
		draw_line(start,start+direction*length_px*0.78,Color(0.7,0.97,1.0,0.9),maxf(0.8,3.0*scale_factor),true)

func _draw_selection() -> void:
	if _selection_strength < 0.01 or not SKINS.has(_family):return
	var half: Vector2 = SKINS[_family].size*0.56
	var offset: Vector2 = SKINS[_family].offset
	var length_px := 8.0 if _family == "spacecraft" else 4.0
	var tint := Color(0.64,0.96,0.9,0.68*_selection_strength)
	for sx in [-1.0,1.0]:
		for sy in [-1.0,1.0]:
			var point := offset+Vector2(half.x*sx,half.y*sy)
			draw_line(point,point-Vector2(length_px*sx,0),tint,1.0,true)
			draw_line(point,point-Vector2(0,length_px*sy),tint,1.0,true)
