extends Node2D
## Live 3D presentation of the planar habitat gravity machine. No PhysicsBody3D.
## The cumulative habitat observation alone enables its powered presentation.

var _viewport: SubViewport
var _rotor: Node3D
var _core_material: StandardMaterial3D
var _powered := 0.0
var _phase := 0.0
var _display: Sprite2D

func _ready() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "VisualOnly3D"
	_viewport.size = Vector2i(256,256)
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_2X
	add_child(_viewport)
	var world := Node3D.new()
	_viewport.add_child(world)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.0
	camera.position.z = 5.0
	world.add_child(camera)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color(0,0,0,0)
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color(0.4,0.58,0.7)
	settings.ambient_light_energy = 0.75
	environment.environment = settings
	world.add_child(environment)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35,-25,0)
	key.light_color = Color(1.0,0.76,0.46)
	key.light_energy = 1.5
	world.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-2,1,1)
	rim.omni_range = 6.0
	rim.light_color = Color(0.3,0.75,1.0)
	rim.light_energy = 1.4
	world.add_child(rim)
	_rotor = Node3D.new()
	_rotor.name = "ObservedGravityRotor"
	world.add_child(_rotor)
	var copper := StandardMaterial3D.new()
	copper.albedo_color = Color("7b5b39")
	copper.metallic = 0.72
	copper.roughness = 0.32
	for angle in [0.0, PI/3.0, PI*2.0/3.0]:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.87
		torus.outer_radius = 1.04
		torus.rings = 32
		torus.ring_segments = 16
		ring.mesh = torus
		ring.rotation = Vector3(PI/2.0,angle*0.6,angle)
		ring.material_override = copper
		_rotor.add_child(ring)
	for index in range(6):
		var arm := MeshInstance3D.new()
		var shape := BoxMesh.new()
		shape.size = Vector3(0.10,0.82,0.13)
		arm.mesh = shape
		arm.rotation.z = TAU*index/6.0
		arm.position = Vector3(sin(-arm.rotation.z)*0.6,cos(arm.rotation.z)*0.6,0.0)
		arm.material_override = copper
		_rotor.add_child(arm)
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.3
	sphere.height = 0.6
	core.mesh = sphere
	_core_material = StandardMaterial3D.new()
	_core_material.albedo_color = Color("72b6bb")
	_core_material.metallic = 0.3
	_core_material.roughness = 0.2
	_core_material.emission_enabled = true
	_core_material.emission = Color("397a94")
	core.material_override = _core_material
	_rotor.add_child(core)
	_display = Sprite2D.new()
	_display.texture = _viewport.get_texture()
	_display.scale = Vector2.ONE*0.7
	add_child(_display)

func apply_observation(power_fraction: float, gravity_mps2: float) -> void:
	_powered = clampf(power_fraction,0.0,1.0) if absf(gravity_mps2)>0.001 else 0.0

func set_quality(quality: String) -> void:
	if is_instance_valid(_viewport):
		_viewport.size = Vector2i(128,128) if quality == "low" else Vector2i(256,256)
		_viewport.msaa_3d = Viewport.MSAA_DISABLED if quality == "low" else Viewport.MSAA_2X
		_display.scale = Vector2.ONE*(179.2/float(_viewport.size.x))

func _process(delta: float) -> void:
	if not is_instance_valid(_rotor):
		return
	_phase += delta * _powered * 0.75
	_rotor.rotation = Vector3(sin(_phase*0.35)*0.2,_phase*0.26,_phase)
	_core_material.emission_energy_multiplier = 0.15+_powered*1.6
