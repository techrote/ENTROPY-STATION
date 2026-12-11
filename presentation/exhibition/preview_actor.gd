extends Node3D
## Original live demonstration model. Read-only presentation, no physics authority.
var _left_arm: Node3D
var _right_arm: Node3D
var _left_leg: Node3D
var _right_leg: Node3D
var _helmet: Node3D
var _walk_phase: float = 0.0
var _speed: float = 0.0
var _facing: float = 1.0
var _last_generation: int = -1
var _last_tick: int = -1

func _ready() -> void:
	# A worn pressure suit assembled from rounded hard shells, fabric joints and
	# exposed service hardware. Every part is live geometry; no body owns physics.
	var suit := _material(Color("#b1ab94"), 0.08, 0.86)
	var graphite := _material(Color("#253036"), 0.25, 0.72)
	var brass := _material(Color("#8e7048"), 0.58, 0.62)
	var ceramic := _material(Color("#d2cbb7"), 0.12, 0.67)
	var visor := _material(Color("#15282e"), 0.30, 0.18)
	var seam := _material(Color("#666e68"), 0.18, 0.78)
	var lamp := _material(Color("#e6ad62"), 0.0, 0.3, 0.8)
	var status := _material(Color("#72a49e"), 0.0, 0.4, 0.45)
	var torso := _capsule(self, Vector3(0,1.12,0), .265, .69, suit)
	torso.scale.z = .68
	_ellipsoid(self, Vector3(0,.81,0), Vector3(.50,.24,.31), graphite)
	_ellipsoid(self, Vector3(0,1.18,-.22), Vector3(.48,.65,.25), graphite)
	_capsule(self, Vector3(-.14,1.20,-.35), .072, .52, brass)
	_capsule(self, Vector3(.14,1.20,-.35), .072, .52, ceramic)
	# Front service plate and a restrained pair of status indicators.
	_ellipsoid(self, Vector3(.025,1.22,.17), Vector3(.34,.31,.085), seam)
	_box(self, Vector3(.025,1.24,.214), Vector3(.23,.13,.03), graphite)
	_box(self, Vector3(-.035,1.27,.236), Vector3(.065,.022,.012), lamp)
	_box(self, Vector3(.065,1.27,.236), Vector3(.025,.022,.012), status)
	_box(self, Vector3(-.19,1.18,.16), Vector3(.055,.42,.03), graphite)
	_box(self, Vector3(.19,1.18,.16), Vector3(.055,.42,.03), graphite)
	_box(self, Vector3(0,.85,.17), Vector3(.42,.065,.035), graphite)
	_box(self, Vector3(.02,.85,.197), Vector3(.085,.07,.025), brass)
	# Layered pressure collar separates the helmet from the torso.
	_ring(self, Vector3(0,1.47,0), .16, .205, graphite)
	_ring(self, Vector3(0,1.50,0), .17, .20, brass)
	_helmet = Node3D.new()
	_helmet.position = Vector3(0,1.69,0)
	add_child(_helmet)
	_ellipsoid(_helmet, Vector3.ZERO, Vector3(.49,.47,.45), ceramic)
	_ellipsoid(_helmet, Vector3(0,-.005,.185), Vector3(.415,.31,.12), graphite)
	_ellipsoid(_helmet, Vector3(0,.004,.224), Vector3(.355,.255,.075), visor)
	# Asymmetric repair cap, ear fittings and a small lamp make the silhouette legible.
	_ellipsoid(_helmet, Vector3(-.23,-.025,.01), Vector3(.09,.15,.16), brass)
	_ellipsoid(_helmet, Vector3(.23,-.025,.01), Vector3(.09,.15,.16), graphite)
	_box(_helmet, Vector3(.17,.15,.11), Vector3(.11,.065,.085), graphite)
	_box(_helmet, Vector3(.17,.15,.157), Vector3(.067,.035,.012), lamp)
	_box(_helmet, Vector3(-.065,.157,.15), Vector3(.11,.018,.04), seam)
	_left_arm = _limb(Vector3(-.34,1.36,0), .58, suit, graphite, .16)
	_right_arm = _limb(Vector3(.34,1.36,0), .58, suit, graphite, .16)
	_left_leg = _limb(Vector3(-.145,.78,0), .70, suit, graphite, .195)
	_right_leg = _limb(Vector3(.145,.78,0), .70, suit, graphite, .195)
	for leg in [_left_leg, _right_leg]:
		_ellipsoid(leg, Vector3(0,-.34,.105), Vector3(.17,.18,.065), ceramic)
		_ellipsoid(leg, Vector3(0,-.68,.065), Vector3(.23,.17,.34), graphite)
		_box(leg, Vector3(0,-.74,.075), Vector3(.22,.035,.31), seam)
	_ellipsoid(_left_arm, Vector3(0,-.54,.015), Vector3(.17,.17,.20), graphite)
	_ellipsoid(_right_arm, Vector3(0,-.54,.015), Vector3(.17,.17,.20), graphite)
	# A visible replaceable breathing hose, with couplings instead of a flat stripe.
	var hose := PackedVector3Array([Vector3(.21,1.47,.08),Vector3(.31,1.38,.16),
		Vector3(.32,1.13,.18),Vector3(.23,1.04,.20),Vector3(.12,1.10,.21)])
	for index in range(hose.size()-1):
		_tube(self, hose[index], hose[index+1], .018, graphite)
	for at in [hose[0],hose[2],hose[-1]]:
		_ellipsoid(self, at, Vector3(.05,.05,.05), brass)

