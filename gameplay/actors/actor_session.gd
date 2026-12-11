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
	if int(value.get("schema_version", 1)) != 1:
		return false
	var fuel: float = float(value.get("propellant_ns", propellant_ns))
	var injury: float = float(value.get("damage", damage))
	if not is_finite(fuel) or fuel < 0.0 or not is_finite(injury) or injury < 0.0:
		return false
	var profile_id: String = str(value.get("profile_id", "salvager"))
	if not profile_id in Profiles.available():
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
	vehicle_id = str(value.get("vehicle_id", ""))
	last_sequence = -1
	last_tick = -1
	command = {"move": Vector3.ZERO, "rotate": Vector3.ZERO}
	return true
