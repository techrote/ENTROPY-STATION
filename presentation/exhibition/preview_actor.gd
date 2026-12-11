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
	var suit := _material(Color("#817967"), 0.35, 0.82)
	var graphite := _material(Color("#172125"), 0.65, 0.62)
	var brass := _material(Color("#b78b4d"), 0.6, 0.64)
	var ceramic := _material(Color("#c2beaa"), 0.12, 0.75)
	var visor := _material(Color("#101d23"), 0.7, 0.2)
	var lamp := _material(Color("#f6b65c"), 0.0, 0.3, 1.8)
	_box(self, Vector3(0,1.12,0), Vector3(.56,.68,.28), suit)
	_box(self, Vector3(0,1.18,-.21), Vector3(.44,.65,.18), graphite)
	_box(self, Vector3(-.14,1.21,-.33), Vector3(.12,.51,.14), brass)
	_box(self, Vector3(.14,1.21,-.33), Vector3(.12,.51,.14), ceramic)
	_box(self, Vector3(0,.81,.03), Vector3(.5,.12,.33), graphite)
	_box(self, Vector3(.04,1.24,.155), Vector3(.23,.21,.045), graphite)
	_box(self, Vector3(.04,1.29,.185), Vector3(.13,.035,.02), lamp)
	_helmet = Node3D.new()
	_helmet.position = Vector3(0,1.65,0)
	add_child(_helmet)
	var shell := SphereMesh.new()
	shell.radius = .245
	shell.height = .49
	shell.radial_segments = 20
	shell.rings = 10
	_mesh(_helmet, Vector3.ZERO, shell, ceramic)
	var face := SphereMesh.new()
	face.radius = .202
	face.height = .30
	face.radial_segments = 20
	face.rings = 8
	var face_node := _mesh(_helmet, Vector3(0,0,.16), face, visor)
	face_node.scale.z = .36
	_box(_helmet, Vector3(.19,.13,.08), Vector3(.1,.07,.07), lamp)
	_left_arm = _limb(Vector3(-.34,1.35,0), .58, suit, graphite, .14)
	_right_arm = _limb(Vector3(.34,1.35,0), .58, suit, graphite, .14)
	_left_leg = _limb(Vector3(-.15,.78,0), .71, suit, graphite, .18)
	_right_leg = _limb(Vector3(.15,.78,0), .71, suit, graphite, .18)
	_box(_left_leg, Vector3(-.03,-.70,.04), Vector3(.22,.15,.36), graphite)
	_box(_right_leg, Vector3(.03,-.70,.04), Vector3(.22,.15,.36), graphite)

func _limb(location: Vector3, length_m: float, suit: Material, dark: Material, width_m: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = location
	add_child(pivot)
	_box(pivot, Vector3(0,-length_m*.47,0), Vector3(width_m,length_m,.21), suit)
	_box(pivot, Vector3(0,-length_m*.5,.012), Vector3(width_m*1.07,.13,.23), dark)
	return pivot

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

