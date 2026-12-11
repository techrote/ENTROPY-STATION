extends SceneTree
const Sim = preload("res://simulation/habitat/habitat_simulation.gd")
const Gas = preload("res://simulation/habitat/gas_physics.gd")
const Scenarios = preload("res://simulation/habitat/habitat_scenarios.gd")
var checks: int = 0
var failures: Array = []
var findings: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		push_error(label)

func _near(a: float, b: float, tolerance: float, label: String) -> void:
	_check(is_finite(a) and absf(a - b) <= tolerance, label + " actual=" + str(a) + " expected=" + str(b))

func _room(id: String, volume: float, pressure: float, temperature: float = 293.15, oxygen_fraction: float = 0.21) -> Dictionary:
	var n: float = pressure * volume / (Gas.R * temperature)
	return {"id": id, "volume_m3": volume, "temperature_k": temperature, "gas_mol": {"O2": n * oxygen_fraction, "N2": n * (1.0 - oxygen_fraction)}}

func _graph(rooms: Array, links: Array = []) -> Dictionary:
	return {"schema_version": 1, "graph_id": "test:habitat", "compartments": rooms, "connections": links}

func _new(graph: Dictionary):
	var sim = Sim.new()
	var receipt: Dictionary = sim.load_graph(graph)
	_check(receipt.ok, "graph accepted")
	return sim

func _cmd(sim, action: String, id: String, values: Dictionary = {}) -> Dictionary:
	var sequence: int = int(sim.state.last_sequences.get("test", -1)) + 1
	var request: Dictionary = {"source_id": "test", "sequence": sequence, "expected_generation": sim.state.generation, "action": action, "target_id": id}
	request.merge(values)
	return sim.command(request)

func _run() -> void:
	_test_atmosphere()
	_test_validation()
	_test_energy()
	_test_electrical()
	_test_fluids_fire()
	_test_persistence()
	_test_cascade()
	_test_adversarial_integration()
	_test_full_scale_regulator()
	_test_finite_overflow()
	_test_activity_hazards()
	print(JSON.stringify({"suite": "ES-HABITAT-003 infrastructure", "checks": checks, "failed": failures.size(), "failures": failures, "findings": findings, "scope": "headless scientific/functional; no hardware or rigid-body qualification"}))
	quit(0 if failures.is_empty() else 1)

