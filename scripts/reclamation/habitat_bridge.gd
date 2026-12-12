extends RefCounted
## One infrastructure authority, selectively recovered from exact ES004.
const Simulation = preload("res://simulation/habitat/habitat_simulation.gd")
const Resources = preload("res://gameplay/construction/resource_account.gd")
const Gas = preload("res://simulation/habitat/gas_physics.gd")
var simulation = Simulation.new()
var inventory = Resources.new()
var sequence: int = 0
var progress: Dictionary = {"secured": false, "deployed": false, "power_restored": false, "salvage_collected": false, "returned": false, "departed": false, "visited_gallery": false, "ground_vehicle_used": false, "discoveries": []}
var last_receipt: Dictionary = {}
var survival_mode: String = "standard"
var gravity_requested: bool = true
var charging_actor: String = ""
var cargo_owner: String = "ship"
var regions: Array = []
var _connection_values: Dictionary = {"main_gate": 0.0, "service_shutter": 0.0}

func initialise() -> Dictionary:
	var mol: float = 12000.0 * 620.0 / (Gas.R * 282.0)
	var graph: Dictionary = {"schema_version": 1, "graph_id": "mooring_loom:district:v1", "compartments": [
		{"id": "gallery", "volume_m3": 620.0, "temperature_k": 282.0, "gas_mol": {"O2": mol * 0.21, "N2": mol * 0.79}}
	], "connections": [
		{"id": "main_gate", "a": "gallery", "b": "vacuum", "area_m2": 2.8, "open_fraction": 0.0},
		{"id": "service_shutter", "a": "gallery", "b": "vacuum", "area_m2": 0.32, "open_fraction": 0.0},
		{"id": "hull_breach", "a": "gallery", "b": "vacuum", "area_m2": 0.001, "open_fraction": 1.0}
	]}
	var result: Dictionary = simulation.load_graph(graph)
	if not result.ok:
		return result
	var infrastructure: Dictionary = {
		"schema_version": 1,
		"circuits": [{"id": "service_bus", "capacity_w": 7000.0, "voltage_v": 120.0, "breaker_closed": true},{"id":"berth_reserve","capacity_w":200.0,"voltage_v":48.0,"breaker_closed":true}],
		"batteries":[{"id":"berth_cell","circuit_id":"berth_reserve","energy_j":2000000.0,"capacity_j":2000000.0,"max_discharge_w":200.0,"max_charge_w":0.0}],
		"machines": [
			{"id":"berth_capture","kind":"load","compartment_id":"gallery","circuit_id":"berth_reserve","demand_w":90.0,"priority":0},
			{"id": "generator", "kind": "generator", "compartment_id": "gallery", "circuit_id": "service_bus", "generation_w": 6000.0, "damaged": true, "generator_efficiency": 0.82, "temperature_k": 299.0, "heat_capacity_j_k": 120000.0, "coolant_conductance_w_k": 180.0, "coolant_reservoir_id": "coolant", "coolant_pump_id": "coolant_pump"},
			{"id": "coolant_pump", "kind": "pump", "compartment_id": "gallery", "circuit_id": "service_bus", "demand_w": 140.0, "priority": 0},
			{"id": "gravity", "kind": "load", "compartment_id": "gallery", "circuit_id": "service_bus", "demand_w": 900.0, "priority": 1},
			{"id": "doors", "kind": "load", "compartment_id": "gallery", "circuit_id": "service_bus", "demand_w": 120.0, "priority": 1},
			{"id": "lift", "kind": "load", "compartment_id": "gallery", "circuit_id": "service_bus", "demand_w": 600.0, "priority": 2},
			{"id": "charger", "kind": "load", "compartment_id": "gallery", "circuit_id": "service_bus", "demand_w": 180.0, "priority": 3, "heat_fraction": 0.15},
			{"id": "lighting", "kind": "load", "compartment_id": "gallery", "circuit_id": "service_bus", "demand_w": 160.0, "priority": 4},
			{"id": "ventilator", "kind": "ventilator", "compartment_id": "gallery", "circuit_id": "service_bus", "demand_w": 1200.0, "priority": 5, "gas_source_id": "air_reserve", "target_compartment_id": "gallery", "flow_mol_s": 220.0, "target_pressure_pa": 65000.0, "heat_fraction": 0.25}
		],
		"reservoirs": [{"id": "coolant", "mass_kg": 50.0, "capacity_kg": 50.0, "temperature_k": 280.0, "radiator_w_k": 160.0, "sink_temperature_k": 270.0}],
		"pipes": [{"id": "coolant_leak", "a": "coolant", "b": "vacuum", "flow_kg_s": 0.0, "leak_kg_s": 0.002, "damaged": true, "pump_id": "coolant_pump"}],
		"gas_sources": [{"id": "air_reserve", "volume_m3": 140.0, "temperature_k": 290.0, "gas_mol": {"O2": 12000.0, "N2": 45000.0}}],
		"thermal_nodes": [{"id": "gallery_hull", "compartment_id": "gallery", "heat_capacity_j_k": 14000000.0, "temperature_k": 282.0}],
		"thermal_links": [{"id": "hull_exchange", "a": "gallery", "b": "gallery_hull", "conductance_w_k": 4400.0}],
		"radiation_sources": [{"id": "archive_isotope", "compartment_id": "gallery", "unshielded_sv_s": 0.000006, "shielding_optical_depth": 2.4}],
		"structures": [{"id": "gallery_hull", "compartment_id": "gallery", "connection_id": "hull_breach", "integrity": 0.93, "breach_area_m2": 0.001}]
	}
	# Infrastructure IDs must be globally unique.
	infrastructure.structures[0].id = "gallery_shell"
	result = simulation.configure_infrastructure(infrastructure)
	if not result.ok:
		return result
	return inventory.setup({"fuse": 1, "sealant": 1, "metal": 2, "coolant_patch": 1})

