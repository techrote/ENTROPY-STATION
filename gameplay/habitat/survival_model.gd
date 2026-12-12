extends RefCounted
## Game-scale suit and exposure model. Not a medical model.
## Gas amounts are mol; battery/thermal ledger is J; temperatures K; dose Sv.
const VALUES = preload("res://gameplay/habitat/habitat_values.gd")
const PROFILES: Dictionary = {
	"relaxed": {"consumption": 0.35, "injury": 0.25, "description": "Long expeditions; gradual exposure consequences"},
	"standard": {"consumption": 1.0, "injury": 1.0, "description": "Equipment and habitat management"},
	"demanding": {"consumption": 1.25, "injury": 1.5, "description": "Stricter suit and exposure management"}
}
const MAX_OXYGEN_MOL: float = 8.0
const MAX_BATTERY_J: float = 1800000.0
var difficulty: String = "relaxed"
var state: Dictionary = {
	"oxygen_mol": MAX_OXYGEN_MOL, "co2_waste_mol": 0.0, "suit_integrity": 1.0,
	"suit_pressure_pa": 30000.0, "core_temperature_k": 310.15,
	"battery_j": MAX_BATTERY_J, "health": 100.0, "radiation_dose_sv": 0.0,
	"hypoxia_s": 0.0, "elapsed_s": 0.0, "helmet_sealed": true
}
var ledger: Dictionary = {
	"initial_oxygen_mol": MAX_OXYGEN_MOL, "oxygen_added_mol": 0.0,
	"oxygen_metabolized_mol": 0.0, "oxygen_leaked_mol": 0.0,
	"initial_battery_j": MAX_BATTERY_J, "battery_added_j": 0.0,
	"battery_consumed_j": 0.0, "metabolic_heat_j": 0.0,
	"environment_heat_j": 0.0, "control_heat_j": 0.0
}

func set_difficulty(value: String) -> Dictionary:
	if not PROFILES.has(value):
		return VALUES.receipt(false, "Unknown survival profile")
	difficulty = value
	return VALUES.receipt(true)

func advance(delta_s: float, environment: Dictionary, exertion: float = 1.0) -> Dictionary:
	if not is_finite(delta_s) or delta_s < 0.0 or delta_s > 3600.0:
		return VALUES.receipt(false, "Exposure step must be between 0 and 3600 seconds")
	if not is_finite(exertion) or exertion < 0.0 or exertion > 3.0:
		return VALUES.receipt(false, "Invalid exertion")
	for field: String in ["pressure_pa", "oxygen_partial_pa", "radiation_sv_s"]:
		if environment.has(field) and not VALUES.nonnegative(environment[field]):
			return VALUES.receipt(false, "Invalid exposure " + field)
	if environment.has("temperature_k") and (not VALUES.finite_number(environment.temperature_k) or float(environment.temperature_k) <= 0.0):
		return VALUES.receipt(false, "Invalid exposure temperature")
	var remaining: float = delta_s
	while remaining > 0.000000001:
		var dt: float = minf(remaining, 1.0)
		_step(dt, environment, exertion)
		remaining -= dt
	return VALUES.receipt(true, "", {"alive": float(state.health) > 0.0, "warnings": warnings(environment)})

