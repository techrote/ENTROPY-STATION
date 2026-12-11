extends RefCounted
## ES-HABITAT-003 infrastructure authority. Engine-independent data; no bodies/nodes.
const Gas = preload("res://simulation/habitat/gas_physics.gd")
const VERSION: int = 1
const STEP_S: float = 0.1
const CONTROL_S: float = 0.5
const MAX_STEPS_PER_CALL: int = 2000
const GROUPS: Array = ["circuits", "power_links", "machines", "reservoirs", "pipes", "thermal_nodes", "thermal_links", "fires", "radiation_sources", "structures", "gas_sources", "batteries"]
var state: Dictionary = {}
var _events: Array = []
var _force_requests: Array = []
var _event_sequence: int = 0

func _init() -> void:
	_reset()

func _reset() -> void:
	state = {"schema_version": VERSION, "graph_id": "", "generation": 0, "tick": 0, "time_s": 0.0,
		"pending_s": 0.0, "control_elapsed_s": 0.0, "compartments": {}, "connections": {},
		"last_sequences": {}, "metrics": {"physical_steps": 0, "control_steps": 0, "gas_transfers": 0, "dormant_links_skipped": 0, "machine_updates": 0},
		"ledger": {"external_mass_in_kg": 0.0, "external_mass_out_kg": 0.0, "external_energy_in_j": 0.0, "external_energy_out_j": 0.0,
			"electrical_generated_j": 0.0, "electrical_consumed_j": 0.0, "mechanical_work_out_j": 0.0, "radiated_heat_j": 0.0,
			"battery_charge_j": 0.0, "battery_discharge_j": 0.0, "combustion_heat_j": 0.0,
			"gas_external_in_mol": {}, "gas_external_out_mol": {}, "initial_mass_kg": 0.0, "initial_energy_j": 0.0}}
	for group in GROUPS:
		state[group] = {}
	_events.clear()
	_force_requests.clear()
	_event_sequence = 0

static func _finite_tree(value: Variant) -> bool:
	if value is float:
		return is_finite(value)
	if value is Dictionary:
		for key in value:
			# Native dictionary property assignment can create StringName keys;
			# they serialize as ordinary JSON member names, not engine handles.
			if not (key is String or key is StringName) or not _finite_tree(value[key]):
				return false
		return true
	if value is Array:
		for entry in value:
			if not _finite_tree(entry):
				return false
		return true
	return value == null or value is String or value is bool or value is int

static func _number(row: Dictionary, key: String, minimum: float, exclusive: bool = false) -> bool:
	var value = row.get(key)
	if not (value is float or value is int) or not is_finite(float(value)):
		return false
	return float(value) > minimum if exclusive else float(value) >= minimum

static func _valid_gas(gases: Variant) -> bool:
	if not gases is Dictionary or gases.is_empty():
		return false
	for species in gases:
		if not Gas.SPECIES.has(species) or not _number(gases, str(species), 0.0):
			return false
	return true

func load_graph(graph: Dictionary) -> Dictionary:
	var errors: Array = []
	if not _finite_tree(graph) or not _number(graph, "schema_version", 1.0) or float(graph.schema_version) != 1.0:
		return {"ok": false, "errors": ["invalid graph version or nonfinite/non-JSON input"]}
	if str(graph.get("graph_id", "")).is_empty() or not graph.get("compartments") is Array or not graph.get("connections") is Array:
		return {"ok": false, "errors": ["graph identity/arrays required"]}
	var rooms: Dictionary = {}
	var links: Dictionary = {}
	for raw in graph.compartments:
		if not raw is Dictionary:
			errors.append("invalid compartment")
			continue
		var id: String = str(raw.get("id", ""))
		if id.is_empty() or id == "vacuum" or rooms.has(id) or not _number(raw, "volume_m3", 0.0, true) or not _number(raw, "temperature_k", 0.0, true) or not _valid_gas(raw.get("gas_mol")):
			errors.append("invalid compartment: " + id)
			continue
		var initialised: Dictionary = Gas.initialise(raw)
		if not _finite_tree(initialised) or (Gas.total_mol(raw.gas_mol) > 0.0 and float(initialised.temperature_k) <= 0.0):
			errors.append("overflow/underflow in derived compartment state: " + id)
			continue
		rooms[id] = initialised
	for raw in graph.connections:
		if not raw is Dictionary:
			errors.append("invalid connection")
			continue
		var id: String = str(raw.get("id", ""))
		var a: String = str(raw.get("a", ""))
		var b: String = str(raw.get("b", ""))
		if id.is_empty() or links.has(id) or rooms.has(id) or not rooms.has(a) or (not rooms.has(b) and b != "vacuum") or a == b or not _number(raw, "area_m2", 0.0) or not _number(raw, "open_fraction", 0.0) or float(raw.open_fraction) > 1.0:
			errors.append("invalid connection: " + id)
			continue
		links[id] = raw.duplicate(true)
		links[id].generation = 0
		links[id].flow_model = "compressible_orifice"
		links[id].discharge_coefficient = 0.62
		links[id].last_flow_mol_s = 0.0
	if rooms.is_empty():
		errors.append("empty habitat")
	var total_energy: float = 0.0
	var total_mass: float = 0.0
	for c in rooms.values():
		total_energy += float(c.energy_j)
		total_mass += Gas.mass_kg(c.gas_mol)
	if not is_finite(total_energy) or not is_finite(total_mass):
		errors.append("overflow in aggregate compartment mass/energy")
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	_reset()
	state.graph_id = graph.graph_id
	state.compartments = rooms
	state.connections = links
	_rebase_ledger()
	return {"ok": true, "generation": state.generation, "errors": []}

