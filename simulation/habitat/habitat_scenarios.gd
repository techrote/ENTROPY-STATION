extends RefCounted
## Original demonstrator content; labels are provisional, not final canonical lore.

static func demo_infrastructure(roles: Dictionary) -> Dictionary:
	return {
		"schema_version": 1,
		"circuits": [
			{"id": "anchorage:service_bus", "capacity_w": 4000.0, "voltage_v": 48.0, "breaker_closed": false},
			{"id": "anchorage:reserve_bus", "capacity_w": 800.0, "voltage_v": 48.0, "breaker_closed": true}
		],
		"power_links": [
			{"id": "anchorage:bus_tie", "a": "anchorage:service_bus", "b": "anchorage:reserve_bus", "closed": false}
		],
		"machines": [
			{"id": "anchorage:generator", "kind": "generator", "compartment_id": roles.switchroom,
				"circuit_id": "anchorage:service_bus", "generation_w": 3000.0, "generator_efficiency": 0.45,
				"heat_capacity_j_k": 6000.0, "temperature_k": 316.0, "trip_temperature_k": 365.0, "reset_temperature_k": 335.0,
				"damaged": true, "ambient_conductance_w_k": 8.0, "coolant_conductance_w_k": 120.0,
				"coolant_reservoir_id": "anchorage:coolant_reservoir", "coolant_pump_id": "anchorage:coolant_pump"},
			{"id": "anchorage:coolant_pump", "kind": "pump", "compartment_id": roles.coolant_gallery,
				"circuit_id": "anchorage:service_bus", "demand_w": 180.0, "priority": 0,
				"heat_fraction": 0.6, "heat_capacity_j_k": 5000.0, "ambient_conductance_w_k": 10.0},
			{"id": "anchorage:ventilator", "kind": "ventilator", "compartment_id": roles.refuge,
				"circuit_id": "anchorage:service_bus", "demand_w": 700.0, "priority": 1,
				"gas_source_id": "anchorage:air_reserve", "target_compartment_id": roles.refuge,
				"flow_mol_s": 500.0, "target_pressure_pa": 88000.0, "heat_capacity_j_k": 20000.0,
				"ambient_conductance_w_k": 18.0, "heat_fraction": 0.3},
			{"id": "anchorage:machine_spindle", "kind": "load", "compartment_id": roles.machine_vault,
				"circuit_id": "anchorage:service_bus", "demand_w": 1200.0, "priority": 4,
				"heat_capacity_j_k": 90000.0, "ambient_conductance_w_k": 50.0, "heat_fraction": 0.5},
			{"id": "anchorage:reserve_lamp", "kind": "load", "compartment_id": roles.service_bypass,
				"circuit_id": "anchorage:reserve_bus", "demand_w": 12.0, "priority": 0, "heat_capacity_j_k": 10000.0}
		],
		"batteries": [{"id": "anchorage:reserve_cell", "circuit_id": "anchorage:reserve_bus",
			"energy_j": 360000.0, "capacity_j": 360000.0, "max_discharge_w": 800.0, "max_charge_w": 200.0}],
		"reservoirs": [{"id": "anchorage:coolant_reservoir", "mass_kg": 45.0, "capacity_kg": 50.0,
			"temperature_k": 290.0, "specific_heat_j_kg_k": 4180.0, "radiator_w_k": 100.0, "sink_temperature_k": 270.0}],
		"pipes": [{"id": "anchorage:coolant_return", "a": "anchorage:coolant_reservoir", "b": "vacuum",
			"flow_kg_s": 0.0, "leak_kg_s": 0.18, "damaged": true, "open_fraction": 1.0, "pump_id": "anchorage:coolant_pump"}],
		"gas_sources": [{"id": "anchorage:air_reserve", "volume_m3": 90.0, "temperature_k": 293.15,
			"gas_mol": {"O2": 12600.0, "N2": 47400.0}}],
		# Finite steel structure: 24 tonnes at representative Cp=500 J/(kg K).
		# 600 m2 effective contact at h=8 W/(m2 K); no fixed-temperature sink.
		"thermal_nodes": [{"id": "anchorage:refuge_hull", "compartment_id": roles.refuge,
			"heat_capacity_j_k": 12000000.0, "temperature_k": 293.15}],
		"thermal_links": [{"id": "anchorage:refuge_hull_contact", "a": roles.refuge,
			"b": "anchorage:refuge_hull", "conductance_w_k": 4800.0}],
		"fires": [{"id": "anchorage:scar_smoulder", "compartment_id": roles.scar,
			"fuel_kg": 0.5, "burn_kg_s": 0.0005, "ignited": true}],
		"radiation_sources": [{"id": "anchorage:vault_source", "compartment_id": roles.machine_vault,
			"unshielded_sv_s": 0.000008, "shielding_optical_depth": 1.0}],
		"structures": [{"id": "anchorage:scar_structure", "compartment_id": roles.scar,
			"connection_id": "anchorage:scar_breach", "integrity": 0.2, "breach_area_m2": 0.002}]
	}

static func diagnostic_scenario() -> Dictionary:
	# Small exact test/laboratory fixture independent of procedural generation.
	var roles: Dictionary = {}
	for name in ["dock", "vestibule", "workshop", "switchroom", "coolant_gallery", "archive", "machine_vault", "refuge", "service_bypass", "scar"]:
		roles[name] = "anchorage:" + name
	var rooms: Array = []
	for name in roles:
		var pressure: float = 100000.0 if name not in ["archive", "machine_vault", "scar"] else 4000.0
		var temperature: float = 293.15
		var n: float = pressure * 70.0 / (8.31446261815324 * temperature)
		rooms.append({"id": roles[name], "volume_m3": 70.0, "temperature_k": temperature, "gas_mol": {"O2": n * 0.21, "N2": n * 0.79}})
	var graph: Dictionary = {"schema_version": 1, "graph_id": "anchorage:diagnostic", "compartments": rooms,
		"connections": [{"id": "anchorage:scar_breach", "a": roles.scar, "b": "vacuum", "area_m2": 0.002, "open_fraction": 1.0}]}
	var infrastructure: Dictionary = demo_infrastructure(roles)
	# Keep the small scientific fixture comparable to the first published trace.
	infrastructure.machines[2].target_compartment_id = roles.archive
	infrastructure.machines[2].flow_mol_s = 35.0
	infrastructure.gas_sources[0].volume_m3 = 18.0
	infrastructure.gas_sources[0].gas_mol = {"O2": 2520.0, "N2": 9480.0}
	infrastructure.thermal_nodes = []
	infrastructure.thermal_links = []
	return {"roles": roles, "graph": graph, "infrastructure": infrastructure}