func _test_atmosphere() -> void:
	var sim = _new(_graph([_room("a", 40.0, 100000.0), _room("b", 10.0, 0.0)], [{"id": "hatch", "a": "a", "b": "b", "area_m2": 0.02, "open_fraction": 1.0}]))
	_near(float(sim.compartment("a").pressure_pa), 100000.0, 1e-8, "ideal gas pressure")
	_near(float(sim.compartment("a").oxygen_partial_pa), 21000.0, 1e-8, "oxygen partial pressure")
	var initial: Dictionary = sim.totals()
	sim.advance(120.0)
	_near(float(sim.totals().mass_kg), float(initial.mass_kg), 1e-9, "closed gas mass conserved")
	_near(float(sim.totals().energy_j), float(initial.energy_j), 1e-6, "closed gas internal energy conserved")
	_near(float(sim.compartment("a").pressure_pa), float(sim.compartment("b").pressure_pa), 0.01, "hatch reaches pressure equilibrium")
	_near(float(sim.compartment("a").pressure_pa), 80000.0, 0.01, "closed final pressure analytic")
	_check(float(sim.compartment("a").temperature_k) < 293.15 and float(sim.compartment("b").temperature_k) > 293.15, "enthalpy transport cools source and warms destination")
	var force_requests: Array = sim.take_force_requests()
	_check(not force_requests.is_empty(), "pressure emits physical-owner requests")
	if not force_requests.is_empty():
		var force: Dictionary = force_requests[0]
		_check(force.has("sequence") and force.has("tick") and force.has("generation") and force.has("graph_id") and force.has("payload"), "physical request follows shared event envelope")
		_check(force.payload.physics_authority == "mission_001" and float(force.payload.pressure_force_bound_n) > 0.0, "pressure request carries SI bound without body authority")
	_check(sim.take_force_requests().is_empty(), "force outbox drains")
	_near(float(sim.balance().energy_residual_j), 0.0, 1e-6, "closed energy ledger")
	var vacuum = _new(_graph([_room("a", 20.0, 100000.0)], [{"id": "breach", "a": "a", "b": "vacuum", "area_m2": 0.00001, "open_fraction": 1.0}]))
	var initial_row: Dictionary = vacuum.compartment("a")
	var n0: float = Gas.total_mol(initial_row.gas_mol)
	var k: float = Gas.flow_mol_s(initial_row, 0.0, 0.00001) / n0
	var gamma: float = 1.4
	var expected_n: float = n0 * pow(1.0 + 0.5 * (gamma - 1.0) * k * 100.0, -2.0 / (gamma - 1.0))
	vacuum.advance(100.0)
	var observed_n: float = Gas.total_mol(vacuum.compartment("a").gas_mol)
	_near(observed_n / expected_n, 1.0, 0.0002, "adiabatic choked tank analytical trajectory")
	_near(float(vacuum.balance().mass_residual_kg), 0.0, 1e-8, "vacuum explicit mass sink")
	_near(float(vacuum.balance().energy_residual_j), 0.0, 1e-5, "vacuum explicit enthalpy sink")
	_check(float(vacuum.compartment("a").temperature_k) < 293.15, "decompression cooling")
	findings.adiabatic_tank_relative_error = absf(observed_n / expected_n - 1.0)
	var full: Dictionary = Gas.initialise(_room("x", 10.0, 100000.0))
	var critical: float = pow(2.0 / 2.4, 1.4 / 0.4) * 100000.0
	_near(Gas.flow_mol_s(full, 0.0, 0.01), Gas.flow_mol_s(full, 40000.0, 0.01), 1e-8, "choked flow independent of lower downstream pressure")
	_near(Gas.flow_mol_s(full, critical - 0.1, 0.01), Gas.flow_mol_s(full, critical + 0.1, 0.01), 1e-5, "choked/subsonic continuity")
	_near(Gas.flow_mol_s(full, 100000.0, 0.01), 0.0, 0.0, "equal pressure no flow")
	var stress = _new(_graph([_room("a", 0.001, 10000000.0, 1000.0), _room("b", 1000.0, 0.0)], [{"id": "huge", "a": "a", "b": "b", "area_m2": 100000.0, "open_fraction": 1.0}]))
	stress.advance(60.0)
	for c in stress.state.compartments.values():
		_check(float(c.temperature_k) > 0.0 and is_finite(float(c.temperature_k)), "large-ratio finite positive temperature")
		for amount in c.gas_mol.values():
			_check(float(amount) >= 0.0 and is_finite(float(amount)), "large-ratio nonnegative gas")
	_near(float(stress.balance().mass_residual_kg), 0.0, 1e-9, "large-ratio mass")
	_near(float(stress.balance().energy_residual_j), 0.0, 1e-5, "large-ratio energy")
	var closed = _new(_graph([_room("a", 10.0, 100000.0), _room("b", 10.0, 0.0)], [{"id": "closed", "a": "a", "b": "b", "area_m2": 1.0, "open_fraction": 0.0}]))
	closed.advance(5.0)
	_near(float(closed.compartment("b").pressure_pa), 0.0, 0.0, "closed pressure boundary")
	_check(int(closed.state.metrics.gas_transfers) == 0 and int(closed.state.metrics.dormant_links_skipped) == 50, "dormant boundary avoids transfers")
	_check(_cmd(closed, "set_connection", "closed", {"open_fraction": 0.5}).ok, "open actual hatch")
	closed.advance(1.0)
	_check(float(closed.compartment("b").pressure_pa) > 0.0, "opening changes real state")
	var source = _new(_graph([_room("a", 10.0, 100000.0)]))
	_check(_cmd(source, "inject_gas", "a", {"species_mol": {"O2": 1.0}, "temperature_k": 300.0}).ok, "explicit external gas source")
	_check(_cmd(source, "consume_gas", "a", {"species_mol": {"O2": 0.2}}).ok, "explicit respiratory gas sink")
	_near(float(source.balance().mass_residual_kg), 0.0, 1e-9, "gas transaction mass")
	_near(float(source.balance().energy_residual_j), 0.0, 1e-6, "gas transaction energy")

func _test_validation() -> void:
	var sim = _new(_graph([_room("a", 10.0, 100000.0)]))
	var before: String = JSON.stringify(sim.snapshot())
	var bad: Dictionary = _graph([_room("same", 1.0, 10.0), _room("same", 1.0, 10.0)])
	_check(not sim.load_graph(bad).ok, "duplicate compartments rejected")
	_check(before == JSON.stringify(sim.snapshot()), "failed graph load atomic")
	bad = _graph([_room("a", 1.0, 10.0)], [{"id": "link", "a": "a", "b": "missing", "area_m2": 1.0, "open_fraction": 1.0}])
	_check(not sim.load_graph(bad).ok, "dangling endpoint rejected")
	bad = _graph([_room("a", 1.0, 10.0)])
	bad.compartments[0].gas_mol = {"Unknown": 1.0}
	_check(not sim.load_graph(bad).ok, "unsupported species rejected")
	bad.compartments[0].gas_mol = {"O2": -1.0}
	_check(not sim.load_graph(bad).ok, "negative gas rejected")
	bad.compartments[0].gas_mol = {"O2": INF}
	_check(not sim.load_graph(bad).ok, "nonfinite gas rejected")
	_check(not sim.configure_infrastructure({"circuits": [{"id": "a"}]}).ok, "world-wide infrastructure duplicate ID rejected")
	_check(not sim.configure_infrastructure({"machines": [{"id": "m", "kind": "generator", "circuit_id": "missing", "compartment_id": "a"}]}).ok, "dangling circuit rejected")
	_check(not sim.advance(-1.0).ok and not sim.advance(INF).ok, "invalid clock rejected")
	var request: Dictionary = {"sequence": 1, "expected_generation": 0, "action": "inject_gas", "target_id": "a", "species_mol": {"O2": 1.0}, "temperature_k": 293.15}
	_check(sim.command(request).ok, "sequenced command accepted")
	_check(not sim.command(request).ok, "duplicate command rejected")
	request.sequence = 2
	_check(not sim.command(request).ok, "stale generation rejected")
	request.expected_generation = sim.state.generation
	request.sequence = 2.5
	_check(not sim.command(request).ok, "fractional sequence rejected")
	request.sequence = 2
	request.species_mol.O2 = -1.0
	_check(not sim.command(request).ok, "negative gas command rejected")
	_check(not sim.configure_infrastructure({}).ok, "configuration cannot refill live state")