func command(action: String, id: String, extra: Dictionary = {}) -> Dictionary:
	sequence += 1
	var request: Dictionary = {"source_id": "es007:gameplay", "sequence": sequence, "expected_generation": simulation.state.generation, "action": action, "target_id": id}
	request.merge(extra, true)
	last_receipt = simulation.command(request)
	return last_receipt

func set_completed_opening(id: String, opening: float) -> Dictionary:
	if not _connection_values.has(id) or not is_finite(opening) or opening < 0.0 or opening > 1.0:
		return {"ok": false, "reason": "invalid completed physical aperture"}
	if absf(float(_connection_values[id]) - opening) < 0.00001:
		return {"ok": true, "unchanged": true}
	var result: Dictionary = command("set_connection", id, {"open_fraction": opening})
	if result.ok:
		_connection_values[id] = opening
	return result

func restore_power() -> Dictionary:
	if progress.power_restored:
		return {"ok": false, "reason": "The service bus is already restored."}
	var transaction: String = "mooring_loom:generator_fuse"
	var pay: Dictionary = inventory.preflight({"fuse": 1}, {}, transaction)
	if not pay.ok:
		return pay
	var before: Dictionary = simulation.snapshot()
	var receipt: Dictionary = command("repair_machine", "generator")
	if not receipt.ok:
		return receipt
	pay = inventory.transact({"fuse": 1}, {}, transaction, "Restore the Mooring Loom service generator")
	if not pay.ok:
		simulation.restore(before)
		return pay
	progress.power_restored = true
	progress.discoveries.append("An older power bus is threaded through the later mooring frame.")
	return {"ok": true, "reason": "Service power restored. Lift, doors, gravity, air reserve and charger are responding.", "physical_generation": simulation.state.generation}

func salvage() -> Dictionary:
	if progress.salvage_collected:
		return {"ok": false, "reason": "The archive cradle is empty."}
	var result: Dictionary = inventory.transact({}, {"data_core": 1, "ancient_coupler": 1, "metal": 3}, "mooring_loom:archive_salvage", "Recovered sealed memory and reusable coupler")
	if result.ok:
		progress.salvage_collected = true
		progress.discoveries.append("The recovered memory predates the station's outer hull.")
		result.reason = "Memory spindle and coupler recovered; cargo mass is now carried physically."
	return result

func repair_shell() -> Dictionary:
	var before: Dictionary = simulation.snapshot()
	var pay: Dictionary = inventory.preflight({"sealant": 1}, {}, "mooring_loom:hull_patch")
	if not pay.ok:
		return pay
	var result: Dictionary = command("repair_structure", "gallery_shell")
	if not result.ok:
		return result
	pay = inventory.transact({"sealant": 1}, {}, "mooring_loom:hull_patch", "Seal the gallery shell fracture")
	if not pay.ok:
		simulation.restore(before)
	return pay

func toggle_gravity() -> Dictionary:
	var requested: bool = not gravity_requested
	var result: Dictionary = command("set_machine", "gravity", {"enabled": requested})
	if result.ok:
		gravity_requested = requested
	return result

func advance(delta: float) -> Dictionary:
	return simulation.advance(delta)

