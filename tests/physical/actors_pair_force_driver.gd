extends Node
## Isolated backend control: ordinary bodies, no actor force callbacks or contacts.
var actor_2d: RigidBody2D
var support_2d: RigidBody2D
var actor_3d: RigidBody3D
var support_3d: RigidBody3D
var enabled: bool = false
var force_n := Vector3(1400.0, 0.0, 0.0)
var torque_nm := Vector3(0.0, 0.0, 18.0)
var applied_ticks: int = 0
var applied_seconds: float = 0.0
const PPM: float = 64.0

static func canvas(value: Vector3) -> Vector2:
	return Vector2(value.x, -value.y) * PPM

static func canonical(value: Vector2) -> Vector3:
	return Vector3(value.x / PPM, -value.y / PPM, 0.0)

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	if not is_instance_valid(actor_2d) or not is_instance_valid(support_2d) or not is_instance_valid(actor_3d) or not is_instance_valid(support_3d):
		enabled = false
		return
	var a2: Vector3 = canonical(actor_2d.global_position)
	var point2: Vector3 = canonical(support_2d.global_position) + Vector3(0.0, 0.5, 0.0)
	var reaction2: Vector3 = -torque_nm - (a2 - point2).cross(force_n)
	actor_2d.apply_central_force(canvas(force_n))
	actor_2d.apply_torque(-torque_nm.z * PPM * PPM)
	support_2d.apply_force(canvas(-force_n), canvas(point2) - support_2d.global_position)
	support_2d.apply_torque(-reaction2.z * PPM * PPM)
	var a3: Vector3 = actor_3d.global_position
	var point3: Vector3 = support_3d.global_position + Vector3(0.0, 0.5, 0.0)
	var reaction3: Vector3 = -torque_nm - (a3 - point3).cross(force_n)
	actor_3d.apply_central_force(force_n)
	actor_3d.apply_torque(torque_nm)
	support_3d.apply_force(-force_n, point3 - support_3d.global_position)
	support_3d.apply_torque(reaction3)
	applied_ticks += 1
	applied_seconds += delta