func _test_energy() -> void:
	var sim = _new(_graph([_room("hot", 10.0, 100000.0, 400.0), _room("cold", 10.0, 100000.0, 200.0)]))
	_check(sim.configure_infrastructure({"thermal_links": [{"id": "wall", "a": "hot", "b": "cold", "conductance_w_k": 1000.0}]}).ok, "conductive wall config")
	var a: Dictionary = sim.compartment("hot")
	var b: Dictionary = sim.compartment("cold")
	var ca: float = Gas.capacity_j_k(a.gas_mol)
	var cb: float = Gas.capacity_j_k(b.gas_mol)
	var q: float = Gas.energy_exchange(ca, 400.0, cb, 200.0, 1000.0, 10.0)
	sim.advance(10.0)
	_near(float(sim.compartment("hot").temperature_k), 400.0 - q / ca, 1e-8, "thermal pair exact finite-capacity solution")
	_near(float(sim.balance().energy_residual_j), 0.0, 1e-6, "thermal conduction conservation")
	_check(float(sim.compartment("hot").temperature_k) >= float(sim.compartment("cold").temperature_k), "conduction does not overshoot")
	var radiator = _new(_graph([_room("a", 10.0, 100000.0)]))
	_check(radiator.configure_infrastructure({"reservoirs": [{"id": "water", "mass_kg": 2.0, "capacity_kg": 10.0, "temperature_k": 350.0, "radiator_w_k": 100.0, "sink_temperature_k": 250.0}]}).ok, "radiator configured")
	radiator.advance(30.0)
	_near(float(radiator.balance().energy_residual_j), 0.0, 1e-5, "external heat rejection ledger")
	_near(float(radiator.state.reservoirs.water.temperature_k), 250.0 + 100.0 * exp(-100.0 * 30.0 / (2.0 * 4180.0)), 1e-8, "declared linear heat-bath solution")

func _test_electrical() -> void:
	var sim = _new(_graph([_room("a", 10.0, 100000.0)]))
	_check(sim.configure_infrastructure({"circuits": [{"id": "c"}], "machines": [
		{"id": "gen", "kind": "generator", "compartment_id": "a", "circuit_id": "c", "generation_w": 1000.0, "generator_efficiency": 0.8, "ambient_conductance_w_k": 0.0},
		{"id": "heater", "kind": "heater", "compartment_id": "a", "circuit_id": "c", "demand_w": 200.0, "ambient_conductance_w_k": 0.0}
	]}).ok, "generator and load configured")
	sim.advance(10.0)
	_near(float(sim.state.ledger.electrical_generated_j), 2000.0, 1e-8, "generation dispatched only for demand")
	_near(float(sim.state.ledger.electrical_consumed_j), 2000.0, 1e-8, "load consumes measured joules")
	_near(float(sim.state.ledger.external_energy_in_j), 2500.0, 1e-8, "generation efficiency fuel source ledger")
	_near(float(sim.balance().energy_residual_j), 0.0, 1e-5, "electrical energy conservation including waste")
	_check(_cmd(sim, "set_breaker", "c", {"closed": false}).ok, "breaker isolation command")
	sim.advance(1.0)
	_near(float(sim.machine("heater").delivered_w), 0.0, 0.0, "isolated load unpowered")
	var overload = _new(_graph([_room("a", 10.0, 100000.0)]))
	_check(overload.configure_infrastructure({"circuits": [{"id": "c", "capacity_w": 100.0}], "machines": [
		{"id": "gen", "kind": "generator", "compartment_id": "a", "circuit_id": "c", "generation_w": 1000.0},
		{"id": "load", "kind": "load", "compartment_id": "a", "circuit_id": "c", "demand_w": 200.0}
	]}).ok, "overload config")
	_check(overload.state.circuits.c.tripped and not overload.state.circuits.c.breaker_closed, "actual load overload trips breaker")
	_near(float(overload.machine("load").delivered_w), 0.0, 0.0, "overload no stale power after trip")
	var battery = _new(_graph([_room("a", 10.0, 100000.0)]))
	_check(battery.configure_infrastructure({"circuits": [{"id": "c"}], "machines": [{"id": "lamp", "kind": "load", "compartment_id": "a", "circuit_id": "c", "demand_w": 100.0, "ambient_conductance_w_k": 0.0}],
		"batteries": [{"id": "cell", "circuit_id": "c", "energy_j": 1000.0, "capacity_j": 1000.0, "max_discharge_w": 100.0}]}).ok, "bounded battery config")
	battery.advance(4.0)
	_near(float(battery.state.batteries.cell.energy_j), 600.0, 1e-7, "battery actual discharge")
	_near(float(battery.balance().energy_residual_j), 0.0, 1e-5, "battery transfer conserved")
	battery.advance(30.0)
	_check(float(battery.state.batteries.cell.energy_j) >= 0.0, "battery never negative")
	_near(float(battery.balance().energy_residual_j), 0.0, 1e-4, "battery exhaustion no free power")
	var routing = _new(_graph([_room("a", 10.0, 100000.0)]))
	_check(routing.configure_infrastructure({"circuits": [{"id": "source"}, {"id": "sink"}], "power_links": [{"id": "tie", "a": "source", "b": "sink", "closed": false}],
		"machines": [{"id": "gen", "kind": "generator", "compartment_id": "a", "circuit_id": "source", "generation_w": 500.0},
			{"id": "load", "kind": "load", "compartment_id": "a", "circuit_id": "sink", "demand_w": 100.0}]}).ok, "routable network config")
	_near(float(routing.machine("load").delivered_w), 0.0, 0.0, "disconnected electrical network")
	_check(_cmd(routing, "set_power_link", "tie", {"closed": true}).ok, "power reroute command")
	_near(float(routing.machine("load").delivered_w), 100.0, 1e-8, "rerouted power reaches load")