func _step(dt: float, environment: Dictionary, exertion: float) -> void:
	var profile: Dictionary = PROFILES[difficulty]
	var pressure: float = float(environment.get("pressure_pa", 0.0))
	var ambient_k: float = float(environment.get("temperature_k", 250.0))
	var dose_rate: float = float(environment.get("radiation_sv_s", 0.0))
	var consumption: float = float(profile.consumption)
	var injury: float = float(profile.injury)
	var metabolism: float = 0.0006 * maxf(exertion, 0.3) * consumption * dt
	var leaked: float = minf(float(state.oxygen_mol), (1.0 - float(state.suit_integrity)) * 0.004 * maxf(30000.0 - pressure, 0.0) / 30000.0 * dt)
	state.oxygen_mol = float(state.oxygen_mol) - leaked
	ledger.oxygen_leaked_mol = float(ledger.oxygen_leaked_mol) + leaked
	var used: float = minf(float(state.oxygen_mol), metabolism)
	state.oxygen_mol = float(state.oxygen_mol) - used
	state.co2_waste_mol = float(state.co2_waste_mol) + used
	ledger.oxygen_metabolized_mol = float(ledger.oxygen_metabolized_mol) + used
	var oxygen_fraction: float = used / metabolism if metabolism > 0.0 else 1.0
	var oxygen_pressure: float = 30000.0 * float(state.suit_integrity) if float(state.oxygen_mol) > 0.0 else 0.0
	state.suit_pressure_pa = maxf(pressure, oxygen_pressure)
	var pressure_fraction: float = clampf(float(state.suit_pressure_pa) / 25000.0, 0.0, 1.0)
	var supported: float = minf(oxygen_fraction, pressure_fraction)
	if supported < 0.99:
		state.hypoxia_s = float(state.hypoxia_s) + (1.0 - supported) * dt
	else:
		state.hypoxia_s = maxf(float(state.hypoxia_s) - dt * 0.5, 0.0)
	if float(state.hypoxia_s) > 20.0:
		state.health = maxf(float(state.health) - (1.0 - supported) * 0.4 * injury * dt, 0.0)
	var desired_control_w: float = clampf((310.15 - float(state.core_temperature_k)) * 80.0, -180.0, 180.0)
	var requested_power_w: float = 35.0 + absf(desired_control_w) / 2.0
	var energy_j: float = minf(float(state.battery_j), requested_power_w * dt)
	var control_fraction: float = energy_j / (requested_power_w * dt)
	state.battery_j = float(state.battery_j) - energy_j
	ledger.battery_consumed_j = float(ledger.battery_consumed_j) + energy_j
	# Lumped effective exchange: intact suit greatly reduces thermal coupling.
	# Vacuum has no convection; residual coupling represents thermal radiation.
	var coupling_w_k: float = (5.0 + 15.0 * (1.0 - float(state.suit_integrity))) * clampf(pressure / 101325.0, 0.08, 1.5)
	var passive_heat_j: float = (ambient_k - float(state.core_temperature_k)) * coupling_w_k * dt
	var metabolic_heat_j: float = 85.0 * maxf(exertion, 0.3) * dt
	var control_heat_j: float = desired_control_w * control_fraction * dt
	state.core_temperature_k = float(state.core_temperature_k) + (passive_heat_j + metabolic_heat_j + control_heat_j) / 245000.0
	ledger.environment_heat_j = float(ledger.environment_heat_j) + passive_heat_j
	ledger.metabolic_heat_j = float(ledger.metabolic_heat_j) + metabolic_heat_j
	ledger.control_heat_j = float(ledger.control_heat_j) + control_heat_j
	var thermal_excess: float = maxf(307.0 - float(state.core_temperature_k), 0.0) + maxf(float(state.core_temperature_k) - 313.0, 0.0)
	state.health = maxf(float(state.health) - thermal_excess * 0.01 * injury * dt, 0.0)
	# Suit shielding is a declared simple attenuation, not a radiation transport model.
	var received_dose: float = dose_rate * 0.7 * dt
	state.radiation_dose_sv = float(state.radiation_dose_sv) + received_dose
	state.health = maxf(float(state.health) - received_dose * 20.0 * injury, 0.0)
	state.elapsed_s = float(state.elapsed_s) + dt

func warnings(environment: Dictionary) -> Array:
	var result: Array = []
	if float(state.oxygen_mol) < 1.0:
		result.append("Suit oxygen reserve low")
	if float(state.suit_integrity) < 0.7:
		result.append("Suit seal damaged")
	if float(state.battery_j) < 180000.0:
		result.append("Suit battery low")
	if float(environment.get("oxygen_partial_pa", 0.0)) < 16000.0:
		result.append("Ambient atmosphere cannot support an unsealed suit")
	if float(environment.get("radiation_sv_s", 0.0)) > 0.000001:
		result.append("Elevated radiation")
	if float(state.hypoxia_s) > 0.0:
		result.append("Breathing support compromised")
	if float(state.core_temperature_k) < 307.0 or float(state.core_temperature_k) > 313.0:
		result.append("Core temperature outside operational band")
	return result

func refill_oxygen(amount_mol: float) -> Dictionary:
	if not is_finite(amount_mol) or amount_mol <= 0.0 or float(state.oxygen_mol) + amount_mol > MAX_OXYGEN_MOL + 0.00000001:
		return VALUES.receipt(false, "Oxygen fill exceeds suit capacity")
	state.oxygen_mol = float(state.oxygen_mol) + amount_mol
	ledger.oxygen_added_mol = float(ledger.oxygen_added_mol) + amount_mol
	return VALUES.receipt(true)