func configure_infrastructure(spec: Dictionary) -> Dictionary:
	if state.graph_id == "" or not _finite_tree(spec) or int(spec.get("schema_version", 1)) != VERSION:
		return {"ok": false, "errors": ["load a valid graph before infrastructure"]}
	# Configuration is an initial-content operation, never an unaccounted mid-game refill.
	if int(state.tick) != 0 or int(state.generation) != 0:
		return {"ok": false, "errors": ["configuration is locked after simulation or commands"]}
	var candidate: Dictionary = {}
	var ids: Dictionary = {}
	for id in state.compartments:
		ids[id] = true
	for id in state.connections:
		ids[id] = true
	var errors: Array = []
	for group in GROUPS:
		candidate[group] = {}
		if not spec.get(group, []) is Array:
			errors.append(group + " must be an array")
			continue
		for raw in spec.get(group, []):
			if not raw is Dictionary:
				errors.append(group + " entry must be dictionary")
				continue
			var id: String = str(raw.get("id", ""))
			if id.is_empty() or ids.has(id):
				errors.append("duplicate/empty infrastructure id " + id)
				continue
			ids[id] = true
			candidate[group][id] = raw.duplicate(true)
			candidate[group][id].generation = 0
	for group in GROUPS:
		for id in candidate[group]:
			var row: Dictionary = candidate[group][id]
			_defaults(group, row)
			_validate_component(group, row, candidate, errors)
	if not _finite_tree(candidate):
		errors.append("nonfinite derived infrastructure state")
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	# Validate aggregate extensive quantities before replacing live state. Finite
	# JSON scalars do not imply finite products such as mass*Cp*temperature.
	var prospective_energy: float = 0.0
	var prospective_mass: float = 0.0
	for room in state.compartments.values():
		prospective_energy += float(room.energy_j)
		prospective_mass += Gas.mass_kg(room.gas_mol)
	for machine_row in candidate.machines.values():
		prospective_energy += float(machine_row.heat_capacity_j_k) * float(machine_row.temperature_k)
		var maximum_input: float = float(machine_row.demand_w) + float(machine_row.generation_w) / float(machine_row.generator_efficiency)
		if not is_finite(maximum_input) or not is_finite(maximum_input * STEP_S / float(machine_row.heat_capacity_j_k)):
			return {"ok": false, "errors": ["unrepresentable machine energy rate"]}
	for thermal_node in candidate.thermal_nodes.values():
		prospective_energy += float(thermal_node.heat_capacity_j_k) * float(thermal_node.temperature_k)
	for reservoir in candidate.reservoirs.values():
		prospective_mass += float(reservoir.mass_kg)
		prospective_energy += float(reservoir.mass_kg) * float(reservoir.specific_heat_j_kg_k) * float(reservoir.temperature_k)
	for source in candidate.gas_sources.values():
		prospective_mass += Gas.mass_kg(source.gas_mol)
		prospective_energy += float(source.energy_j)
	for battery in candidate.batteries.values():
		prospective_energy += float(battery.energy_j)
	for fire in candidate.fires.values():
		prospective_mass += float(fire.fuel_kg)
	if not is_finite(prospective_energy) or not is_finite(prospective_mass):
		return {"ok": false, "errors": ["nonfinite total mass/energy"]}
	for group in GROUPS:
		state[group] = candidate[group]
	_rebase_ledger()
	_update_power()
	_radiation()
	return {"ok": true, "generation": state.generation, "errors": []}

func _defaults(group: String, row: Dictionary) -> void:
	var defaults: Dictionary = {}
	match group:
		"circuits":
			defaults = {"breaker_closed": true, "tripped": false, "capacity_w": 10000.0, "voltage_v": 48.0}
		"power_links":
			defaults = {"closed": true}
		"machines":
			defaults = {"kind": "", "compartment_id": "", "circuit_id": "", "enabled": true, "damaged": false, "tripped": false, "demand_w": 0.0, "generation_w": 0.0,
				"heat_capacity_j_k": 10000.0, "temperature_k": 293.15, "heat_fraction": 1.0, "generator_efficiency": 0.9,
				"ambient_conductance_w_k": 2.0, "trip_temperature_k": 390.0, "reset_temperature_k": 330.0,
				"coolant_conductance_w_k": 0.0, "coolant_reservoir_id": "", "coolant_pump_id": "",
				"flow_mol_s": 0.0, "target_pressure_pa": 90000.0, "priority": 5, "delivered_w": 0.0, "output_w": 0.0,
				"power_fraction": 0.0, "operating_state": "off", "gas_source_id": "", "target_compartment_id": ""}
		"reservoirs":
			defaults = {"mass_kg": 0.0, "capacity_kg": 100.0, "temperature_k": 293.15, "specific_heat_j_kg_k": 4180.0, "radiator_w_k": 0.0, "sink_temperature_k": 250.0}
		"pipes":
			defaults = {"open_fraction": 1.0, "flow_kg_s": 0.0, "leak_kg_s": 0.0, "damaged": false, "pump_id": ""}
		"thermal_nodes":
			defaults = {"heat_capacity_j_k": 1000000.0, "temperature_k": 293.15}
		"thermal_links":
			defaults = {"conductance_w_k": 1.0}
		"fires":
			defaults = {"fuel_kg": 0.0, "burn_kg_s": 0.0002, "heat_j_kg": 32750000.0, "ignited": false, "minimum_oxygen_pa": 4000.0, "last_heat_w": 0.0}
		"radiation_sources":
			defaults = {"unshielded_sv_s": 0.0, "shielding_optical_depth": 0.0, "enabled": true}
		"structures":
			defaults = {"integrity": 1.0, "failure_temperature_k": 700.0, "damage_per_k_s": 0.000001, "breach_area_m2": 0.001}
		"gas_sources":
			defaults = {"volume_m3": 10.0, "temperature_k": 293.15, "gas_mol": {"O2": 0.0, "N2": 0.0}}
		"batteries":
			defaults = {"energy_j": 0.0, "capacity_j": 100000.0, "max_charge_w": 200.0, "max_discharge_w": 200.0, "output_w": 0.0, "input_w": 0.0}
	for key in defaults:
		if not row.has(key):
			row[key] = defaults[key]
	if group == "gas_sources" and _valid_gas(row.gas_mol) and _number(row, "temperature_k", 0.0, true) and _number(row, "volume_m3", 0.0, true):
		row.energy_j = Gas.capacity_j_k(row.gas_mol) * float(row.temperature_k)
		Gas.refresh(row)