func _test_fluids_fire() -> void:
	var sim = _new(_graph([_room("a", 10.0, 100000.0)]))
	_check(sim.configure_infrastructure({"reservoirs": [
		{"id": "hot", "mass_kg": 10.0, "capacity_kg": 20.0, "temperature_k": 350.0},
		{"id": "cold", "mass_kg": 0.0, "capacity_kg": 20.0, "temperature_k": 250.0}],
		"pipes": [{"id": "flow", "a": "hot", "b": "cold", "flow_kg_s": 1.0, "damaged": true, "leak_kg_s": 0.2}]}).ok, "fluid transfer config")
	sim.advance(5.0)
	_near(float(sim.state.reservoirs.hot.mass_kg), 4.0, 1e-8, "reservoir actual transfer and leak")
	_near(float(sim.state.reservoirs.cold.mass_kg), 5.0, 1e-8, "receiver actual fluid")
	_near(float(sim.state.reservoirs.cold.temperature_k), 350.0, 1e-8, "fluid carries heat")
	_near(float(sim.balance().mass_residual_kg), 0.0, 1e-8, "coolant mass ledger")
	_near(float(sim.balance().energy_residual_j), 0.0, 1e-5, "coolant energy ledger")
	_check(_cmd(sim, "repair_pipe", "flow").ok, "repair real leak")
	_check(_cmd(sim, "set_valve", "flow", {"open_fraction": 0.0}).ok, "valve isolation")
	var preserved: float = float(sim.state.reservoirs.hot.mass_kg)
	sim.advance(2.0)
	_near(float(sim.state.reservoirs.hot.mass_kg), preserved, 0.0, "closed valve retains coolant")
	var fire = _new(_graph([_room("a", 10.0, 100000.0)]))
	_check(fire.configure_infrastructure({"fires": [{"id": "fire", "compartment_id": "a", "fuel_kg": 1.0, "burn_kg_s": 0.0005, "ignited": true}]}).ok, "oxygen-dependent fire config")
	var oxygen: float = float(fire.compartment("a").gas_mol.O2)
	fire.advance(10.0)
	_check(float(fire.compartment("a").gas_mol.O2) < oxygen and float(fire.compartment("a").gas_mol.get("CO2", 0.0)) > 0.0, "fire performs chemical species conversion")
	_near(float(fire.balance().mass_residual_kg), 0.0, 1e-8, "fuel+oxygen->carbon dioxide mass")
	_near(float(fire.balance().energy_residual_j), 0.0, 1e-5, "fire chemical energy ledger")
	var starved = _new(_graph([_room("a", 10.0, 100000.0, 293.15, 0.01)]))
	_check(starved.configure_infrastructure({"fires": [{"id": "fire", "compartment_id": "a", "fuel_kg": 1.0, "ignited": true}]}).ok, "low oxygen fire config")
	starved.advance(1.0)
	_check(not starved.state.fires.fire.ignited, "oxygen starvation extinguishes fire")
	_near(float(starved.state.fires.fire.fuel_kg), 1.0, 0.0, "no fuel consumed without oxidizer")
	var radiation = _new(_graph([_room("a", 10.0, 100000.0)]))
	_check(radiation.configure_infrastructure({"radiation_sources": [{"id": "source", "compartment_id": "a", "unshielded_sv_s": 0.001, "shielding_optical_depth": 2.0}]}).ok, "radiation config")
	_near(float(radiation.compartment("a").radiation_sv_s), 0.001 * exp(-2.0), 1e-15, "declared effective shielding law")
	_check(_cmd(radiation, "set_shielding", "source", {"optical_depth": 4.0}).ok, "shielding transaction")
	_near(float(radiation.compartment("a").radiation_sv_s), 0.001 * exp(-4.0), 1e-15, "shielding changes real hazard")

