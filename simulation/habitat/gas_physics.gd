extends RefCounted
## Calorically perfect, well-mixed ideal gas compartments. SI throughout.
## Nozzle/choked flow: NASA Glenn mass flow choking; R: NIST CODATA 2022.
const R: float = 8.31446261815324
const SPECIES: Dictionary = {
	"O2": {"cv": 20.7861565454, "kg_mol": 0.0319988},
	"N2": {"cv": 20.7861565454, "kg_mol": 0.0280134},
	"CO2": {"cv": 28.8, "kg_mol": 0.0440095},
	"H2O": {"cv": 25.3, "kg_mol": 0.01801528},
	"Ar": {"cv": 12.4716939272, "kg_mol": 0.039948}
}

static func total_mol(gases: Dictionary) -> float:
	var result: float = 0.0
	for name in gases:
		result += float(gases[name])
	return result

static func capacity_j_k(gases: Dictionary) -> float:
	var result: float = 0.0
	for name in gases:
		result += float(gases[name]) * float(SPECIES[name].cv)
	return result

static func mass_kg(gases: Dictionary) -> float:
	var result: float = 0.0
	for name in gases:
		result += float(gases[name]) * float(SPECIES[name].kg_mol)
	return result

static func refresh(c: Dictionary) -> void:
	var capacity: float = capacity_j_k(c.gas_mol)
	if capacity > 0.0:
		c.temperature_k = float(c.energy_j) / capacity
	c.pressure_pa = total_mol(c.gas_mol) * R * float(c.temperature_k) / float(c.volume_m3)
	c.oxygen_partial_pa = float(c.gas_mol.get("O2", 0.0)) * R * float(c.temperature_k) / float(c.volume_m3)

static func initialise(c: Dictionary) -> Dictionary:
	var result: Dictionary = c.duplicate(true)
	result.energy_j = capacity_j_k(result.gas_mol) * float(result.temperature_k)
	result.generation = 0
	result.radiation_sv_s = 0.0
	result.fire_w = 0.0
	refresh(result)
	return result

static func flow_mol_s(upstream: Dictionary, downstream_pressure_pa: float, area_m2: float, discharge_coefficient: float = 0.62) -> float:
	var n: float = total_mol(upstream.gas_mol)
	var pressure: float = float(upstream.pressure_pa)
	if n <= 0.0 or area_m2 <= 0.0 or pressure <= downstream_pressure_pa or pressure <= 0.0:
		return 0.0
	var temperature: float = float(upstream.temperature_k)
	var cv: float = capacity_j_k(upstream.gas_mol) / n
	var gamma: float = (cv + R) / cv
	var molar_mass: float = mass_kg(upstream.gas_mol) / n
	var r_specific: float = R / molar_mass
	var ratio: float = clampf(downstream_pressure_pa / pressure, 0.0, 1.0)
	var critical: float = pow(2.0 / (gamma + 1.0), gamma / (gamma - 1.0))
	var factor: float
	if ratio <= critical:
		factor = sqrt(gamma / (r_specific * temperature)) * pow(2.0 / (gamma + 1.0), (gamma + 1.0) / (2.0 * (gamma - 1.0)))
	else:
		factor = sqrt(maxf(0.0, 2.0 * gamma / ((gamma - 1.0) * r_specific * temperature) * (pow(ratio, 2.0 / gamma) - pow(ratio, (gamma + 1.0) / gamma))))
	return discharge_coefficient * area_m2 * pressure * factor / molar_mass

static func _pressure_after(c: Dictionary, mixture: Dictionary, dn: float, enthalpy_mol: float, receive: bool) -> float:
	var next_gases: Dictionary = c.gas_mol.duplicate()
	var sign_value: float = 1.0 if receive else -1.0
	for species in mixture:
		next_gases[species] = maxf(0.0, float(next_gases.get(species, 0.0)) + sign_value * dn * float(mixture[species]))
	var cv: float = capacity_j_k(next_gases)
	if cv <= 0.0:
		return 0.0
	var energy: float = float(c.energy_j) + sign_value * dn * enthalpy_mol
	return total_mol(next_gases) * R * energy / (cv * float(c.volume_m3))

static func transfer(a: Dictionary, b: Dictionary, requested_mol: float, pressure_bound: bool = true) -> Dictionary:
	var n: float = total_mol(a.gas_mol)
	var moved: Dictionary = {"mol": 0.0, "mass_kg": 0.0, "energy_j": 0.0, "species_mol": {}}
	if n <= 0.0 or requested_mol <= 0.0:
		return moved
	var mixture: Dictionary = {}
	for species in a.gas_mol:
		mixture[species] = float(a.gas_mol[species]) / n
	var cp: float = capacity_j_k(a.gas_mol) / n + R
	var h: float = cp * float(a.temperature_k)
	# Positive source gas and internal energy, even with very large ports/dt.
	var dn: float = minf(requested_mol, minf(0.1 * n, 0.25 * float(a.energy_j) / h))
	if not b.is_empty() and pressure_bound and _pressure_after(a, mixture, dn, h, false) < _pressure_after(b, mixture, dn, h, true):
		var lo: float = 0.0
		var hi: float = dn
		for iteration in range(32):
			var mid: float = (lo + hi) * 0.5
			if _pressure_after(a, mixture, mid, h, false) >= _pressure_after(b, mixture, mid, h, true):
				lo = mid
			else:
				hi = mid
		dn = lo
	if dn <= 0.0:
		return moved
	for species in mixture:
		var amount: float = dn * float(mixture[species])
		a.gas_mol[species] = maxf(0.0, float(a.gas_mol[species]) - amount)
		if not b.is_empty():
			b.gas_mol[species] = float(b.gas_mol.get(species, 0.0)) + amount
		moved.species_mol[species] = amount
		moved.mass_kg += amount * float(SPECIES[species].kg_mol)
	moved.mol = dn
	moved.energy_j = dn * h
	a.energy_j -= float(moved.energy_j)
	if not b.is_empty():
		b.energy_j += float(moved.energy_j)
		refresh(b)
	refresh(a)
	return moved

static func energy_exchange(capacity_a: float, temperature_a: float, capacity_b: float, temperature_b: float, conductance_w_k: float, dt_s: float) -> float:
	if capacity_a <= 0.0 or capacity_b <= 0.0 or conductance_w_k <= 0.0 or dt_s <= 0.0:
		return 0.0
	# Exact solution for a pair of finite constant heat capacities.
	# The harmonic form avoids overflowing Ca*Cb for large valid capacities.
	var reduced_capacity: float = 1.0 / (1.0 / capacity_a + 1.0 / capacity_b)
	return (temperature_a - temperature_b) * reduced_capacity * (1.0 - exp(-conductance_w_k * dt_s / reduced_capacity))