func _validate_component(group: String, row: Dictionary, all: Dictionary, errors: Array) -> void:
	var valid: bool = true
	var positive: Array = []
	var nonnegative: Array = []
	match group:
		"circuits":
			positive = ["capacity_w", "voltage_v"]
			valid = row.breaker_closed is bool and row.tripped is bool
		"power_links":
			valid = all.circuits.has(row.get("a", "")) and all.circuits.has(row.get("b", "")) and row.a != row.b and row.closed is bool
		"machines":
			valid = state.compartments.has(row.get("compartment_id", "")) and all.circuits.has(row.get("circuit_id", "")) and str(row.get("kind", "")) in ["generator", "pump", "ventilator", "heater", "load", "scrubber"]
			positive = ["heat_capacity_j_k", "temperature_k", "trip_temperature_k", "reset_temperature_k", "generator_efficiency"]
			nonnegative = ["demand_w", "generation_w", "heat_fraction", "ambient_conductance_w_k", "coolant_conductance_w_k", "flow_mol_s", "target_pressure_pa", "delivered_w", "output_w", "power_fraction"]
			valid = valid and float(row.power_fraction) <= 1.0 and float(row.heat_fraction) <= 1.0 and float(row.generator_efficiency) <= 1.0 and float(row.reset_temperature_k) < float(row.trip_temperature_k)
			for key in ["enabled", "damaged", "tripped"]:
				valid = valid and row[key] is bool
			if row.coolant_reservoir_id != "":
				valid = valid and all.reservoirs.has(row.coolant_reservoir_id)
			if row.coolant_pump_id != "":
				valid = valid and all.machines.has(row.coolant_pump_id)
			if row.kind == "ventilator":
				valid = valid and all.gas_sources.has(row.gas_source_id) and state.compartments.has(row.target_compartment_id)
		"reservoirs":
			positive = ["capacity_kg", "temperature_k", "specific_heat_j_kg_k", "sink_temperature_k"]
			nonnegative = ["mass_kg", "radiator_w_k"]
			valid = float(row.mass_kg) <= float(row.capacity_kg)
		"pipes":
			valid = all.reservoirs.has(row.get("a", "")) and (row.get("b", "") == "vacuum" or all.reservoirs.has(row.get("b", ""))) and row.get("a", "") != row.get("b", "") and row.damaged is bool
			nonnegative = ["open_fraction", "flow_kg_s", "leak_kg_s"]
			valid = valid and float(row.open_fraction) <= 1.0 and (row.pump_id == "" or all.machines.has(row.pump_id))
		"thermal_nodes":
			valid = state.compartments.has(row.get("compartment_id", ""))
			positive = ["heat_capacity_j_k", "temperature_k"]
		"thermal_links":
			valid = (state.compartments.has(row.get("a", "")) or all.machines.has(row.get("a", "")) or all.reservoirs.has(row.get("a", "")) or all.thermal_nodes.has(row.get("a", ""))) and (state.compartments.has(row.get("b", "")) or all.machines.has(row.get("b", "")) or all.reservoirs.has(row.get("b", "")) or all.thermal_nodes.has(row.get("b", ""))) and row.get("a", "") != row.get("b", "")
			nonnegative = ["conductance_w_k"]
		"fires":
			valid = state.compartments.has(row.get("compartment_id", "")) and row.ignited is bool
			positive = ["heat_j_kg", "minimum_oxygen_pa"]
			nonnegative = ["fuel_kg", "burn_kg_s", "last_heat_w"]
		"radiation_sources":
			valid = state.compartments.has(row.get("compartment_id", "")) and row.enabled is bool
			nonnegative = ["unshielded_sv_s", "shielding_optical_depth"]
		"structures":
			valid = state.compartments.has(row.get("compartment_id", "")) and state.connections.has(row.get("connection_id", ""))
			nonnegative = ["integrity", "damage_per_k_s", "breach_area_m2"]
			positive = ["failure_temperature_k"]
			valid = valid and float(row.integrity) <= 1.0
		"gas_sources":
			valid = _valid_gas(row.gas_mol)
			positive = ["temperature_k", "volume_m3"]
		"batteries":
			valid = all.circuits.has(row.get("circuit_id", ""))
			positive = ["capacity_j"]
			nonnegative = ["energy_j", "max_charge_w", "max_discharge_w", "output_w", "input_w"]
			valid = valid and float(row.energy_j) <= float(row.capacity_j)
	for key in positive:
		valid = valid and _number(row, str(key), 0.0, true)
	for key in nonnegative:
		valid = valid and _number(row, str(key), 0.0)
	if not valid:
		errors.append("invalid " + group + ": " + str(row.id))

func _rebase_ledger() -> void:
	var total: Dictionary = totals()
	state.ledger.initial_mass_kg = total.mass_kg
	state.ledger.initial_energy_j = total.energy_j

func totals() -> Dictionary:
	var mass: float = 0.0
	var energy: float = 0.0
	var gases: Dictionary = {}
	for group in ["compartments", "gas_sources"]:
		for row in _ordered_values(state[group]):
			mass += Gas.mass_kg(row.gas_mol)
			energy += float(row.energy_j)
			for species in row.gas_mol:
				gases[species] = float(gases.get(species, 0.0)) + float(row.gas_mol[species])
	for row in _ordered_values(state.machines):
		energy += float(row.heat_capacity_j_k) * float(row.temperature_k)
	for row in _ordered_values(state.thermal_nodes):
		energy += float(row.heat_capacity_j_k) * float(row.temperature_k)
	for row in _ordered_values(state.reservoirs):
		mass += float(row.mass_kg)
		energy += float(row.mass_kg) * float(row.specific_heat_j_kg_k) * float(row.temperature_k)
	for row in _ordered_values(state.fires):
		mass += float(row.fuel_kg)
	for row in _ordered_values(state.batteries):
		energy += float(row.energy_j)
	return {"mass_kg": mass, "energy_j": energy, "gas_mol": gases}

func balance() -> Dictionary:
	var total: Dictionary = totals()
	var ledger: Dictionary = state.ledger
	return {"mass_residual_kg": float(total.mass_kg) - (float(ledger.initial_mass_kg) + float(ledger.external_mass_in_kg) - float(ledger.external_mass_out_kg)),
		"energy_residual_j": float(total.energy_j) - (float(ledger.initial_energy_j) + float(ledger.external_energy_in_j) - float(ledger.external_energy_out_j)),
		"totals": total, "ledger": ledger.duplicate(true)}

func snapshot() -> Dictionary:
	var result: Dictionary = state.duplicate(true)
	result.event_sequence = _event_sequence
	return result

