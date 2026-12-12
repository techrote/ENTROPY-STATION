extends Node3D
## Original SILT-9 survey/salvage fixture: live geometry, not a physical vessel.
## All resources are created once on build; no per-frame mesh/material allocation.

const WEATHER = preload("res://presentation/exhibition/survey_tug_weather.gdshader")
var _built: bool = false
var _meshes: int = 0
var _mesh_resources: Dictionary = {}
var _materials: Array[Material] = []
var _lamp: OmniLight3D
var _lamp_glass: MeshInstance3D
var _lamp_on_material: Material
var _lamp_off_material: Material
var _main_core: MeshInstance3D
var _trim_core: MeshInstance3D
var _requested_light: bool = true
var _render_enabled: bool = true

func build() -> void:
	if _built: return
	_built = true
	name = "SILT9_OriginalLiveModel"
	var shell: Material = _weather(Color(0.43,0.46,0.37), Color(0.18,0.10,0.05), 0.62, 0.42)
	var chalk: Material = _weather(Color(0.65,0.61,0.43), Color(0.25,0.13,0.06), 0.58, 0.25)
	var oxidized: Material = _weather(Color(0.19,0.30,0.29), Color(0.11,0.08,0.055), 0.72, 0.55)
	var dark: Material = _solid(Color(0.085,0.09,0.085),0.82,0.62)
	var metal: Material = _solid(Color(0.27,0.25,0.20),0.68,0.80)
	var copper: Material = _solid(Color(0.30,0.17,0.075),0.76,0.72)
	var amber: Material = _emissive(Color(0.88,0.57,0.24),1.05)
	var cold: Material = _emissive(Color(0.36,0.62,0.70),0.85)
	# Long pressure barrel and a mismatched side service cassette.
	_capsule("PressureBarrel",Vector3(0,0.08,0),0.61,2.9,shell,Vector3(0,0,-PI/2.0))
	_box("FlankServiceCassette",Vector3(-0.12,0.10,0.57),Vector3(1.74,0.78,0.24),chalk)
	_box("InsetDarkServiceSlot",Vector3(0.00,0.12,0.705),Vector3(1.20,0.18,0.035),dark)
	_box("AsymmetricDorsalBattery",Vector3(-0.35,0.78,-0.10),Vector3(1.50,0.34,0.72),oxidized)
	_capsule("OffsetPressureFlask",Vector3(0.20,0.60,0.59),0.16,1.30,metal,Vector3(0,0,-PI/2.0))
	_box("NoseSensorBlock",Vector3(1.34,0.32,0.12),Vector3(0.48,0.49,0.72),chalk)
	_box("ProtectedSensor",Vector3(1.60,0.35,0.31),Vector3(0.035,0.17,0.28),dark)
	# Open lattice keel and two opposed salvage couplings.
	for sign_value: float in [-1.0,1.0]:
		_rod("KeelRail",Vector3(-1.28,-0.58,0.40*sign_value),Vector3(1.45,-0.58,0.40*sign_value),0.055,metal)
		_rod("NoseFork",Vector3(1.18,-0.25+0.28*sign_value,0.13),Vector3(2.14,-0.25+0.43*sign_value,0.13),0.075,metal)
		_rod("CouplingJaw",Vector3(2.14,-0.25+0.43*sign_value,0.13),Vector3(2.36,-0.25+0.18*sign_value,0.13),0.075,copper)
		_sphere("JawPivot",Vector3(2.14,-0.25+0.43*sign_value,0.13),0.105,dark)
	for x_value: float in [-1.05,-0.25,0.65,1.22]:
		_rod("KeelBrace",Vector3(x_value,-0.55,-0.40),Vector3(x_value+0.18,-0.55,0.40),0.045,copper)
	# Distinct main bell: broad amber exhaust at -X.
	_cylinder("MainBell",Vector3(-1.72,0.07,0.0),0.29,0.48,0.68,dark,Vector3(0,0,-PI/2.0))
	_cylinder("MainRim",Vector3(-2.09,0.07,0.0),0.48,0.48,0.095,metal,Vector3(0,0,-PI/2.0))
	_cylinder("MainRecess",Vector3(-2.145,0.07,0.0),0.385,0.385,0.018,dark,Vector3(0,0,-PI/2.0))
	_main_core = _cylinder("MainWarmCore",Vector3(-2.160,0.07,0.0),0.18,0.18,0.022,amber,Vector3(0,0,-PI/2.0))
	# Offset trim bell points down, with a smaller cold throat.
	_box("TrimMount",Vector3(0.65,-0.53,0.22),Vector3(0.44,0.25,0.42),oxidized)
	_cylinder("TrimBell",Vector3(0.65,-0.83,0.22),0.13,0.245,0.36,metal)
	_cylinder("TrimRim",Vector3(0.65,-1.03,0.22),0.25,0.25,0.06,dark)
	_trim_core = _cylinder("TrimColdCore",Vector3(0.65,-1.065,0.22),0.105,0.105,0.018,cold)
	# Recessed fasteners, interrupted repair straps, pipes and a restrained lamp.
	var bolt: SphereMesh = SphereMesh.new()
	bolt.radius=0.046
	bolt.height=0.092
	bolt.radial_segments=8
	bolt.rings=4
	for x_value: float in [-0.84,-0.28,0.28,0.66]:
		for y_value: float in [-0.21,0.41]:
			_mesh("ServiceFastener",bolt,metal,Vector3(x_value,y_value,0.72))
	for x_value: float in [-0.89,0.68]:
		_box("RepairStrap",Vector3(x_value,0.09,0.715),Vector3(0.065,0.70,0.035),copper)
	for y_value: float in [-0.10,0.04,0.18]:
		_rod("ExposedFeedLine",Vector3(-1.28,y_value,0.53),Vector3(-1.66,y_value+0.10,0.30),0.026,copper)
	_rod("AntennaRoot",Vector3(-0.66,0.91,-0.12),Vector3(-0.91,1.48,-0.12),0.027,dark)
	_sphere("AntennaCeramic",Vector3(-0.91,1.48,-0.12),0.075,chalk)
	_box("LampHousing",Vector3(1.05,0.76,0.40),Vector3(0.30,0.18,0.25),dark)
	_lamp_glass=_box("LampGlass",Vector3(1.05,0.76,0.535),Vector3(0.22,0.10,0.018),amber)
	_lamp_on_material=amber
	_lamp_off_material=dark
	_lamp=OmniLight3D.new()
	_lamp.name="RestrainedSurveyLamp"
	_lamp.position=Vector3(1.1,0.79,0.72)
	_lamp.light_color=Color(1.0,0.73,0.40)
	_lamp.light_energy=0.45
	_lamp.omni_range=2.6
	_lamp.omni_attenuation=1.9
	_lamp.shadow_enabled=false
	add_child(_lamp)
	var plate := Label3D.new()
	plate.name="OriginalSerialPlate"
	plate.text="SILT / 9"
	plate.font_size=32
	plate.pixel_size=0.0045
	plate.position=Vector3(-0.10,-0.24,0.731)
	plate.modulate=Color(0.14,0.13,0.10)
	plate.outline_size=0
	plate.no_depth_test=false
	plate.billboard=BaseMaterial3D.BILLBOARD_DISABLED
	add_child(plate)
	set_thruster_levels(0.0,0.0)
	set_render_enabled(_render_enabled)