func _test_persistence() -> void:
	var fixture: Dictionary = Scenarios.diagnostic_scenario()
	var sim = _new(fixture.graph)
	_check(sim.configure_infrastructure(fixture.infrastructure).ok, "demo complete configuration")
	_check(_cmd(sim, "repair_pipe", "anchorage:coolant_return").ok, "preemptive coolant repair")
	_check(_cmd(sim, "repair_machine", "anchorage:generator").ok, "replace real generator component")
	_check(_cmd(sim, "set_breaker", "anchorage:service_bus", {"closed": true}).ok, "energise repaired circuit")
	sim.advance(20.03)
	var saved: Dictionary = sim.snapshot()
	var json_copy = JSON.parse_string(JSON.stringify(saved))
	var resumed = Sim.new()
	_check(resumed.restore(json_copy).ok, "JSON save restores without engine handles")
	sim.advance(40.07)
	resumed.advance(40.07)
	for id in sim.state.compartments:
		_near(float(sim.compartment(id).pressure_pa), float(resumed.compartment(id).pressure_pa), 1e-7, "resume pressure " + str(id))
	for id in sim.state.machines:
		_near(float(sim.machine(id).temperature_k), float(resumed.machine(id).temperature_k), 1e-8, "resume machine heat " + str(id))
	_near(float(sim.state.pending_s), float(resumed.state.pending_s), 1e-10, "scheduler phase persists")
	_near(float(sim.balance().energy_residual_j), 0.0, 0.001, "whole coupled energy ledger")
	_near(float(sim.balance().mass_residual_kg), 0.0, 1e-7, "whole coupled mass ledger")
	var copy: Dictionary = sim.snapshot()
	copy.compartments["anchorage:dock"].gas_mol.O2 = 0.0
	_check(float(sim.compartment("anchorage:dock").gas_mol.O2) > 0.0, "snapshot cannot mutate authority")
	var before: String = JSON.stringify(resumed.snapshot())
	var corrupt: Dictionary = saved.duplicate(true)
	corrupt.compartments["anchorage:dock"].energy_j = -1.0
	_check(not resumed.restore(corrupt).ok, "negative persisted energy rejected")
	_check(before == JSON.stringify(resumed.snapshot()), "failed restore atomic")
	corrupt = saved.duplicate(true)
	corrupt.generation = 0.5
	_check(not resumed.restore(corrupt).ok, "fractional persisted generation rejected")
	corrupt = saved.duplicate(true)
	corrupt.machines["anchorage:generator"].output_w = -100.0
	_check(not resumed.restore(corrupt).ok, "corrupt power cache rejected")
	corrupt = saved.duplicate(true)
	corrupt.ledger.initial_mass_kg += 1.0
	_check(not resumed.restore(corrupt).ok, "unexplained persisted mass rejected")
	var debt = _new(_graph([_room("a", 10.0, 100000.0)]))
	var result: Dictionary = debt.advance(250.0)
	_check(not result.caught_up and float(result.pending_s) > 49.9, "bounded work retains elapsed-time debt")
	debt.advance(0.0)
	_near(float(debt.state.time_s), 250.0, 1e-8, "debt drains without silently skipping time")
	_near(float(debt.compartment("a").pressure_pa), 100000.0, 1e-8, "unloaded/dormant sealed compartment stays unchanged")

func _test_cascade() -> void:
	var fixture: Dictionary = Scenarios.diagnostic_scenario()
	var failed = _new(fixture.graph)
	_check(failed.configure_infrastructure(fixture.infrastructure).ok, "failure branch configured")
	_check(_cmd(failed, "repair_machine", "anchorage:generator").ok, "failure branch generator repaired")
	_check(_cmd(failed, "set_breaker", "anchorage:service_bus", {"closed": true}).ok, "failure branch energised")
	failed.advance(200.0)
	failed.advance(200.0)
	failed.advance(200.0)
	_check(float(failed.state.reservoirs["anchorage:coolant_reservoir"].mass_kg) < 0.01, "unrepaired leak exhausts actual reservoir")
	_check(failed.machine("anchorage:generator").tripped, "coolant loss causes physical thermal trip")
	_check(not failed.state.circuits["anchorage:service_bus"].breaker_closed, "thermal protection isolates shared bus")
	_near(float(failed.machine("anchorage:ventilator").delivered_w), 0.0, 0.0, "thermal cascade stops ventilation")
	_near(float(failed.balance().mass_residual_kg), 0.0, 1e-6, "cascade mass ledger")
	_near(float(failed.balance().energy_residual_j), 0.0, 0.01, "cascade energy ledger")
	var repaired = _new(fixture.graph)
	_check(repaired.configure_infrastructure(fixture.infrastructure).ok, "restoration branch configured")
	_check(_cmd(repaired, "repair_pipe", "anchorage:coolant_return").ok, "repair avoids coolant loss")
	_check(_cmd(repaired, "repair_machine", "anchorage:generator").ok, "restore source")
	_check(_cmd(repaired, "set_breaker", "anchorage:service_bus", {"closed": true}).ok, "energise functional loop")
	repaired.advance(200.0)
	repaired.advance(200.0)
	repaired.advance(200.0)
	_check(not repaired.machine("anchorage:generator").tripped, "repaired heat-rejection loop prevents cascade")
	_check(float(repaired.compartment("anchorage:archive").pressure_pa) > 80000.0, "bounded gas supply restores archive pressure")
	_check(float(repaired.compartment("anchorage:archive").oxygen_partial_pa) > 16000.0, "real oxygen restoration")
	_check(float(repaired.state.gas_sources["anchorage:air_reserve"].gas_mol.O2) < 2520.0, "ventilation consumes finite source")
	_near(float(repaired.balance().mass_residual_kg), 0.0, 1e-6, "restored mass ledger")
	_near(float(repaired.balance().energy_residual_j), 0.0, 0.02, "restored energy ledger")
	findings.cascade = {"failed_temperature_k": failed.machine("anchorage:generator").temperature_k,
		"repaired_temperature_k": repaired.machine("anchorage:generator").temperature_k,
		"archive_pressure_pa": repaired.compartment("anchorage:archive").pressure_pa,
		"failure_mass_residual_kg": failed.balance().mass_residual_kg,
		"restored_energy_residual_j": repaired.balance().energy_residual_j}