func restore(saved: Dictionary) -> Dictionary:
	if not _finite_tree(saved) or int(saved.get("schema_version", -1)) != VERSION:
		return {"ok": false, "errors": ["invalid snapshot version or nonfinite data"]}
	# Additive v1 migration: old snapshots had no separate finite solid nodes.
	# Preserve their physical state; never retrofit wall mass/energy on load.
	saved = saved.duplicate(true)
	if not saved.has("thermal_nodes"):
		saved["thermal_nodes"] = {}
	for key in state:
		if not saved.has(key) or typeof(saved[key]) != typeof(state[key]) and not (saved[key] is float and state[key] is int):
			return {"ok": false, "errors": ["missing or incompatible snapshot field " + str(key)]}
	# Validate full structural config using a disposable authority, then validate dynamic values.
	var graph: Dictionary = {"schema_version": 1, "graph_id": saved.graph_id, "compartments": [], "connections": []}
	for row in saved.compartments.values():
		if not row is Dictionary:
			return {"ok": false, "errors": ["invalid compartment snapshot"]}
		graph.compartments.append(row.duplicate(true))
	for row in saved.connections.values():
		if not row is Dictionary:
			return {"ok": false, "errors": ["invalid connection snapshot"]}
		graph.connections.append(row.duplicate(true))
	var probe = get_script().new()
	var graph_receipt: Dictionary = probe.load_graph(graph)
	if not graph_receipt.ok:
		return graph_receipt
	var spec: Dictionary = {"schema_version": VERSION}
	for group in GROUPS:
		spec[group] = saved[group].values()
	var config_receipt: Dictionary = probe.configure_infrastructure(spec)
	if not config_receipt.ok:
		return config_receipt
	for group in ["compartments", "gas_sources"]:
		for id in saved[group]:
			var row: Dictionary = saved[group][id]
			if str(row.get("id", "")) != str(id) or not _number(row, "energy_j", 0.0) or not _number(row, "generation", 0.0) or float(row.generation) != floor(float(row.generation)):
				return {"ok": false, "errors": ["invalid snapshot identity/energy"]}
			var expected: float = Gas.capacity_j_k(row.gas_mol) * float(row.temperature_k)
			if absf(expected - float(row.energy_j)) > maxf(1e-6, absf(expected) * 1e-10):
				return {"ok": false, "errors": ["inconsistent gas energy"]}
	for group in GROUPS + ["connections"]:
		for id in saved[group]:
			if str(saved[group][id].get("id", "")) != str(id) or not _number(saved[group][id], "generation", 0.0) or float(saved[group][id].generation) != floor(float(saved[group][id].generation)):
				return {"ok": false, "errors": ["key/id mismatch"]}
	for key in ["generation", "tick", "time_s", "pending_s", "control_elapsed_s"]:
		if not _number(saved, key, 0.0):
			return {"ok": false, "errors": ["invalid snapshot clock"]}
	for key in state.ledger:
		if not saved.ledger.has(key) or (not saved.ledger[key] is Dictionary and not _number(saved.ledger, str(key), 0.0)):
			return {"ok": false, "errors": ["invalid ledger"]}
	for key in ["generation", "tick"]:
		if float(saved[key]) != floor(float(saved[key])):
			return {"ok": false, "errors": ["fractional generation/tick"]}
	for source in saved.last_sequences:
		if not _number(saved.last_sequences, str(source), 0.0) or float(saved.last_sequences[source]) != floor(float(saved.last_sequences[source])):
			return {"ok": false, "errors": ["invalid sequence watermark"]}
	if float(saved.control_elapsed_s) >= CONTROL_S + 1e-9:
		return {"ok": false, "errors": ["invalid scheduler phase"]}
	for link in saved.connections.values():
		if not str(link.get("flow_model", "")) in ["compressible_orifice", "linear_conductance"] or not _number(link, "discharge_coefficient", 0.0) or float(link.discharge_coefficient) > 1.0:
			return {"ok": false, "errors": ["invalid connection model"]}
		if link.flow_model == "linear_conductance" and not _number(link, "conductance_mol_s_pa", 0.0):
			return {"ok": false, "errors": ["invalid conductance"]}
	for key in state.metrics:
		if not _number(saved.metrics, str(key), 0.0) or float(saved.metrics[key]) != floor(float(saved.metrics[key])):
			return {"ok": false, "errors": ["invalid metric counter"]}
	for direction in ["in", "out"]:
		var entries = saved.ledger["gas_external_" + direction + "_mol"]
		if not entries is Dictionary:
			return {"ok": false, "errors": ["invalid gas ledger"]}
		for species in entries:
			if not Gas.SPECIES.has(species) or not _number(entries, str(species), 0.0):
				return {"ok": false, "errors": ["invalid gas species ledger"]}
	if not _number(saved, "event_sequence", 0.0) or float(saved.event_sequence) != floor(float(saved.event_sequence)):
		return {"ok": false, "errors": ["invalid event sequence"]}
	if absf(float(saved.time_s) - float(saved.tick) * STEP_S) > maxf(1e-6, float(saved.time_s) * 1e-9):
		return {"ok": false, "errors": ["clock and tick disagree"]}
	for m in saved.machines.values():
		if float(m.delivered_w) > float(m.demand_w) + 1e-8 or float(m.output_w) > float(m.generation_w) + 1e-8:
			return {"ok": false, "errors": ["power exceeds component rating"]}
		if (not m.enabled or m.damaged or m.tripped) and (float(m.delivered_w) > 0.0 or float(m.output_w) > 0.0):
			return {"ok": false, "errors": ["isolated machine claims power"]}
	var until_control: float = maxf(0.0, CONTROL_S - float(saved.control_elapsed_s) - STEP_S)
	for battery in saved.batteries.values():
		if float(battery.output_w) > float(battery.max_discharge_w) + 1e-8 or float(battery.input_w) > float(battery.max_charge_w) + 1e-8:
			return {"ok": false, "errors": ["battery rate exceeds rating"]}
		if float(battery.output_w) * until_control > float(battery.energy_j) + 1e-6 or float(battery.input_w) * until_control > float(battery.capacity_j) - float(battery.energy_j) + 1e-6:
			return {"ok": false, "errors": ["battery dispatch overcommits stored energy"]}
	probe.state = saved.duplicate(true)
	var saved_balance: Dictionary = probe.balance()
	if absf(float(saved_balance.mass_residual_kg)) > 1e-6 or absf(float(saved_balance.energy_residual_j)) > maxf(0.01, float(saved.ledger.initial_energy_j) * 1e-9):
		return {"ok": false, "errors": ["snapshot conservation ledger mismatch"]}
	state = saved.duplicate(true)
	state.generation = int(state.generation)
	state.tick = int(state.tick)
	state.schema_version = VERSION
	_event_sequence = int(saved.get("event_sequence", 0))
	state.erase("event_sequence")
	_events.clear()
	_force_requests.clear()
	_canonicalise_fire_output()
	_radiation()
	# Derived quantities are always recomputed.
	for group in ["compartments", "gas_sources"]:
		for row in _ordered_values(state[group]):
			Gas.refresh(row)
	return {"ok": true, "generation": state.generation, "errors": []}

func compartment(id: String) -> Dictionary:
	if not state.compartments.has(id):
		return {}
	var result: Dictionary = state.compartments[id].duplicate(true)
	result.generation = state.generation
	return result

func machine(id: String) -> Dictionary:
	if not state.machines.has(id):
		return {}
	var result: Dictionary = state.machines[id].duplicate(true)
	result.generation = state.generation
	return result

func _emit(kind: String, id: String, payload: Dictionary) -> void:
	_event_sequence += 1
	_events.append({"schema_version": VERSION, "tick": state.tick * 6, "sequence": _event_sequence, "graph_id": state.graph_id, "entity_id": id, "generation": state.generation, "event_type": kind, "payload": payload.duplicate(true)})
	if _events.size() > 512:
		_events.pop_front()

func take_events() -> Array:
	var result: Array = _events.duplicate(true)
	_events.clear()
	return result

func take_force_requests() -> Array:
	var result: Array = _force_requests.duplicate(true)
	_force_requests.clear()
	return result