func replace_battery() -> Dictionary:
	var added: float = MAX_BATTERY_J - float(state.battery_j)
	if added <= 0.0:
		return VALUES.receipt(false, "Battery already full")
	state.battery_j = MAX_BATTERY_J
	ledger.battery_added_j = float(ledger.battery_added_j) + added
	return VALUES.receipt(true, "", {"added_j": added})

func apply_damage(injury: float, seal_damage: float = 0.0) -> Dictionary:
	if not is_finite(injury) or not is_finite(seal_damage) or injury < 0.0 or seal_damage < 0.0:
		return VALUES.receipt(false, "Invalid injury")
	state.health = maxf(float(state.health) - injury, 0.0)
	state.suit_integrity = clampf(float(state.suit_integrity) - seal_damage, 0.0, 1.0)
	return VALUES.receipt(true)

func snapshot() -> Dictionary:
	return {"schema_version": 1, "difficulty": difficulty, "state": state.duplicate(true), "ledger": ledger.duplicate(true)}

func restore(data: Dictionary) -> Dictionary:
	if not VALUES.json_value(data) or data.get("schema_version") != 1 or not PROFILES.has(data.get("difficulty")):
		return VALUES.receipt(false, "Invalid survival snapshot")
	if not data.get("state") is Dictionary or not data.get("ledger") is Dictionary:
		return VALUES.receipt(false, "Incomplete survival snapshot")
	for key: String in state:
		if not data.state.has(key):
			return VALUES.receipt(false, "Missing suit state " + key)
		if key != "helmet_sealed" and not VALUES.nonnegative(data.state[key]):
			return VALUES.receipt(false, "Invalid suit value " + key)
	if data.state.helmet_sealed != true:
		return VALUES.receipt(false, "Open-helmet metabolism is not implemented")
	if float(data.state.oxygen_mol) > MAX_OXYGEN_MOL or float(data.state.battery_j) > MAX_BATTERY_J or float(data.state.suit_integrity) > 1.0 or float(data.state.health) > 100.0 or float(data.state.core_temperature_k) <= 0.0:
		return VALUES.receipt(false, "Suit capacity out of range")
	for key: String in ledger:
		if not data.ledger.has(key) or not VALUES.finite_number(data.ledger[key]):
			return VALUES.receipt(false, "Invalid suit ledger " + key)
		if key not in ["environment_heat_j", "control_heat_j"] and float(data.ledger[key]) < 0.0:
			return VALUES.receipt(false, "Negative suit source/sink ledger " + key)
	if float(data.ledger.initial_oxygen_mol) != MAX_OXYGEN_MOL or float(data.ledger.initial_battery_j) != MAX_BATTERY_J:
		return VALUES.receipt(false, "Suit initial provisioning changed")
	var oxygen_expected: float = float(data.ledger.initial_oxygen_mol) + float(data.ledger.oxygen_added_mol) - float(data.ledger.oxygen_metabolized_mol) - float(data.ledger.oxygen_leaked_mol)
	var energy_expected: float = float(data.ledger.initial_battery_j) + float(data.ledger.battery_added_j) - float(data.ledger.battery_consumed_j)
	if absf(oxygen_expected - float(data.state.oxygen_mol)) > 0.000001 or absf(energy_expected - float(data.state.battery_j)) > 0.001:
		return VALUES.receipt(false, "Suit conservation ledger mismatch")
	if absf(float(data.state.co2_waste_mol) - float(data.ledger.oxygen_metabolized_mol)) > 0.000001:
		return VALUES.receipt(false, "Suit metabolic waste ledger mismatch")
	var heat_j: float = float(data.ledger.metabolic_heat_j) + float(data.ledger.environment_heat_j) + float(data.ledger.control_heat_j)
	if absf((float(data.state.core_temperature_k) - 310.15) * 245000.0 - heat_j) > maxf(0.01, absf(heat_j) * 0.00000001):
		return VALUES.receipt(false, "Suit thermal ledger mismatch")
	state = data.state.duplicate(true)
	ledger = data.ledger.duplicate(true)
	difficulty = data.difficulty
	return VALUES.receipt(true)