func _test_adversarial_integration() -> void:
	var sim = _new(_graph([_room("a", 10.0, 0.0)]))
	_check(sim.configure_infrastructure({"circuits": [{"id": "c"}], "machines": [
		{"id": "z_generator", "kind": "generator", "compartment_id": "a", "circuit_id": "c", "generation_w": 500.0, "temperature_k": 340.0, "ambient_conductance_w_k": 10.0},
		{"id": "a_fan", "kind": "ventilator", "compartment_id": "a", "circuit_id": "c", "demand_w": 100.0, "gas_source_id": "bottle", "target_compartment_id": "a", "flow_mol_s": 10.0, "target_pressure_pa": 90000.0, "temperature_k": 300.0, "ambient_conductance_w_k": 20.0}
	], "gas_sources": [{"id": "bottle", "volume_m3": 1.0, "temperature_k": 293.15, "gas_mol": {"O2": 100.0, "N2": 400.0}}]}).ok, "empty-room powered pressurisation config")
	sim.advance(5.03)
	_check(float(sim.compartment("a").pressure_pa) > 1000.0, "empty compartment actually accepts bounded tank gas")
	var replay = Sim.new()
	_check(replay.restore(JSON.parse_string(JSON.stringify(sim.snapshot()))).ok, "JSON sorted dictionary replay setup")
	sim.advance(20.07)
	replay.advance(20.07)
	_near(float(sim.compartment("a").temperature_k), float(replay.compartment("a").temperature_k), 1e-8, "shared room thermal processing independent of dictionary insertion order")
	_near(float(sim.balance().mass_residual_kg), 0.0, 1e-8, "finite tank internal mass conservation")
	var request: Dictionary = {"source_id": "ui", "sequence": 1000000, "expected_generation": sim.state.generation, "action": "set_machine", "target_id": "a_fan", "enabled": false}
	_check(sim.command(request).ok, "UI high sequence")
	request.source_id = "maintenance"
	request.sequence = 1
	request.expected_generation = sim.state.generation
	request.enabled = true
	_check(sim.command(request).ok, "independent machine issuer low sequence")
	_check(not sim.command(request).ok, "independent issuer still rejects own replay")
	var saved: Dictionary = sim.snapshot()
	var broken: Dictionary = saved.duplicate(true)
	broken.metrics.erase("physical_steps")
	_check(not replay.restore(broken).ok, "missing scheduler metric rejected")
	broken = saved.duplicate(true)
	broken.connections = {}
	broken.machines["a_fan"].generation = -1
	_check(not replay.restore(broken).ok, "negative entity generation rejected")
	broken = saved.duplicate(true)
	broken.time_s += 1.0
	_check(not replay.restore(broken).ok, "forged elapsed clock rejected")
	var structural = _new(_graph([_room("hot", 10.0, 100000.0, 800.0)], [{"id": "seam", "a": "hot", "b": "vacuum", "area_m2": 0.001, "open_fraction": 0.0}]))
	_check(structural.configure_infrastructure({"structures": [{"id": "panel", "compartment_id": "hot", "connection_id": "seam", "integrity": 0.01, "failure_temperature_k": 700.0, "damage_per_k_s": 0.01}]}).ok, "modular thermal-failure panel config")
	structural.advance(1.0)
	_check(float(structural.state.connections.seam.open_fraction) == 1.0 and float(structural.compartment("hot").pressure_pa) < 100000.0, "thermal structural failure opens real vacuum boundary")
	_near(float(structural.balance().energy_residual_j), 0.0, 1e-5, "structural breach gas energy ledger")
	# Actual failed-cooling recovery uses finite reserve electricity, not instant cooling.
	var fixture: Dictionary = Scenarios.diagnostic_scenario()
	var recovered = _new(fixture.graph)
	_check(recovered.configure_infrastructure(fixture.infrastructure).ok, "recovery fixture")
	_check(_cmd(recovered, "repair_machine", "anchorage:generator").ok, "recovery source fuse")
	_check(_cmd(recovered, "set_breaker", "anchorage:service_bus", {"closed": true}).ok, "recovery initial energise")
	for part in range(3):
		recovered.advance(200.0)
	_check(recovered.machine("anchorage:generator").tripped, "recovery starts genuinely tripped")
	_check(not _cmd(recovered, "set_breaker", "anchorage:service_bus", {"closed": true}).ok, "hot connected source interlock")
	_check(_cmd(recovered, "repair_pipe", "anchorage:coolant_return").ok, "seal failed coolant loop")
	_check(_cmd(recovered, "refill_coolant", "anchorage:coolant_reservoir", {"mass_kg": 20.0, "temperature_k": 293.15}).ok, "external coolant accounted")
	_check(_cmd(recovered, "set_machine", "anchorage:generator", {"enabled": false}).ok, "isolate hot source")
	_check(_cmd(recovered, "set_power_link", "anchorage:bus_tie", {"closed": true}).ok, "reroute reserve power")
	_check(_cmd(recovered, "set_breaker", "anchorage:service_bus", {"closed": true}).ok, "isolated source permits cooling bus")
	_check(float(recovered.machine("anchorage:coolant_pump").power_fraction) > 0.99, "finite reserve powers priority pump")
	var reserve_before: float = float(recovered.state.batteries["anchorage:reserve_cell"].energy_j)
	recovered.advance(30.0)
	_check(float(recovered.state.batteries["anchorage:reserve_cell"].energy_j) < reserve_before, "recovery spends battery energy")
	_check(float(recovered.machine("anchorage:generator").temperature_k) < 335.0, "real cooled source reaches reset threshold")
	_check(_cmd(recovered, "reset_machine", "anchorage:generator").ok, "reset cooled source")
	_check(_cmd(recovered, "set_machine", "anchorage:generator", {"enabled": true}).ok, "re-enable physical generator")
	recovered.advance(30.0)
	_check(not recovered.machine("anchorage:generator").tripped and float(recovered.machine("anchorage:ventilator").power_fraction) > 0.99, "restored service survives resumed load")
	_near(float(recovered.balance().mass_residual_kg), 0.0, 1e-6, "recovery refill mass ledger")
	_near(float(recovered.balance().energy_residual_j), 0.0, 0.02, "recovery finite battery energy ledger")
	findings.reserve_recovery = {"temperature_k": recovered.machine("anchorage:generator").temperature_k,
		"battery_j": recovered.state.batteries["anchorage:reserve_cell"].energy_j, "energy_residual_j": recovered.balance().energy_residual_j}