func command(request: Dictionary) -> Dictionary:
	if not _finite_tree(request):
		return _reject("nonfinite/non-JSON command")
	var source: String = str(request.get("source_id", "operator"))
	if not _number(request, "sequence", 0.0) or float(request.sequence) != floor(float(request.sequence)) or not _number(request, "expected_generation", 0.0) or float(request.expected_generation) != floor(float(request.expected_generation)):
		return _reject("integer sequence and generation required")
	var sequence: int = int(request.sequence)
	if sequence < 0 or sequence <= int(state.last_sequences.get(source, -1)):
		return _reject("duplicate or stale sequence")
	if int(request.get("expected_generation", -1)) != int(state.generation):
		return _reject("stale generation")
	var id: String = str(request.get("target_id", ""))
	var action: String = str(request.get("action", ""))
	var row: Dictionary = {}
	match action:
		"set_connection":
			if not state.connections.has(id) or not _number(request, "open_fraction", 0.0) or float(request.open_fraction) > 1.0:
				return _reject("invalid connection or opening")
			row = state.connections[id]
			row.open_fraction = float(request.open_fraction)
		"set_flow_model":
			if not state.connections.has(id) or not str(request.get("model", "")) in ["compressible_orifice", "linear_conductance"]:
				return _reject("invalid flow model")
			if request.model == "linear_conductance" and not _number(request, "conductance_mol_s_pa", 0.0):
				return _reject("missing conductance")
			row = state.connections[id]
			row.flow_model = request.model
			row.conductance_mol_s_pa = float(request.get("conductance_mol_s_pa", 0.0))
		"set_ventilator_target":
			if not state.machines.has(id) or state.machines[id].kind != "ventilator" or not state.compartments.has(request.get("target_compartment_id", "")):
				return _reject("invalid ventilator or destination")
			row = state.machines[id]
			row.target_compartment_id = request.target_compartment_id
		"set_machine", "repair_machine":
			if not state.machines.has(id):
				return _reject("unknown machine")
			row = state.machines[id]
			if action == "repair_machine":
				if not row.damaged:
					return _reject("machine does not need replacement")
				row.damaged = false
			else:
				if not request.get("enabled") is bool:
					return _reject("enabled must be boolean")
				row.enabled = request.enabled
		"reset_machine":
			if not state.machines.has(id) or float(state.machines[id].temperature_k) > float(state.machines[id].reset_temperature_k):
				return _reject("machine unavailable or too hot to reset")
			row = state.machines[id]
			row.tripped = false
		"set_breaker":
			if not state.circuits.has(id) or not request.get("closed") is bool:
				return _reject("invalid breaker")
			if request.closed:
				for m in _ordered_values(state.machines):
					if m.circuit_id == id and m.enabled and (m.tripped or float(m.temperature_k) >= float(m.reset_temperature_k)):
						return _reject("thermal interlock: cool and reset machine")
			row = state.circuits[id]
			row.breaker_closed = request.closed
			if request.closed:
				row.tripped = false
		"set_power_link":
			if not state.power_links.has(id) or not request.get("closed") is bool:
				return _reject("invalid electrical switch")
			row = state.power_links[id]
			row.closed = request.closed
		"repair_pipe":
			if not state.pipes.has(id) or not state.pipes[id].damaged:
				return _reject("pipe not damaged")
			row = state.pipes[id]
			row.damaged = false
		"set_valve":
			if not state.pipes.has(id) or not _number(request, "open_fraction", 0.0) or float(request.open_fraction) > 1.0:
				return _reject("invalid valve")
			row = state.pipes[id]
			row.open_fraction = float(request.open_fraction)
		"repair_structure":
			if not state.structures.has(id) or float(state.structures[id].integrity) >= 1.0:
				return _reject("structure not damaged")
			row = state.structures[id]
			row.integrity = 1.0
			var link: Dictionary = state.connections[row.connection_id]
			link.open_fraction = 0.0
			link.generation += 1
		"set_shielding":
			if not state.radiation_sources.has(id) or not _number(request, "optical_depth", 0.0):
				return _reject("invalid shielding")
			row = state.radiation_sources[id]
			row.shielding_optical_depth = float(request.optical_depth)
			_radiation()
		"inject_gas", "consume_gas":
			if not state.compartments.has(id) or not _valid_gas(request.get("species_mol")):
				return _reject("invalid gas transaction")
			row = state.compartments[id]
			var gases: Dictionary = request.species_mol
			var temperature: float = float(request.get("temperature_k", row.temperature_k))
			if not is_finite(temperature) or temperature <= 0.0:
				return _reject("invalid injection temperature")
			var energy: float = (Gas.capacity_j_k(gases) + Gas.total_mol(gases) * Gas.R) * (temperature if action == "inject_gas" else float(row.temperature_k))
			if not is_finite(energy) or not is_finite(Gas.mass_kg(gases)):
				return _reject("unrepresentable gas mass/enthalpy")
			if action == "consume_gas":
				for species in gases:
					if float(row.gas_mol.get(species, 0.0)) < float(gases[species]):
						return _reject("insufficient gas")
				if energy >= float(row.energy_j):
					return _reject("insufficient thermal energy")
			var sign_value: float = 1.0 if action == "inject_gas" else -1.0
			if not is_finite(float(row.energy_j) + sign_value * energy):
				return _reject("unrepresentable resulting gas energy")
			for species in gases:
				if not is_finite(float(row.gas_mol.get(species, 0.0)) + sign_value * float(gases[species])):
					return _reject("unrepresentable resulting gas quantity")
			for species in gases:
				row.gas_mol[species] = float(row.gas_mol.get(species, 0.0)) + sign_value * float(gases[species])
			row.energy_j += sign_value * energy
			_external_gas(gases, energy, action == "inject_gas")
			Gas.refresh(row)
		"refill_coolant":
			if not state.reservoirs.has(id) or not _number(request, "mass_kg", 0.0, true) or not _number(request, "temperature_k", 0.0, true):
				return _reject("invalid coolant refill")
			row = state.reservoirs[id]
			if float(row.mass_kg) + float(request.mass_kg) > float(row.capacity_kg):
				return _reject("reservoir capacity")
			var old_energy: float = float(row.mass_kg) * float(row.specific_heat_j_kg_k) * float(row.temperature_k)
			var added: float = float(request.mass_kg) * float(row.specific_heat_j_kg_k) * float(request.temperature_k)
			if not is_finite(added) or not is_finite(old_energy + added):
				return _reject("unrepresentable coolant energy")
			row.mass_kg += float(request.mass_kg)
			row.temperature_k = (old_energy + added) / (float(row.mass_kg) * float(row.specific_heat_j_kg_k))
			state.ledger.external_mass_in_kg += float(request.mass_kg)
			state.ledger.external_energy_in_j += added
		"extinguish":
			if not state.fires.has(id):
				return _reject("unknown fire")
			row = state.fires[id]
			row.ignited = false
		_:
			return _reject("unknown infrastructure command")
	state.last_sequences[source] = sequence
	state.generation += 1
	if not row.is_empty():
		row.generation += 1
	_update_power()
	_emit("infrastructure_command", id, {"action": action, "source_id": source, "command_sequence": sequence})
	return {"ok": true, "reason": "", "generation": state.generation, "sequence": sequence, "tick": state.tick * 6}

func _reject(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "generation": state.generation, "tick": state.tick * 6}