func _limb(location: Vector3, length_m: float, suit: Material, dark: Material, width_m: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = location
	add_child(pivot)
	var upper := _capsule(pivot, Vector3(0,-length_m*.25,0), width_m*.5, length_m*.50, suit)
	upper.scale.z = .92
	_ellipsoid(pivot, Vector3(0,-length_m*.50,0), Vector3(width_m*1.06,.13,width_m*1.07), dark)
	var lower := _capsule(pivot, Vector3(0,-length_m*.73,0), width_m*.46, length_m*.47, suit)
	lower.scale.z = .92
	return pivot

static func _capsule(parent: Node3D, at: Vector3, radius_m: float, height_m: float, material: Material) -> MeshInstance3D:
	var shape := CapsuleMesh.new()
	shape.radius = radius_m
	shape.height = maxf(height_m, radius_m*2.01)
	shape.radial_segments = 16
	shape.rings = 6
	return _mesh(parent, at, shape, material)

static func _ellipsoid(parent: Node3D, at: Vector3, dimensions_m: Vector3, material: Material) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = .5
	shape.height = 1.0
	shape.radial_segments = 20
	shape.rings = 10
	var result := _mesh(parent, at, shape, material)
	result.scale = dimensions_m
	return result

static func _ring(parent: Node3D, at: Vector3, inside_m: float, outside_m: float, material: Material) -> MeshInstance3D:
	var shape := TorusMesh.new()
	shape.inner_radius = inside_m
	shape.outer_radius = outside_m
	shape.rings = 20
	shape.ring_segments = 8
	return _mesh(parent, at, shape, material)

static func _tube(parent: Node3D, a: Vector3, b: Vector3, radius_m: float, material: Material) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = radius_m
	shape.bottom_radius = radius_m
	shape.height = a.distance_to(b)
	shape.radial_segments = 8
	shape.rings = 1
	var result := _mesh(parent, (a+b)*.5, shape, material)
	result.quaternion = Quaternion(Vector3.UP, (b-a).normalized())
	return result

static func _material(colour: Color, metallic: float, roughness: float, emission: float = 0.0) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = colour
	result.metallic = metallic
	result.roughness = roughness
	if emission > 0.0:
		result.emission_enabled = true
		result.emission = colour
		result.emission_energy_multiplier = emission
	return result

static func _mesh(parent: Node3D, at: Vector3, shape: Mesh, material: Material) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	result.mesh = shape
	result.position = at
	result.material_override = material
	parent.add_child(result)
	return result

static func _box(parent: Node3D, at: Vector3, size_m: Vector3, material: Material) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size_m
	return _mesh(parent, at, shape, material)

func apply_snapshot(snapshot: Dictionary) -> bool:
	if not snapshot.has("pose_m") or not snapshot.pose_m is Dictionary:
		return false
	var pose: Dictionary = snapshot.pose_m
	var coordinates: Array = pose.get("position_xyz", [])
	if coordinates.size() != 3:
		return false
	for value in coordinates:
		if not (value is float or value is int) or not is_finite(float(value)):
			return false
	var generation := int(snapshot.get("generation", 0))
	var tick := int(snapshot.get("tick", 0))
	if generation < _last_generation or (generation == _last_generation and tick < _last_tick):
		return false
	_last_generation = generation
	_last_tick = tick
	position = Vector3(float(coordinates[0]),float(coordinates[1]),float(coordinates[2]))
	var velocity: Array = snapshot.get("linear_velocity_m_s", [0.0,0.0,0.0])
	apply_motion_hint(velocity)
	return true

func apply_motion_hint(velocity: Array) -> void:
	if velocity.size() != 3:
		return
	for component in velocity:
		if not (component is float or component is int) or not is_finite(float(component)):
			return
	_speed = minf(absf(float(velocity[0])), 6.0)
	if absf(float(velocity[0])) > .01:
		_facing = signf(float(velocity[0]))

func _process(delta: float) -> void:
	_walk_phase += delta * _speed * 2.5
	if not is_instance_valid(_left_leg):
		return
	var amplitude := minf(_speed * .11, .52)
	_left_leg.rotation.z = sin(_walk_phase) * amplitude
	_right_leg.rotation.z = -sin(_walk_phase) * amplitude
	_left_arm.rotation.z = -sin(_walk_phase) * amplitude * .7 - .08
	_right_arm.rotation.z = sin(_walk_phase) * amplitude * .7 + .08
	_helmet.rotation.y = _facing * .16