func _test_full_scale_regulator() -> void:
	var fixture: Dictionary = Scenarios.diagnostic_scenario()
	for i in range(fixture.graph.compartments.size()):
		if fixture.graph.compartments[i].id == "anchorage:refuge":
			fixture.graph.compartments[i] = _room("anchorage:refuge", 480.0, 20000.0, 280.0)
	var sim = _new(fixture.graph)
	_check(sim.configure_infrastructure(Scenarios.demo_infrastructure(fixture.roles)).ok, "full-scale regulator config")
	_check(_cmd(sim, "repair_pipe", "anchorage:coolant_return").ok, "full-scale seal")
	_check(_cmd(sim, "repair_machine", "anchorage:generator").ok, "full-scale source repair")
	_check(_cmd(sim, "set_breaker", "anchorage:service_bus", {"closed": true}).ok, "full-scale energise")
	sim.advance(30.0)
	_check(float(sim.compartment("anchorage:refuge").pressure_pa) >= 80000.0 and float(sim.compartment("anchorage:refuge").oxygen_partial_pa) >= 16000.0, "finite source restores 480m3 actual refuge")
	_check(float(sim.state.gas_sources["anchorage:air_reserve"].gas_mol.O2) < 12600.0, "large-world restoration consumes finite source")
	_near(float(sim.balance().mass_residual_kg), 0.0, 1e-6, "full-scale gas mass")
	_near(float(sim.balance().energy_residual_j), 0.0, 0.02, "full-scale gas energy")
	_check(_cmd(sim, "set_ventilator_target", "anchorage:ventilator", {"target_compartment_id": "anchorage:archive"}).ok, "physical regulator rerouting")
	_check(not _cmd(sim, "set_ventilator_target", "anchorage:ventilator", {"target_compartment_id": "missing"}).ok, "invalid regulator destination rejected")
	findings.full_scale_refuge = {"volume_m3": 480.0, "after_s": 30.0, "pressure_pa": sim.compartment("anchorage:refuge").pressure_pa,
		"oxygen_partial_pa": sim.compartment("anchorage:refuge").oxygen_partial_pa,
		"tank_remaining_mol": Gas.total_mol(sim.state.gas_sources["anchorage:air_reserve"].gas_mol)}
	_check(_cmd(sim, "set_ventilator_target", "anchorage:ventilator", {"target_compartment_id": "anchorage:refuge"}).ok, "return physical supply to refuge")
	sim.advance(100.0)
	_check(float(sim.compartment("anchorage:refuge").temperature_k) >= 275.0 and float(sim.compartment("anchorage:refuge").temperature_k) <= 310.0, "finite hull absorbs fill heat to habitable conditions")
	_check(float(sim.state.thermal_nodes["anchorage:refuge_hull"].temperature_k) > 293.15, "hull gains actual conserved heat")
	_near(float(sim.balance().energy_residual_j), 0.0, 0.05, "gas plus finite hull energy conserved")
	var hull_copy = Sim.new()
	_check(hull_copy.restore(JSON.parse_string(JSON.stringify(sim.snapshot()))).ok, "finite hull state persists")
	findings.full_scale_refuge.settled_temperature_k = sim.compartment("anchorage:refuge").temperature_k
	findings.full_scale_refuge.hull_temperature_k = sim.state.thermal_nodes["anchorage:refuge_hull"].temperature_k
	findings.full_scale_refuge.settled_energy_residual_j = sim.balance().energy_residual_j