func advance(delta_s: float) -> Dictionary:
	if not is_finite(delta_s) or delta_s < 0.0 or delta_s > 86400.0 or state.graph_id == "":
		return _reject("invalid elapsed time or unloaded graph")
	state.pending_s += delta_s
	var steps: int = 0
	while float(state.pending_s) + 1e-10 >= STEP_S and steps < MAX_STEPS_PER_CALL:
		_step(STEP_S)
		state.pending_s = maxf(0.0, float(state.pending_s) - STEP_S)
		steps += 1
	return {"ok": true, "steps": steps, "simulated_s": steps * STEP_S, "pending_s": state.pending_s, "caught_up": float(state.pending_s) < STEP_S, "generation": state.generation}

func _step(dt: float) -> void:
	state.tick += 1
	state.time_s += dt
	state.metrics.physical_steps += 1
	state.control_elapsed_s += dt
	if float(state.control_elapsed_s) + 1e-10 >= CONTROL_S:
		state.control_elapsed_s = maxf(0.0, float(state.control_elapsed_s) - CONTROL_S)
		state.metrics.control_steps += 1
		_trip_hazards()
		_update_power()
		# Radiation source geometry and shielding are static between validated
		# config/restore/shielding commands; those paths refresh its derived field.
	_gas_step(dt)
	_electrical_energy(dt)
	_fluid_step(dt)
	_machine_step(dt)
	_thermal_step(dt)
	_fire_step(dt)
	_structure_step(dt)

func _sorted_ids(rows: Dictionary) -> Array:
	var ids: Array = rows.keys()
	ids.sort()
	return ids

func _ordered_values(rows: Dictionary) -> Array:
	var result: Array = []
	for id in _sorted_ids(rows):
		result.append(rows[id])
	return result

func _gas_step(dt: float) -> void:
	for id in _sorted_ids(state.connections):
		var link: Dictionary = state.connections[id]
		link.last_flow_mol_s = 0.0
		if float(link.open_fraction) <= 0.0 or float(link.area_m2) <= 0.0:
			state.metrics.dormant_links_skipped += 1
			continue
		var a: Dictionary = state.compartments[link.a]
		var b: Dictionary = {} if link.b == "vacuum" else state.compartments[link.b]
		if not b.is_empty() and float(b.pressure_pa) > float(a.pressure_pa):
			var swap: Dictionary = a
			a = b
			b = swap
		var downstream: float = 0.0 if b.is_empty() else float(b.pressure_pa)
		var difference: float = float(a.pressure_pa) - downstream
		if difference <= 0.000001:
			state.metrics.dormant_links_skipped += 1
			continue
		var rate: float
		if link.flow_model == "linear_conductance":
			rate = float(link.get("conductance_mol_s_pa", 0.0)) * difference * float(link.open_fraction)
		else:
			rate = Gas.flow_mol_s(a, downstream, float(link.area_m2) * float(link.open_fraction), float(link.discharge_coefficient))
		var moved: Dictionary = Gas.transfer(a, b, rate * dt)
		link.last_flow_mol_s = float(moved.mol) / dt * (1.0 if a.id == link.a else -1.0)
		if float(moved.mol) > 0.0:
			state.metrics.gas_transfers += 1
		if b.is_empty():
			_external_gas(moved.species_mol, float(moved.energy_j), false)
		if difference > 1000.0 and float(moved.mass_kg) > 0.0001:
			# Magnitude estimate only; physical owner resolves aperture direction/shape and bodies.
			var payload: Dictionary = {"connection_id": id,
				"from_compartment_id": a.id, "to_compartment_id": "vacuum" if b.is_empty() else b.id,
				"pressure_delta_pa": difference, "mass_flow_kg_s": float(moved.mass_kg) / dt,
				"pressure_force_bound_n": difference * float(link.area_m2) * float(link.open_fraction), "duration_s": dt,
				"physics_authority": "mission_001"}
			_event_sequence += 1
			_force_requests.append({"schema_version": VERSION, "tick": state.tick * 6, "sequence": _event_sequence,
				"generation": state.generation, "graph_id": state.graph_id, "event_type": "pressure_flow_request", "payload": payload})
			if _force_requests.size() > 512:
				_force_requests.pop_front()

func _external_gas(gases: Dictionary, energy: float, incoming: bool) -> void:
	var direction: String = "in" if incoming else "out"
	var ledger: Dictionary = state.ledger
	ledger["external_mass_" + direction + "_kg"] += Gas.mass_kg(gases)
	ledger["external_energy_" + direction + "_j"] += energy
	var entries: Dictionary = ledger["gas_external_" + direction + "_mol"]
	for species in gases:
		entries[species] = float(entries.get(species, 0.0)) + float(gases[species])

func _components() -> Array:
	var groups: Array = []
	var seen: Dictionary = {}
	for id in _sorted_ids(state.circuits):
		if seen.has(id) or not state.circuits[id].breaker_closed:
			continue
		var group: Array = []
		var queue: Array = [id]
		seen[id] = true
		while not queue.is_empty():
			var node: String = str(queue.pop_front())
			group.append(node)
			for link in _ordered_values(state.power_links):
				if not link.closed:
					continue
				var neighbor: String = str(link.b) if link.a == node else (str(link.a) if link.b == node else "")
				if neighbor != "" and not seen.has(neighbor) and state.circuits[neighbor].breaker_closed:
					seen[neighbor] = true
					queue.append(neighbor)
		groups.append(group)
	return groups

func _update_power() -> void:
	# Bounded two-pass isolation: a tripped node is removed before allocations are committed.
	for attempt in range(2):
		for m in _ordered_values(state.machines):
			m.delivered_w = 0.0
			m.output_w = 0.0
			m.power_fraction = 0.0
			m.operating_state = "damaged" if m.damaged else ("tripped" if m.tripped else "off")
		for battery in _ordered_values(state.batteries):
			battery.output_w = 0.0
			battery.input_w = 0.0
		var tripped: bool = false
		for group in _components():
			var generators: Array = []
			var loads: Array = []
			var batteries: Array = []
			var available: float = 0.0
			for id in _sorted_ids(state.machines):
				var m: Dictionary = state.machines[id]
				if not group.has(m.circuit_id) or not m.enabled or m.damaged or m.tripped:
					continue
				if m.kind == "generator":
					generators.append(m)
					available += float(m.generation_w)
				else:
					loads.append(m)
			loads.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.priority) < int(b.priority) if int(a.priority) != int(b.priority) else str(a.id) < str(b.id))
			var generation_capacity: float = available
			for id in _sorted_ids(state.batteries):
				var battery: Dictionary = state.batteries[id]
				if group.has(battery.circuit_id):
					batteries.append(battery)
					available += minf(float(battery.max_discharge_w), float(battery.energy_j) / CONTROL_S)
			var used: float = 0.0
			var local_load: Dictionary = {}
			for m in loads:
				var allocation: float = minf(float(m.demand_w), maxf(0.0, available - used))
				used += allocation
				m.delivered_w = allocation
				m.power_fraction = allocation / float(m.demand_w) if float(m.demand_w) > 0.0 else 1.0
				m.operating_state = "running" if float(m.power_fraction) >= 0.99 else ("brownout" if allocation > 0.0 else "unpowered")
				local_load[m.circuit_id] = float(local_load.get(m.circuit_id, 0.0)) + allocation
			for circuit_id in local_load:
				if float(local_load[circuit_id]) > float(state.circuits[circuit_id].capacity_w) + 1e-6:
					state.circuits[circuit_id].breaker_closed = false
					state.circuits[circuit_id].tripped = true
					state.circuits[circuit_id].generation += 1
					state.generation += 1
					tripped = true
					_emit("breaker_trip", str(circuit_id), {"cause": "overload", "load_w": local_load[circuit_id]})
			var deficit: float = maxf(0.0, used - generation_capacity)
			for battery in batteries:
				battery.output_w = minf(deficit, minf(float(battery.max_discharge_w), float(battery.energy_j) / CONTROL_S))
				deficit -= float(battery.output_w)
			var spare: float = maxf(0.0, generation_capacity - used)
			var charging: float = 0.0
			for battery in batteries:
				battery.input_w = minf(spare, minf(float(battery.max_charge_w), (float(battery.capacity_j) - float(battery.energy_j)) / CONTROL_S))
				spare -= float(battery.input_w)
				charging += float(battery.input_w)
			var generated: float = minf(used, generation_capacity) + charging
			for generator in generators:
				generator.output_w = minf(generated, float(generator.generation_w))
				generated -= float(generator.output_w)
				generator.operating_state = "running" if float(generator.output_w) > 0.0 else "idle"
		if not tripped:
			break

