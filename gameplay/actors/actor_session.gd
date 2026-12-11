extends RefCounted
## Shared identity/equipment payload and command fencing; contains no runtime body handles.
const Profiles = preload("res://gameplay/actors/control_profile.gd")
const Motor = preload("res://gameplay/actors/astronaut_motor.gd")
const Tether = preload("res://gameplay/equipment/physical_tether.gd")
var profile: Dictionary = Profiles.make()
var motor = Motor.new()
var tether = Tether.new()
var equipment_ids: Array = ["suit:eva", "suit:boots", "suit:tether"]
var inventory_ids: Array = []
var damage: float = 0.0
var propellant_ns: float = 42000.0
var translation_assist: bool = true
var rotation_assist: bool = true
var boots_armed: bool = false
var vehicle_id: String = ""
var last_sequence: int = -1
var last_tick: int = -1
var rejected_commands: int = 0
var command: Dictionary = {"move": Vector3.ZERO, "rotate": Vector3.ZERO}
var mode: String = "drift"

static func read_vector(value: Variant) -> Variant:
	if value is Vector3:
		return value if value.is_finite() else null
	if value is Array and value.size() == 3:
		for part: Variant in value:
			if not (part is float or part is int) or not is_finite(float(part)):
				return null
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return null

static func read_orientation(value: Variant) -> Variant:
	var q: Quaternion
	if value is Quaternion:
		q = value
	elif value is Array and value.size() == 4:
		for part: Variant in value:
			if not (part is float or part is int) or not is_finite(float(part)):
				return null
		q = Quaternion(float(value[0]), float(value[1]), float(value[2]), float(value[3]))
	else:
		return null
	if not q.is_finite() or absf(q.length_squared() - 1.0) > 0.001:
		return null
	return q.normalized()

static func read_record(record: Dictionary, domain: String) -> Dictionary:
	if str(record.get("physics_domain", "")) != domain or not record.get("pose_m") is Dictionary:
		return {}
	var pose: Dictionary = record.pose_m
	var p: Variant = read_vector(pose.get("position_xyz"))
	var q: Variant = read_orientation(pose.get("quaternion_xyzw"))
	var v: Variant = read_vector(record.get("linear_velocity_m_s"))
	var w: Variant = read_vector(record.get("angular_velocity_rad_s"))
	var mass_value: Variant = record.get("mass_kg", -1.0)
	var generation_value: Variant = record.get("generation", -1)
	if p == null or q == null or v == null or w == null or not (mass_value is int or mass_value is float) or not is_finite(float(mass_value)) or float(mass_value) <= 0.0 or not (generation_value is int or generation_value is float) or not is_finite(float(generation_value)) or float(generation_value) != floorf(float(generation_value)) or generation_value < 0 or float(generation_value) > 9007199254740991.0:
		return {}
	if str(record.get("entity_id", "")).is_empty() or str(record.get("sector_id", "")).is_empty() or not record.get("state", {}) is Dictionary:
		return {}
	if domain == "2d" and (absf(p.z) + absf(v.z) + absf(w.x) + absf(w.y) + absf(q.x) + absf(q.y) > 0.00001):
		return {}
	return {"position": p, "orientation": q, "velocity": v, "spin": w, "mass": float(mass_value)}

func configure(profile_id: String) -> void:
	profile = Profiles.make(profile_id)
	propellant_ns = float(profile.propellant_ns)
	translation_assist = profile_id != "inertial"
	rotation_assist = profile_id != "inertial"
	tether.stiffness_n_m = float(profile.tether_stiffness_n_m)
	tether.damping_ns_m = float(profile.tether_damping_ns_m)
	tether.break_force_n = float(profile.tether_break_n)
	tether.reel_speed_m_s = float(profile.tether_reel_m_s)
	tether.reel_power_w = float(profile.tether_reel_power_w)

func submit(value: Dictionary, generation: int, current_tick: int) -> bool:
	var move: Variant = value.get("move", Vector3.ZERO)
	var rotation: Variant = value.get("rotate", Vector3.ZERO)
	var sequence: Variant = value.get("sequence", -1)
	var tick: Variant = value.get("tick", -1)
	var request_generation: Variant = value.get("generation", -1)
	if not move is Vector3 or not rotation is Vector3 or not move.is_finite() or not rotation.is_finite() or not sequence is int or not tick is int or not request_generation is int:
		rejected_commands += 1
		return false
	if request_generation != generation or sequence <= last_sequence or tick < last_tick or tick < current_tick - 12 or tick > current_tick + 2:
		rejected_commands += 1
		return false
	var reel: Variant = value.get("reel", 0.0)
	if not (reel is int or reel is float) or not is_finite(float(reel)):
		rejected_commands += 1
		return false
	last_sequence = sequence
	last_tick = tick
	command = {"move": move.limit_length(1.0), "rotate": rotation.limit_length(1.0),
		"jump": bool(value.get("jump", false)), "crouch": bool(value.get("crouch", false)),
		"climb": bool(value.get("climb", false)), "brake": bool(value.get("brake", false)),
		"reel": clampf(float(reel), -1.0, 1.0)}
	if bool(value.get("boots_toggle", false)):
		boots_armed = not boots_armed
	if bool(value.get("assist_toggle", false)):
		translation_assist = not translation_assist
		rotation_assist = translation_assist
	return true

func input_at(tick: int) -> Dictionary:
	if tick - last_tick > 12:
		return {"move": Vector3.ZERO, "rotate": Vector3.ZERO, "reel": 0.0}
	return command

func export_state() -> Dictionary:
	return {"schema_version": 1, "profile_id": str(profile.id),
		"equipment_ids": equipment_ids.duplicate(), "inventory_ids": inventory_ids.duplicate(),
		"damage": damage, "propellant_ns": propellant_ns,
		"translation_assist": translation_assist, "rotation_assist": rotation_assist,
		"boots_armed": boots_armed, "vehicle_id": vehicle_id}

func import_state(value: Dictionary) -> bool:
	var version: Variant = value.get("schema_version", 1)
	var fuel_value: Variant = value.get("propellant_ns", propellant_ns)
	var injury_value: Variant = value.get("damage", damage)
	var restored_vehicle: Variant = value.get("vehicle_id", "")
	if not (version is int or version is float) or version != 1 or not (fuel_value is int or fuel_value is float) or not (injury_value is int or injury_value is float) or not restored_vehicle is String:
		return false
	var fuel: float = float(fuel_value)
	var injury: float = float(injury_value)
	if not is_finite(fuel) or fuel < 0.0 or not is_finite(injury) or injury < 0.0:
		return false
	var profile_id: String = str(value.get("profile_id", "salvager"))
	if not Profiles.available().has(profile_id):
		return false
	var equipment: Variant = value.get("equipment_ids", equipment_ids)
	var inventory: Variant = value.get("inventory_ids", inventory_ids)
	if not equipment is Array or not inventory is Array:
		return false
	for reference: Variant in equipment + inventory:
		if not reference is String or reference.is_empty():
			return false
	configure(profile_id)
	propellant_ns = minf(fuel, float(profile.propellant_ns))
	damage = injury
	equipment_ids = equipment.duplicate()
	inventory_ids = inventory.duplicate()
	translation_assist = bool(value.get("translation_assist", true))
	rotation_assist = bool(value.get("rotation_assist", true))
	boots_armed = bool(value.get("boots_armed", false))
	vehicle_id = restored_vehicle
	last_sequence = -1
	last_tick = -1
	command = {"move": Vector3.ZERO, "rotate": Vector3.ZERO}
	return true