func _test_finite_overflow() -> void:
	# Finite JSON inputs can still overflow derived SI quantities.
	var sim = _new(_graph([_room("a", 10.0, 100000.0)]))
	var before: String = JSON.stringify(sim.snapshot())
	var huge: Dictionary = _room("huge", 10.0, 100000.0)
	huge.gas_mol = {"O2": 1e308}
	_check(not sim.load_graph(_graph([huge])).ok, "finite gas input with overflowing energy rejected")
	_check(before == JSON.stringify(sim.snapshot()), "overflow graph rejection atomic")
	sim = _new(_graph([_room("a", 10.0, 100000.0)]))
	_check(not sim.configure_infrastructure({"circuits": [{"id": "c"}], "machines": [{"id": "m", "kind": "generator", "compartment_id": "a", "circuit_id": "c", "heat_capacity_j_k": 1e308}]}).ok, "finite component capacity with overflowing thermal energy rejected")
	sim = _new(_graph([_room("a", 10.0, 100000.0)]))
	before = JSON.stringify(sim.snapshot())
	_check(not _cmd(sim, "inject_gas", "a", {"species_mol": {"O2": 1e308}, "temperature_k": 293.15}).ok, "finite injection producing infinite enthalpy rejected")
	_check(before == JSON.stringify(sim.snapshot()), "overflow command rejection atomic")
	var saved: Dictionary = sim.snapshot()
	saved.connections["broken"] = 42
	_check(not sim.restore(saved).ok, "scalar connection row rejected without runtime error")
	var typed_version: Dictionary = _graph([_room("a", 10.0, 100000.0)])
	typed_version.schema_version = "1"
	_check(not sim.load_graph(typed_version).ok, "string schema version rejected")
	var dot_request: Dictionary = {}
	dot_request.source_id = "gameplay-bridge"
	dot_request.sequence = 0
	dot_request.expected_generation = sim.state.generation
	dot_request.action = "inject_gas"
	dot_request.target_id = "a"
	dot_request.species_mol = {"O2": 0.1}
	dot_request.temperature_k = 293.15
	_check(sim.command(dot_request).ok, "native StringName bridge keys accepted")
	var native_copy = Sim.new()
	_check(native_copy.restore(sim.snapshot()).ok, "native snapshot with StringName keys restores")
	var legacy: Dictionary = sim.snapshot()
	legacy.erase("thermal_nodes")
	_check(native_copy.restore(legacy).ok and native_copy.state.thermal_nodes.is_empty(), "additive legacy snapshot migration preserves empty hull state")

func _test_activity_hazards() -> void:
	var sim = _new(_graph([_room("burning", 20.0, 100000.0), _room("dormant", 20.0, 100000.0)]))
	_check(sim.configure_infrastructure({"fires": [
		{"id": "ember1", "compartment_id": "burning", "fuel_kg": 1.0, "ignited": true},
		{"id": "ember2", "compartment_id": "burning", "fuel_kg": 1.0, "ignited": true}],
		"radiation_sources": [{"id": "source", "compartment_id": "burning", "unshielded_sv_s": 0.001, "shielding_optical_depth": 2.0}]}).ok, "activity hazard fixture")
	sim.advance(1.0)
	var sources: Dictionary = sim.snapshot().fires
	_near(float(sim.compartment("burning").fire_w), float(sources.ember1.last_heat_w) + float(sources.ember2.last_heat_w), 1e-8, "two live fires sum in one room after selective reset")
	_near(float(sim.compartment("dormant").fire_w), 0.0, 0.0, "unrelated dormant room has no manufactured fire")
	_near(float(sim.compartment("burning").radiation_sv_s), 0.001 * exp(-2.0), 1e-15, "static radiation remains correct across control ticks")
	_check(_cmd(sim, "set_shielding", "source", {"optical_depth": 3.0}).ok, "activity-aware radiation mutation")
	_near(float(sim.compartment("burning").radiation_sv_s), 0.001 * exp(-3.0), 1e-15, "shielding immediately recomputes dose field")
	_check(not _cmd(sim, "move_radiation_source", "source", {"compartment_id": "dormant"}).ok, "unsupported source movement cannot leave a stale hazard")
	var saved: Dictionary = sim.snapshot()
	saved.compartments.dormant.fire_w = 1234.0
	saved.compartments.dormant.radiation_sv_s = 42.0
	var restored = Sim.new()
	_check(restored.restore(saved).ok, "restore re-derives corrupt cached hazard fields")
	_near(float(restored.compartment("dormant").fire_w), 0.0, 0.0, "nonfire-room stale fire output cleared on restore")
	_near(float(restored.compartment("dormant").radiation_sv_s), 0.0, 0.0, "nonirradiated-room stale dose cleared on restore")
	_near(float(restored.compartment("burning").fire_w), float(sim.compartment("burning").fire_w), 1e-8, "live fire output survives canonical restore")
	_check(_cmd(restored, "extinguish", "ember1").ok and _cmd(restored, "extinguish", "ember2").ok, "extinguish both actual fire sources")
	restored.advance(0.1)
	_near(float(restored.compartment("burning").fire_w), 0.0, 0.0, "extinguished room does not retain old fire output")
	_near(float(restored.balance().energy_residual_j), 0.0, 0.001, "activity correction preserves chemical/thermal ledger")
	var rooms: Array = []
	for i in range(1000):
		rooms.append(_room("dormant:%d" % i, 10.0, 100000.0))
	var idle = _new(_graph(rooms))
	var unchanged: Dictionary = idle.snapshot().compartments
	idle.advance(10.0)
	_check(idle.snapshot().compartments == unchanged, "1000 sealed inactive compartments retain exact physical values")
	_near(float(idle.state.time_s), 10.0, 1e-8, "dormant optimisation still advances authoritative time")
	_near(float(idle.balance().mass_residual_kg), 0.0, 0.0, "1000 dormant compartments mass closure")
	_near(float(idle.balance().energy_residual_j), 0.0, 0.0, "1000 dormant compartments energy closure")