func _electrical_energy(dt: float) -> void:
	for battery in _ordered_values(state.batteries):
		var discharged: float = minf(float(battery.energy_j), float(battery.output_w) * dt)
		var charged: float = minf(float(battery.capacity_j) - float(battery.energy_j), float(battery.input_w) * dt)
		battery.energy_j += charged - discharged
		state.ledger.battery_charge_j += charged
		state.ledger.battery_discharge_j += discharged
	for m in _ordered_values(state.machines):
		if m.kind == "generator":
			var output: float = float(m.output_w) * dt
			var input: float = output / float(m.generator_efficiency)
			var waste: float = input - output
			m.temperature_k += waste / float(m.heat_capacity_j_k)
			state.ledger.external_energy_in_j += input
			state.ledger.electrical_generated_j += output
		else:
			var input: float = float(m.delivered_w) * dt
			var heat: float = input * float(m.heat_fraction)
			var work: float = input - heat
			m.temperature_k += heat / float(m.heat_capacity_j_k)
			state.ledger.electrical_consumed_j += input
			state.ledger.mechanical_work_out_j += work
			state.ledger.external_energy_out_j += work

func _trip_hazards() -> void:
	for m in _ordered_values(state.machines):
		if not m.tripped and float(m.temperature_k) >= float(m.trip_temperature_k):
			m.tripped = true
			m.generation += 1
			state.generation += 1
			var circuit: Dictionary = state.circuits[m.circuit_id]
			circuit.breaker_closed = false
			circuit.tripped = true
			_emit("thermal_trip", str(m.id), {"temperature_k": m.temperature_k, "circuit_id": m.circuit_id})

func _fluid_step(dt: float) -> void:
	for id in _sorted_ids(state.pipes):
		var pipe: Dictionary = state.pipes[id]
		var source: Dictionary = state.reservoirs[pipe.a]
		var pump_fraction: float = 1.0 if pipe.pump_id == "" else float(state.machines[pipe.pump_id].power_fraction)
		var requested: float = float(pipe.flow_kg_s) * float(pipe.open_fraction) * pump_fraction * dt
		if pipe.b != "vacuum" and requested > 0.0:
			var target: Dictionary = state.reservoirs[pipe.b]
			var amount: float = minf(requested, minf(float(source.mass_kg), float(target.capacity_kg) - float(target.mass_kg)))
			var energy: float = amount * float(source.specific_heat_j_kg_k) * float(source.temperature_k)
			var old_energy: float = float(target.mass_kg) * float(target.specific_heat_j_kg_k) * float(target.temperature_k)
			source.mass_kg -= amount
			target.mass_kg += amount
			if float(target.mass_kg) > 0.0:
				target.temperature_k = (old_energy + energy) / (float(target.mass_kg) * float(target.specific_heat_j_kg_k))
		if pipe.b == "vacuum" or pipe.damaged:
			var leak_rate: float = float(pipe.leak_kg_s) if pipe.damaged else 0.0
			if pipe.b == "vacuum":
				leak_rate += float(pipe.flow_kg_s) * pump_fraction
			var leaked: float = minf(float(source.mass_kg), leak_rate * float(pipe.open_fraction) * dt)
			source.mass_kg -= leaked
			state.ledger.external_mass_out_kg += leaked
			state.ledger.external_energy_out_j += leaked * float(source.specific_heat_j_kg_k) * float(source.temperature_k)

func _machine_step(dt: float) -> void:
	for m in _ordered_values(state.machines):
		if float(m.delivered_w) <= 0.0 and float(m.output_w) <= 0.0 and absf(float(m.temperature_k) - float(state.compartments[m.compartment_id].temperature_k)) < 1e-6:
			continue
		state.metrics.machine_updates += 1
		_exchange_nodes(str(m.id), str(m.compartment_id), float(m.ambient_conductance_w_k), dt)
		if m.coolant_reservoir_id != "" and m.coolant_pump_id != "":
			var reservoir: Dictionary = state.reservoirs[m.coolant_reservoir_id]
			var fill_fraction: float = minf(1.0, float(reservoir.mass_kg) / maxf(0.001, float(reservoir.capacity_kg) * 0.2))
			var pump: Dictionary = state.machines[m.coolant_pump_id]
			_exchange_nodes(str(m.id), str(m.coolant_reservoir_id), float(m.coolant_conductance_w_k) * fill_fraction * float(pump.power_fraction), dt)
		if m.kind == "ventilator" and float(m.power_fraction) > 0.0:
			var target: Dictionary = state.compartments[m.target_compartment_id]
			var source: Dictionary = state.gas_sources[m.gas_source_id]
			if float(target.pressure_pa) < float(m.target_pressure_pa) and float(source.pressure_pa) > float(target.pressure_pa):
				var requested: float = float(m.flow_mol_s) * float(m.power_fraction) * dt
				# Setpoint cap avoids inflation far past setpoint in a small destination.
				var cp: float = Gas.capacity_j_k(source.gas_mol) / maxf(1e-30, Gas.total_mol(source.gas_mol)) + Gas.R
				var target_n: float = Gas.total_mol(target.gas_mol)
				var target_cv: float = Gas.capacity_j_k(target.gas_mol) / target_n if target_n > 0.0 else cp - Gas.R
				var dp_dn: float = Gas.R * float(source.temperature_k) * cp / target_cv / float(target.volume_m3)
				requested = minf(requested, maxf(0.0, float(m.target_pressure_pa) - float(target.pressure_pa)) / maxf(1e-30, dp_dn))
				Gas.transfer(source, target, requested)
		if m.kind == "scrubber" and float(m.power_fraction) > 0.0:
			var room: Dictionary = state.compartments[m.compartment_id]
			var amount: float = minf(float(room.gas_mol.get("CO2", 0.0)), float(m.get("scrub_mol_s", 0.01)) * float(m.power_fraction) * dt)
			var capacity: float = float(m.get("scrub_capacity_mol", 0.0))
			amount = minf(amount, capacity)
			if amount > 0.0:
				m.scrub_capacity_mol -= amount
				var energy: float = amount * float(Gas.SPECIES.CO2.cv) * float(room.temperature_k)
				room.gas_mol.CO2 -= amount
				room.energy_j -= energy
				_external_gas({"CO2": amount}, energy, false)
				Gas.refresh(room)