func power_fraction(machine_id: String) -> float:
	return float(simulation.machine(machine_id).get("power_fraction", 0.0))

func set_regions(authored: Array) -> void:
	regions=authored.duplicate(true)

func environment_at(position: Vector2) -> Dictionary:
	var inside: bool=false
	var gravity:=Vector2.ZERO
	for region in regions:
		var r: Array=region.get("rect",[])
		if r.size()!=4 or not Rect2(float(r[0]),float(r[1]),float(r[2]),float(r[3])).has_point(position):continue
		inside=str(region.get("kind",""))=="habitat"
		var g: Array=region.get("gravity_mps2",[0.0,0.0])
		var fraction: float=power_fraction(str(region.source_machine)) if region.has("source_machine") else 1.0
		gravity=Vector2(float(g[0]),-float(g[1]))*fraction
	var room: Dictionary=simulation.compartment("gallery")
	return {"inside":inside,"compartment_id":"gallery" if inside else "vacuum","pressure_pa":float(room.get("pressure_pa",0.0)) if inside else 0.0,"temperature_k":float(room.get("temperature_k",282.0)) if inside else 270.0,"radiation_sv_s":float(room.get("radiation_sv_s",0.0)) if inside else 0.0,"gravity_mps2":gravity.length(),"gravity_vector_mps2":gravity}

func snapshot() -> Dictionary:
	return {"simulation": simulation.snapshot(), "inventory": inventory.snapshot(), "progress": progress.duplicate(true), "sequence": sequence, "gravity_requested": gravity_requested, "cargo_owner": cargo_owner, "charging_actor":charging_actor, "survival_mode": survival_mode, "connection_values": _connection_values.duplicate(true)}

func validate_restore(data: Dictionary) -> Dictionary:
	var sim = Simulation.new()
	var result: Dictionary = sim.restore(data.get("simulation", {}))
	if not result.ok:
		return result
	if str(sim.state.graph_id)!="mooring_loom:district:v1":
		return {"ok":false,"reason":"save belongs to a different district topology"}
	for group in ["compartments","connections","circuits","batteries","machines","reservoirs","pipes","gas_sources","thermal_nodes","thermal_links","radiation_sources","structures"]:
		var expected: Array=simulation.state[group].keys();expected.sort()
		var actual: Array=sim.state[group].keys();actual.sort()
		if expected!=actual:return {"ok":false,"reason":"saved district topology does not match this content revision: "+group}
	var resources = Resources.new()
	result = resources.restore(data.get("inventory", {}))
	if not result.ok:
		return result
	if not data.get("progress") is Dictionary or not data.get("gravity_requested") is bool or not str(data.get("survival_mode", "")) in ["relaxed", "standard", "survival"]:
		return {"ok": false, "reason": "invalid gameplay state"}
	for key in progress:
		if not data.progress.has(key):
			return {"ok": false, "reason": "missing persistent progress field"}
		if key != "discoveries" and not data.progress[key] is bool:
			return {"ok": false, "reason": "invalid progress flag"}
	if not data.progress.discoveries is Array:
		return {"ok": false, "reason": "invalid discoveries"}
	if data.progress.salvage_collected != resources.transactions.has("mooring_loom:archive_salvage") or data.progress.power_restored != resources.transactions.has("mooring_loom:generator_fuse"):
		return {"ok": false, "reason": "progress and paid resource receipts disagree"}
	if bool(data.gravity_requested)!=bool(sim.state.machines.gravity.enabled):
		return {"ok":false,"reason":"gravity request and infrastructure state disagree"}
	if not data.get("connection_values") is Dictionary:
		return {"ok":false,"reason":"missing completed pressure aperture receipts"}
	for id in _connection_values:
		if not data.connection_values.has(id) or absf(float(data.connection_values[id])-float(sim.state.connections[id].open_fraction))>0.0001:
			return {"ok":false,"reason":"pressure aperture receipt does not match infrastructure"}
	return {"ok": true}

func restore(data: Dictionary) -> Dictionary:
	var result: Dictionary = validate_restore(data)
	if not result.ok:
		return result
	simulation.restore(data.simulation)
	inventory.restore(data.inventory)
	progress = data.progress.duplicate(true)
	sequence = int(data.get("sequence", 0))
	gravity_requested = data.gravity_requested
	cargo_owner = str(data.get("cargo_owner", "ship"))
	charging_actor = str(data.get("charging_actor", ""))
	survival_mode = str(data.survival_mode)
	_connection_values = data.get("connection_values", {}).duplicate(true)
	return {"ok": true}
