extends RefCounted
## Explicit exhibition-only pose source; never a substitute for mission 001 physics.
## External completed snapshots can replace this adapter without changing the compositor.
var entity_id: String = "visual_mock:salvager"
var generation: int = 0
var tick: int = 0
var sequence: int = 0
var position_m := Vector3.ZERO
var velocity_m_s := Vector3.ZERO
var bounds_m := Vector4(-14.0,14.0,-5.5,6.5)
var enabled: bool = true

func enter_environment(manifest: Dictionary) -> void:
	generation += 1
	tick = 0
	velocity_m_s = Vector3.ZERO
	var traversal: Dictionary = manifest.get("traversal", {})
	var bounds: Array = traversal.get("bounds_m", [-14.0,14.0,-5.5,6.5])
	bounds_m = Vector4(float(bounds[0]),float(bounds[1]),float(bounds[2]),float(bounds[3]))
	position_m = Vector3(clampf(-9.0,bounds_m.x,bounds_m.y), float(traversal.get("floor_y_m", -5.5)), 0.0)

func advance(delta: float, movement: Vector3) -> Dictionary:
	tick += 1
	var desired := movement.limit_length(1.0) * 3.0
	velocity_m_s = velocity_m_s.lerp(desired, 1.0 - exp(-9.0 * delta))
	if enabled:
		position_m += velocity_m_s * delta
		position_m.x = clampf(position_m.x, bounds_m.x, bounds_m.y)
		position_m.y = clampf(position_m.y, bounds_m.z, bounds_m.w)
		position_m.z = clampf(position_m.z, -5.0, 5.0)
	return snapshot()

func snapshot() -> Dictionary:
	sequence += 1
	return {"schema_version":1,"entity_id":entity_id,"sector_id":"visual_exhibition",
		"kind":"presentation_fixture","physics_domain":"none","generation":generation,
		"tick":tick,"sequence":sequence,"pose_m":{"position_xyz":[position_m.x,position_m.y,position_m.z],
		"quaternion_xyzw":[0.0,0.0,0.0,1.0]},"linear_velocity_m_s":[velocity_m_s.x,velocity_m_s.y,velocity_m_s.z],
		"angular_velocity_rad_s":[0.0,0.0,0.0],"mass_kg":0.0,
		"state":{"adapter":"visual_mock","authoritative_physics":false}}

func event(event_type: String, payload: Dictionary, source: String = "") -> Dictionary:
	sequence += 1
	return {"schema_version":1,"tick":tick,"sequence":sequence,
		"entity_id":entity_id if source.is_empty() else source,
		"generation":generation,"event_type":event_type,"payload":payload.duplicate(true),
		"source":"visual_mock"}