func _node(id: String) -> Dictionary:
	if state.compartments.has(id):
		var c: Dictionary = state.compartments[id]
		return {"capacity": Gas.capacity_j_k(c.gas_mol), "temperature": float(c.temperature_k), "kind": "gas", "row": c}
	if state.machines.has(id):
		var m: Dictionary = state.machines[id]
		return {"capacity": float(m.heat_capacity_j_k), "temperature": float(m.temperature_k), "kind": "solid", "row": m}
	if state.thermal_nodes.has(id):
		var solid: Dictionary = state.thermal_nodes[id]
		return {"capacity": float(solid.heat_capacity_j_k), "temperature": float(solid.temperature_k), "kind": "solid", "row": solid}
	var r: Dictionary = state.reservoirs[id]
	return {"capacity": float(r.mass_kg) * float(r.specific_heat_j_kg_k), "temperature": float(r.temperature_k), "kind": "liquid", "row": r}

func _add_heat(node: Dictionary, energy: float) -> void:
	if float(node.capacity) <= 0.0:
		return
	var row: Dictionary = node.row
	if node.kind == "gas":
		row.energy_j += energy
		Gas.refresh(row)
	else:
		row.temperature_k += energy / float(node.capacity)

func _exchange_nodes(a_id: String, b_id: String, conductance: float, dt: float) -> void:
	var a: Dictionary = _node(a_id)
	var b: Dictionary = _node(b_id)
	var heat: float = Gas.energy_exchange(float(a.capacity), float(a.temperature), float(b.capacity), float(b.temperature), conductance, dt)
	_add_heat(a, -heat)
	_add_heat(b, heat)

func _thermal_step(dt: float) -> void:
	for id in _sorted_ids(state.thermal_links):
		var link: Dictionary = state.thermal_links[id]
		_exchange_nodes(str(link.a), str(link.b), float(link.conductance_w_k), dt)
	for r in _ordered_values(state.reservoirs):
		var capacity: float = float(r.mass_kg) * float(r.specific_heat_j_kg_k)
		if capacity <= 0.0 or float(r.radiator_w_k) <= 0.0:
			continue
		# Linearised radiator to declared external bath; signed external ledger.
		var heat: float = (float(r.temperature_k) - float(r.sink_temperature_k)) * capacity * (1.0 - exp(-float(r.radiator_w_k) * dt / capacity))
		r.temperature_k -= heat / capacity
		if heat >= 0.0:
			state.ledger.external_energy_out_j += heat
			state.ledger.radiated_heat_j += heat
		else:
			state.ledger.external_energy_in_j -= heat

func _fire_step(dt: float) -> void:
	# Fire definitions are persistent and include extinguished sources. Reset
	# their rooms before summing contributors, without touching unrelated rooms.
	# Initial load and restore canonicalise all room outputs once.
	for fire in _ordered_values(state.fires):
		state.compartments[fire.compartment_id].fire_w = 0.0
	for fire in _ordered_values(state.fires):
		fire.last_heat_w = 0.0
		if not fire.ignited or float(fire.fuel_kg) <= 0.0:
			continue
		var c: Dictionary = state.compartments[fire.compartment_id]
		if float(c.oxygen_partial_pa) <= float(fire.minimum_oxygen_pa):
			fire.ignited = false
			_emit("fire_extinguished", str(fire.id), {"cause": "oxygen_starvation"})
			continue
		# Representative carbonaceous fuel: C(s) + O2 -> CO2.
		var carbon_kg_mol: float = float(Gas.SPECIES.CO2.kg_mol) - float(Gas.SPECIES.O2.kg_mol)
		var oxygen_factor: float = clampf((float(c.oxygen_partial_pa) - float(fire.minimum_oxygen_pa)) / 16000.0, 0.0, 1.0)
		var fuel: float = minf(float(fire.fuel_kg), float(fire.burn_kg_s) * oxygen_factor * dt)
		fuel = minf(fuel, float(c.gas_mol.get("O2", 0.0)) * carbon_kg_mol * 0.1)
		var reacted: float = fuel / carbon_kg_mol
		fire.fuel_kg -= fuel
		c.gas_mol.O2 = float(c.gas_mol.get("O2", 0.0)) - reacted
		c.gas_mol.CO2 = float(c.gas_mol.get("CO2", 0.0)) + reacted
		var heat: float = fuel * float(fire.heat_j_kg)
		c.energy_j += heat
		state.ledger.external_energy_in_j += heat
		state.ledger.combustion_heat_j += heat
		fire.last_heat_w = heat / dt
		c.fire_w += float(fire.last_heat_w)
		Gas.refresh(c)

func _canonicalise_fire_output() -> void:
	# Saved derived room values are never trusted, even in rooms without fires.
	# last_heat_w is the previous completed interval and may remain nonzero
	# immediately after an extinguish command, until the next physical step.
	for c in _ordered_values(state.compartments):
		c.fire_w = 0.0
	for fire in _ordered_values(state.fires):
		state.compartments[fire.compartment_id].fire_w += float(fire.last_heat_w)

func _radiation() -> void:
	for c in _ordered_values(state.compartments):
		c.radiation_sv_s = 0.0
	for source in _ordered_values(state.radiation_sources):
		if source.enabled:
			state.compartments[source.compartment_id].radiation_sv_s += float(source.unshielded_sv_s) * exp(-float(source.shielding_optical_depth))

func _structure_step(dt: float) -> void:
	for structure in _ordered_values(state.structures):
		var c: Dictionary = state.compartments[structure.compartment_id]
		var excess: float = maxf(0.0, float(c.temperature_k) - float(structure.failure_temperature_k))
		var previous: float = float(structure.integrity)
		structure.integrity = maxf(0.0, previous - excess * float(structure.damage_per_k_s) * dt)
		if previous > 0.0 and float(structure.integrity) <= 0.0:
			var link: Dictionary = state.connections[structure.connection_id]
			link.area_m2 = maxf(float(link.area_m2), float(structure.breach_area_m2))
			link.open_fraction = 1.0
			state.generation += 1
			_emit("structural_breach", str(structure.id), {"connection_id": structure.connection_id, "temperature_k": c.temperature_k})