func set_thruster_levels(main_value: float, trim_value: float) -> void:
	if is_instance_valid(_main_core): _main_core.visible=main_value>0.001
	if is_instance_valid(_trim_core): _trim_core.visible=trim_value>0.001

func set_render_enabled(value: bool) -> void:
	_render_enabled=value
	visible=value
	if is_instance_valid(_lamp): _lamp.visible=value and _requested_light

func set_lamp_enabled(value: bool) -> void:
	_requested_light=value
	if is_instance_valid(_lamp): _lamp.visible=_render_enabled and value
	if is_instance_valid(_lamp_glass): _lamp_glass.material_override=_lamp_on_material if value else _lamp_off_material

func get_statistics() -> Dictionary:
	return {"mesh_instances":_meshes,"unique_mesh_resources":_mesh_resources.size(),
		"material_resources":_materials.size(),"material_count_scope":"Explicit hull materials; engine font material is separate.",
		"local_lights":int(is_instance_valid(_lamp)),
		"labels":1 if _built else 0,"node_count":_count_nodes(self),
		"original_geometry":true,"physics_bodies":0,"collision_shapes":0,
		"per_frame_resource_construction":false}

func _weather(paint: Color, rust: Color, wear_value: float, metallic_value: float) -> ShaderMaterial:
	var material:=ShaderMaterial.new()
	material.shader=WEATHER
	material.set_shader_parameter("paint_colour",paint)
	material.set_shader_parameter("rust_colour",rust)
	material.set_shader_parameter("wear",wear_value)
	material.set_shader_parameter("metallic_base",metallic_value)
	_materials.append(material)
	return material

func _solid(colour: Color, rough: float, metallic_value: float) -> StandardMaterial3D:
	var material:=StandardMaterial3D.new()
	material.albedo_color=colour
	material.roughness=rough
	material.metallic=metallic_value
	_materials.append(material)
	return material

func _emissive(colour: Color, energy: float) -> StandardMaterial3D:
	var material:=StandardMaterial3D.new()
	material.albedo_color=colour*0.35
	material.emission_enabled=true
	material.emission=colour
	material.emission_energy_multiplier=energy
	material.roughness=0.72
	_materials.append(material)
	return material

func _mesh(label: String, mesh: Mesh, material: Material, at: Vector3, rotation_value: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var instance:=MeshInstance3D.new()
	instance.name=label
	instance.mesh=mesh
	instance.material_override=material
	instance.position=at
	instance.rotation=rotation_value
	instance.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	add_child(instance)
	_meshes+=1
	_mesh_resources[mesh.get_instance_id()]=true
	return instance

func _box(label: String, at: Vector3, size_value: Vector3, material: Material) -> MeshInstance3D:
	var mesh:=BoxMesh.new()
	mesh.size=size_value
	return _mesh(label,mesh,material,at)

func _capsule(label: String, at: Vector3, radius_value: float, height_value: float, material: Material, rotation_value: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var mesh:=CapsuleMesh.new()
	mesh.radius=radius_value
	mesh.height=height_value
	mesh.radial_segments=24
	mesh.rings=8
	return _mesh(label,mesh,material,at,rotation_value)

func _cylinder(label: String, at: Vector3, top: float, bottom: float, height_value: float, material: Material, rotation_value: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var mesh:=CylinderMesh.new()
	mesh.top_radius=top
	mesh.bottom_radius=bottom
	mesh.height=height_value
	mesh.radial_segments=24
	mesh.rings=1
	return _mesh(label,mesh,material,at,rotation_value)

func _sphere(label: String, at: Vector3, radius_value: float, material: Material) -> MeshInstance3D:
	var mesh:=SphereMesh.new()
	mesh.radius=radius_value
	mesh.height=radius_value*2.0
	mesh.radial_segments=12
	mesh.rings=6
	return _mesh(label,mesh,material,at)

func _rod(label: String, from: Vector3, to: Vector3, radius_value: float, material: Material) -> MeshInstance3D:
	var result: MeshInstance3D=_cylinder(label,(from+to)*0.5,radius_value,radius_value,from.distance_to(to),material)
	result.quaternion=Quaternion(Vector3.UP,(to-from).normalized())
	return result

static func _count_nodes(node: Node) -> int:
	var count: int=1
	for child: Node in node.get_children(): count+=_count_nodes(child)
	return count
