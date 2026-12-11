extends SceneTree
## Deterministic gameplay contracts and adversarial transactions.
## The bridge fixture tests command ownership; it is not a physics solver.
const GAME = preload("res://gameplay/habitat/expedition_gameplay.gd")
const SURVIVAL = preload("res://gameplay/habitat/survival_model.gd")
const ACCOUNT = preload("res://gameplay/construction/resource_account.gd")
const AUTONOMY = preload("res://gameplay/autonomy/habitat_inhabitants.gd")
const DAMAGE = preload("res://gameplay/combat/habitat_damage_adapter.gd")
const VALUES = preload("res://gameplay/habitat/habitat_values.gd")
var checks: int = 0
var failures: Array = []

class InfrastructureFixture:
	extends RefCounted
	var env: Dictionary = {}
	var sequences: Dictionary = {}
	var reject_next: bool = false
	var history: Array = []

	func setup(world: Dictionary) -> void:
		env = {"generation": 0, "compartments": {}, "connections": {}, "machines": {}, "circuits": {}, "power_links": {}, "pipes": {}, "reservoirs": {}, "structures": {}}
		for room: Dictionary in world.graph.compartments:
			env.compartments[room.id] = {"id": room.id, "pressure_pa": 101325.0, "oxygen_partial_pa": 21000.0, "temperature_k": 293.15, "radiation_sv_s": 0.0, "fire_w": 0.0}
		for edge: Dictionary in world.graph.connections:
			env.connections[edge.id] = edge.duplicate(true)
		env.machines["anchorage:generator"] = {"id": "anchorage:generator", "kind": "generator", "compartment_id": "anchorage:switchroom", "damaged": true, "enabled": true, "tripped": false, "temperature_k": 300.0, "trip_temperature_k": 360.0, "reset_temperature_k": 330.0, "power_fraction": 0.0, "output_w": 0.0, "operating_state": "damaged"}
		env.machines["anchorage:coolant_pump"] = {"id": "anchorage:coolant_pump", "kind": "pump", "compartment_id": "anchorage:coolant_gallery", "damaged": false, "enabled": true, "temperature_k": 293.15, "power_fraction": 0.0, "operating_state": "unpowered"}
		env.machines["anchorage:ventilator"] = {"id": "anchorage:ventilator", "kind": "ventilator", "compartment_id": "anchorage:refuge", "damaged": false, "enabled": false, "temperature_k": 293.15, "power_fraction": 0.0, "operating_state": "off"}
		env.power_links["anchorage:bus_tie"] = {"id": "anchorage:bus_tie", "closed": false}
		env.circuits["anchorage:service_bus"] = {"id": "anchorage:service_bus", "breaker_closed": false}
		env.pipes["anchorage:coolant_return"] = {"id": "anchorage:coolant_return", "damaged": true, "leak_kg_s": 0.18, "open_fraction": 1.0}
		env.reservoirs["anchorage:coolant_reservoir"] = {"id": "anchorage:coolant_reservoir", "mass_kg": 45.0, "capacity_kg": 50.0, "temperature_k": 293.15}
		env.structures["anchorage:scar_structure"] = {"id": "anchorage:scar_structure", "integrity": 0.1}

	func command(request: Dictionary) -> Dictionary:
		history.append(request.duplicate(true))
		var source: String = str(request.get("source_id", ""))
		var sequence: int = int(request.get("sequence", -1))
		if source.is_empty() or sequence <= int(sequences.get(source, 0)) or request.get("expected_generation") != env.generation:
			return {"ok": false, "reason": "stale command", "generation": env.generation}
		sequences[source] = sequence
		if reject_next:
			reject_next = false
			return {"ok": false, "reason": "injected authoritative rejection", "generation": env.generation}
		var target: String = str(request.get("target_id", ""))
		match str(request.get("action", "")):
			"repair_machine":
				if not env.machines.has(target):
					return {"ok": false, "reason": "unknown machine", "generation": env.generation}
				env.machines[target].damaged = false
			"set_machine":
				env.machines[target].enabled = bool(request.get("enabled", false))
			"set_ventilator_target":
				if not env.compartments.has(str(request.get("target_compartment_id", ""))):
					return {"ok": false, "reason": "invalid pressure target", "generation": env.generation}
				env.machines[target].target_compartment_id = request.target_compartment_id
			"reset_machine":
				if float(env.machines[target].temperature_k) > float(env.machines[target].reset_temperature_k):
					return {"ok": false, "reason": "machine remains hot", "generation": env.generation}
				env.machines[target].tripped = false
			"set_power_link":
				env.power_links[target].closed = bool(request.get("closed", false))
			"set_breaker":
				env.circuits[target].breaker_closed = bool(request.get("closed", false))
			"repair_pipe":
				env.pipes[target].damaged = false
			"repair_structure":
				env.structures[target].integrity = 1.0
			"refill_coolant":
				if float(env.reservoirs[target].mass_kg) + float(request.mass_kg) > float(env.reservoirs[target].capacity_kg):
					return {"ok": false, "reason": "reservoir capacity exceeded", "generation": env.generation}
				env.reservoirs[target].mass_kg = float(env.reservoirs[target].mass_kg) + float(request.mass_kg)
			_:
				return {"ok": false, "reason": "unsupported fixture command", "generation": env.generation}
		env.generation = int(env.generation) + 1
		return {"ok": true, "reason": "", "generation": env.generation}

	func open_edge(source: String, target: String) -> bool:
		for id: String in env.connections:
			var edge: Dictionary = env.connections[id]
			if (edge.a == source and edge.b == target) or (edge.b == source and edge.a == target):
				edge.open_fraction = 1.0
				env.generation = int(env.generation) + 1
				return true
		return false

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func _near(a: float, b: float, tolerance: float, message: String) -> void:
	_check(absf(a - b) <= tolerance, message + " [" + str(a) + " / " + str(b) + "]")

func _run() -> void:
	_test_resources()
	_test_survival()
	_test_expedition()
	_test_functional_construction()
	_test_autonomy()
	_test_damage()
	print(JSON.stringify({"suite": "ES-HABITAT-003-gameplay", "checks": checks, "failures": failures, "status": "PASS" if failures.is_empty() else "FAIL"}))
	quit(0 if failures.is_empty() else 1)

func _test_resources() -> void:
	_check(VALUES.json_value({&"target_compartment_id": &"anchorage:refuge"}), "portable StringName snapshot fields are JSON text")
	var runtime_node: Node = Node.new()
	_check(not VALUES.json_value({"node": runtime_node}), "temporary engine nodes remain prohibited in persistence")
	runtime_node.free()
	var account: RefCounted = ACCOUNT.new()
	_check(account.setup({"metal": 4, "sealant": 2}).ok, "resource provisioning")
	var before: Dictionary = account.snapshot()
	_check(not account.transact({"metal": 5}, {}, "overspend", "test").ok, "cannot overspend")
	_check(account.snapshot() == before, "failed debit leaves entire journal unchanged")
	_check(not account.transact({"metal": -1}, {}, "negative", "test").ok, "negative counts rejected")
	_check(not account.transact({}, {"unknown_item": 1}, "unknown", "test").ok, "unavailable item rejected")
	_check(not account.transact({}, {"metal": true}, "boolean", "test").ok, "boolean cannot become item count")
	_check(not account.transact({}, {"metal": 1}, "initial", "reserved ID exploit").ok, "initial journal identity is reserved")
	_check(account.transact({"metal": 2}, {"sensor": 1}, "fabrication:1", "explicit conversion").ok, "atomic resource conversion")
	_check(account.count("metal") == 2 and account.count("sensor") == 1, "conversion debits and credits")
	before = account.snapshot()
	_check(not account.transact({}, {"metal": 100}, "fabrication:1", "replay").ok, "resource replay rejected")
	_check(account.snapshot() == before, "replay leaves journal unchanged")
	var loaded: RefCounted = ACCOUNT.new()
	_check(loaded.restore(JSON.parse_string(JSON.stringify(before))).ok, "resource JSON round trip")
	_check(loaded.count("metal") == 2 and loaded.count("sensor") == 1, "resource balances survive JSON")
	var corrupt: Dictionary = before.duplicate(true)
	corrupt.items.metal = 99
	_check(not loaded.restore(corrupt).ok, "tampered balance fails journal reconciliation")
	_check(VALUES.equivalent(loaded.snapshot(), before), "invalid resource load is atomic")
	corrupt = before.duplicate(true)
	corrupt.ledger.append(corrupt.ledger[0])
	_check(not loaded.restore(corrupt).ok, "duplicate journal identities rejected")
	_near(account.mass_kg(), 2.3, 0.000001, "inventory mass derives from remaining physical items")

func _test_survival() -> void:
	var environment: Dictionary = {"pressure_pa": 101325.0, "oxygen_partial_pa": 21200.0, "temperature_k": 293.15, "radiation_sv_s": 0.0}
	var suit: RefCounted = SURVIVAL.new()
	_check(suit.set_difficulty("standard").ok, "standard survival profile")
	_check(suit.advance(3600.0, environment).ok, "hour exposure accepted")
	_near(float(suit.state.oxygen_mol), 8.0 - 0.0006 * 3600.0, 0.000001, "oxygen consumption is an hours-scale finite supply")
	_check(float(suit.state.health) == 100.0, "ordinary hour in intact suit is safe")
	_near(float(suit.ledger.initial_oxygen_mol) - float(suit.ledger.oxygen_metabolized_mol) - float(suit.ledger.oxygen_leaked_mol), float(suit.state.oxygen_mol), 0.000001, "closed suit oxygen ledger")
	_near(float(suit.ledger.initial_battery_j) - float(suit.ledger.battery_consumed_j), float(suit.state.battery_j), 0.001, "battery ledger")
	var subdivided: RefCounted = SURVIVAL.new()
	subdivided.set_difficulty("standard")
	for i: int in range(3600):
		subdivided.advance(1.0, environment)
	_near(float(subdivided.state.oxygen_mol), float(suit.state.oxygen_mol), 0.000001, "exposure subdivision oxygen")
	_near(float(subdivided.state.core_temperature_k), float(suit.state.core_temperature_k), 0.000001, "exposure subdivision thermal")
	var relaxed: RefCounted = SURVIVAL.new()
	relaxed.advance(3600.0, environment)
	_check(float(relaxed.state.oxygen_mol) > float(suit.state.oxygen_mol), "relaxed mode extends expeditions")
	var snapshot: Dictionary = suit.snapshot()
	_check(not suit.set_difficulty("unavailable").ok and suit.snapshot() == snapshot, "invalid difficulty cannot reset supplies")
	_check(not suit.advance(-1.0, environment).ok and suit.snapshot() == snapshot, "negative time rejected atomically")
	_check(not suit.advance(1.0, {"pressure_pa": NAN}).ok and suit.snapshot() == snapshot, "nonfinite exposure rejected atomically")
	var leaked: RefCounted = SURVIVAL.new()
	leaked.set_difficulty("standard")
	leaked.apply_damage(0.0, 0.8)
	leaked.advance(120.0, {"pressure_pa": 0.0, "oxygen_partial_pa": 0.0, "temperature_k": 180.0})
	_check(float(leaked.ledger.oxygen_leaked_mol) > 0.0, "vacuum seal damage loses actual oxygen")
	_check(float(leaked.state.health) < 100.0 and float(leaked.state.hypoxia_s) > 0.0, "loss of suit pressure has survival consequence")
	_near(8.0 - float(leaked.ledger.oxygen_metabolized_mol) - float(leaked.ledger.oxygen_leaked_mol), float(leaked.state.oxygen_mol), 0.000001, "leaky suit mass remains accounted")
	var irradiated: RefCounted = SURVIVAL.new()
	irradiated.advance(60.0, {"pressure_pa": 100000.0, "oxygen_partial_pa": 21000.0, "temperature_k": 293.15, "radiation_sv_s": 0.01})
	_near(float(irradiated.state.radiation_dose_sv), 0.42, 0.000001, "shielded exposure integrates dose")
	_check(float(irradiated.state.health) < 100.0, "radiation dose has game consequence")
	var reloaded: RefCounted = SURVIVAL.new()
	_check(reloaded.restore(JSON.parse_string(JSON.stringify(suit.snapshot()))).ok, "survival JSON round trip")
	var corrupt: Dictionary = suit.snapshot()
	corrupt.state.oxygen_mol = 8.0
	_check(not reloaded.restore(corrupt).ok, "gas creation on restore rejected")
	corrupt = suit.snapshot()
	corrupt.ledger.oxygen_added_mol = -1.0
	corrupt.state.oxygen_mol -= 1.0
	_check(not reloaded.restore(corrupt).ok, "negative but self-consistent gas source rejected")
	corrupt = suit.snapshot()
	corrupt.state.core_temperature_k += 1.0
	_check(not reloaded.restore(corrupt).ok, "invented thermal energy rejected")
	corrupt = suit.snapshot()
	corrupt.state.co2_waste_mol += 1.0
	_check(not reloaded.restore(corrupt).ok, "metabolic gas waste must reconcile")
	_check(not suit.refill_oxygen(100.0).ok, "suit overfill rejected")
	_check(suit.refill_oxygen(0.5).ok, "bounded actual refill")
	_near(float(suit.ledger.oxygen_added_mol), 0.5, 0.000001, "refill external source ledger")

func _test_expedition() -> void:
	var world: Dictionary = _world()
	var game: RefCounted = GAME.new()
	var sim: RefCounted = InfrastructureFixture.new()
	sim.setup(world)
	_check(game.setup(world).ok, "expedition setup")
	game.set_infrastructure_bridge(Callable(sim, "command"))
	_check(game.refresh_environment(sim.env).ok, "environment bridge")
	_check(not game.enter_compartment("anchorage:refuge").ok, "arbitrary compartment teleport rejected")
	_check(not game.enter_compartment("anchorage:vestibule").ok, "closed physical hatch blocks traversal")
	sim.open_edge("anchorage:dock", "anchorage:vestibule")
	game.refresh_environment(sim.env)
	game.world.traversal = [{"connection_id": "hatch:dock:vestibule", "blocked": true}]
	_check(not game.enter_compartment("anchorage:vestibule").ok, "blocked traversal cannot be bypassed through gas graph")
	game.world.erase("traversal")
	_walk(game, sim, "vestibule")
	_walk(game, sim, "workshop")
	_check(not game.perform("salvage", "anchorage:bypass_salvage").ok, "remote salvage rejected")
	_check(game.perform("salvage", "anchorage:workshop_salvage").ok, "workshop salvage")
	_check(game.inventory.count("fuse") == 1, "actual replacement fuse recovered")
	_check(not game.perform("salvage", "anchorage:workshop_salvage").ok, "salvage source cannot duplicate")
	_check(not game.perform("decipher", "anchorage:workshop_record").ok, "knowledge requires observed evidence")
	_check(game.perform("observe", "anchorage:workshop_record").ok, "observe service markings")
	_check(game.perform("decipher", "anchorage:workshop_record").ok, "interpret coolant routing")
	_check(game.knowledge.has("coolant_route"), "knowledge persists as operational relationship")
	_check(game.perform("inspect").compartment.pressure_pa == 101325.0, "inspection displays actual environment")
	_walk(game, sim, "switchroom")
	_check(not game.perform("replace_fuse").ok, "component replacement requires diagnosis")
	_check(game.perform("diagnose", "anchorage:generator").ok, "real machine diagnosis")
	var before_count: int = game.inventory.count("fuse")
	var original_transactions: Dictionary = game.inventory.transactions.duplicate(true)
	for i: int in range(10000):
		game.inventory.transactions["capacity-fixture:" + str(i)] = true
	var calls_before: int = sim.history.size()
	_check(not game.perform("replace_fuse").ok, "resource journal capacity rejects infrastructure work before mutation")
	_check(sim.history.size() == calls_before and sim.env.machines["anchorage:generator"].damaged and game.inventory.count("fuse") == before_count, "journal rejection issues no physical command and spends no resource")
	_check(game.perform("isolate_generator").ok and not sim.env.machines["anchorage:generator"].enabled, "resource capacity cannot block a resource-free emergency isolation")
	game.perform("restart_generator")
	game.inventory.transactions = original_transactions
	sim.reject_next = true
	_check(not game.perform("replace_fuse").ok, "authoritative simulation may reject repair")
	_check(game.inventory.count("fuse") == before_count and sim.env.machines["anchorage:generator"].damaged, "rejected repair loses no item and changes no machinery")
	_check(game.perform("replace_fuse").ok, "accepted repair transaction")
	_check(game.inventory.count("fuse") == 0 and not sim.env.machines["anchorage:generator"].damaged, "repair consumes exactly one fuse and changes physical machine")
	_check(not game.perform("replace_fuse").ok, "intact machinery cannot consume another component")
	_check(game.perform("isolate_generator").ok and not sim.env.machines["anchorage:generator"].enabled, "hot source can be isolated through actual command")
	_check(game.perform("reroute_power").ok and sim.env.power_links["anchorage:bus_tie"].closed, "finite reserve power can be rerouted through actual connection")
	_check(game.perform("restart_generator").ok and sim.env.machines["anchorage:generator"].enabled, "isolated source can be re-enabled")
	_check(game.perform("reset_breaker").ok and sim.env.circuits["anchorage:service_bus"].breaker_closed, "power reconnection changes real circuit")
	_check(game.perform("supply_archive").ok and sim.env.machines["anchorage:ventilator"].target_compartment_id == "anchorage:archive", "knowledge reroutes real atmosphere supply to archive")
	_check(game.perform("supply_refuge").ok and sim.env.machines["anchorage:ventilator"].target_compartment_id == "anchorage:refuge", "knowledge reroutes same finite source to refuge")
	sim.env.machines["anchorage:generator"].tripped = true
	sim.env.machines["anchorage:generator"].temperature_k = 370.0
	game.refresh_environment(sim.env)
	_check(not game.perform("reset_thermal_trip").ok, "hot generator cannot clear thermal latch")
	sim.env.machines["anchorage:generator"].temperature_k = 320.0
	game.refresh_environment(sim.env)
	_check(game.perform("reset_thermal_trip").ok and not sim.env.machines["anchorage:generator"].tripped, "cooled generator latch resets")
	_walk(game, sim, "workshop")
	_walk(game, sim, "service_bypass")
	_check(game.perform("salvage", "anchorage:bypass_salvage").ok, "alternative route supplies coolant repair")
	_walk(game, sim, "workshop")
	_walk(game, sim, "switchroom")
	_walk(game, sim, "coolant_gallery")
	_check(game.perform("repair_coolant").ok and not sim.env.pipes["anchorage:coolant_return"].damaged, "identified pipe is physically sealed")
	_check(game.inventory.count("coolant_patch") == 0, "pipe sleeve is consumed")
	_check(not game.perform("repair_coolant").ok, "configured leak potential does not imply repaired pipe is still damaged")
	_check(not game.perform("refill_coolant").ok and game.inventory.count("coolant_canister") == 1, "overcapacity refill preserves finite canister")
	sim.env.reservoirs["anchorage:coolant_reservoir"].mass_kg = 5.0
	game.refresh_environment(sim.env)
	_check(game.perform("refill_coolant").ok, "finite emergency coolant recovery")
	_check(game.inventory.count("coolant_canister") == 0, "coolant source consumed once")
	_near(float(sim.env.reservoirs["anchorage:coolant_reservoir"].mass_kg), 25.0, 0.000001, "coolant source adds exactly20kg")
	_walk(game, sim, "archive")
	sim.open_edge(str(game.player.sector_id), "anchorage:machine_vault")
	game.refresh_environment(sim.env)
	_check(not game.enter_compartment("anchorage:machine_vault").ok, "unknown vault operating sequence blocks access even with open physical hatch")
	_check(game.perform("observe", "anchorage:archive_record").ok, "record physical archive evidence")
	_check(game.perform("decipher", "anchorage:archive_record").ok, "earlier routing knowledge interprets service cadence")
	_check(game.enter_compartment("anchorage:machine_vault").ok, "knowledge unlocks real traversal")
	_check(game.perform("authenticate_security").ok, "local learned service handshake")
	_check(game.perform("salvage", "anchorage:vault_salvage").ok, "identified valuable equipment recovered")
	_check(game.inventory.count("ancient_coupler") == 1, "knowledge recovery grants tangible equipment")
	_walk(game, sim, "refuge")
	sim.env.compartments["anchorage:refuge"].pressure_pa = 20000.0
	sim.env.compartments["anchorage:refuge"].oxygen_partial_pa = 4200.0
	game.refresh_environment(sim.env)
	_check(not game.perform("establish_refuge", "anchorage:refuge_mount").ok, "unsafe room cannot become magical shelter")
	sim.env.compartments["anchorage:refuge"].pressure_pa = 101325.0
	sim.env.compartments["anchorage:refuge"].oxygen_partial_pa = 21000.0
	_check(game.advance(29.0, sim.env).ok, "safe atmosphere interval")
	_check(not game.perform("establish_refuge", "anchorage:refuge_mount").ok, "shelter requires sustained safe interval")
	game.advance(1.0, sim.env)
	_check(game.perform("establish_refuge", "anchorage:refuge_mount").ok, "actual safe environment and materials establish foothold")
	_check(game.construction.placements.has("anchorage:refuge_mount"), "shelter has stable placement entity")
	_check(game.construction.placements["anchorage:refuge_mount"].physics_domain == "none", "construction does not claim physical attachment authority")
	var metal_after: int = game.inventory.count("metal")
	_check(not game.perform("establish_refuge", "anchorage:refuge_mount").ok and game.inventory.count("metal") == metal_after, "repeated shelter construction cannot consume or refund resources")
	_check(game.safe_compartments["anchorage:refuge"].currently_safe, "safe foothold records current condition")
	sim.env.compartments["anchorage:refuge"].oxygen_partial_pa = 3000.0
	game.advance(1.0, sim.env)
	_check(not game.safe_compartments["anchorage:refuge"].currently_safe and float(game.safe_dwell_s["anchorage:refuge"]) == 0.0, "restored shelter becomes unsafe when atmosphere degrades")
	original_transactions = game.inventory.transactions.duplicate(true)
	for i: int in range(10000):
		game.inventory.transactions["capacity-fixture:" + str(i)] = true
	var suit_before: Dictionary = game.survival.snapshot()
	_check(not game.perform("refill_oxygen").ok and game.survival.snapshot() == suit_before, "failed consumable journal preflight cannot grant free oxygen")
	game.inventory.transactions = original_transactions
	_check(game.perform("refill_oxygen").ok and game.inventory.count("oxygen_cartridge") == 0, "actual suit oxygen cartridge consumed once")
	_check(float(game.consumable_ledger.oxygen_discarded_mol) > 0.0, "unused cartridge gas is an explicit persistent sink")
	_check(game.perform("replace_battery").ok and game.inventory.count("battery") == 0, "finite suit battery replacement")
	_check(float(game.consumable_ledger.battery_discarded_j) > 0.0, "removed battery energy has an explicit sink")
	var saved: Dictionary = game.snapshot()
	var restored: RefCounted = GAME.new()
	var restore_receipt: Dictionary = restored.restore(JSON.parse_string(JSON.stringify(saved)), world)
	_check(restore_receipt.ok, "complete gameplay JSON round trip: " + str(restore_receipt.get("reason", "")))
	_check(VALUES.equivalent(restored.snapshot(), saved), "persistent inventory, knowledge, machines links and inhabitants round trip")
	_check(not restored.perform("restore_ventilation").ok, "restored bridge must be explicitly rebound")
	var before: Dictionary = restored.snapshot()
	var corrupt: Dictionary = saved.duplicate(true)
	corrupt.player.sector_id = "missing:content"
	_check(not restored.restore(corrupt, world).ok and restored.snapshot() == before, "unavailable sector rejected without live mutation")
	corrupt = saved.duplicate(true)
	corrupt.inventory.items.metal += 100
	_check(not restored.restore(corrupt, world).ok and restored.snapshot() == before, "corrupt resource state rejected atomically")
	corrupt = saved.duplicate(true)
	corrupt.knowledge["invented_knowledge"] = {"discovery_id": "missing", "observed_s": 1.0}
	_check(not restored.restore(corrupt, world).ok, "knowledge cannot appear without physical evidence")
	corrupt = saved.duplicate(true)
	corrupt.inventory.items.metal += 99
	corrupt.inventory.ledger.append({"id": "salvage:invented", "reason": "forged source", "debit": {}, "credit": {"metal": 99}})
	corrupt.inventory.transactions["salvage:invented"] = true
	_check(not restored.restore(corrupt, world).ok, "self-consistent free inventory credit requires actual authored source")
	corrupt = saved.duplicate(true)
	corrupt.inventory.items.metal += 99
	corrupt.inventory.ledger[0].credit.metal = 99
	_check(not restored.restore(corrupt, world).ok, "self-consistent forged initial provisioning rejected")
	corrupt = saved.duplicate(true)
	corrupt.salvaged.erase("anchorage:workshop_salvage")
	_check(not restored.restore(corrupt, world).ok, "journal credit requires persistent source depletion")
	corrupt = saved.duplicate(true)
	corrupt.consumable_ledger.oxygen_discarded_mol += 1.0
	_check(not restored.restore(corrupt, world).ok, "consumable gas source and discarded sink must reconcile")
	corrupt = saved.duplicate(true)
	corrupt.autonomy.actors["anchorage:robot"].repair_parts = 100
	_check(not restored.restore(corrupt, world).ok, "robot cannot acquire arbitrary spare parts through a save")
	corrupt = saved.duplicate(true)
	corrupt.discoveries["anchorage:workshop_record"].observed_s = float(saved.time_s) + 100.0
	_check(not restored.restore(corrupt, world).ok, "future archaeology observations rejected")
	corrupt = saved.duplicate(true)
	corrupt.construction.placements["anchorage:refuge_mount"].pose_m.position_xyz[0] += 1.0
	_check(not restored.restore(corrupt, world).ok, "construction cannot migrate outside its authored slot")
	corrupt = saved.duplicate(true)
	corrupt.construction.placements["anchorage:refuge_mount"].mass_kg = 99999.0
	_check(not restored.restore(corrupt, world).ok, "construction cannot invent mass or claim physical attachment")
	corrupt = saved.duplicate(true)
	corrupt.survival.state.elapsed_s += 1.0
	_check(not restored.restore(corrupt, world).ok, "survival elapsed time cannot drift from gameplay clock")
	corrupt = saved.duplicate(true)
	corrupt.autonomy.elapsed_s += 1.0
	_check(not restored.restore(corrupt, world).ok, "inhabitant elapsed time cannot drift from gameplay clock")
	corrupt = saved.duplicate(true)
	var future_tick: int = int(float(saved.time_s) * 60.0) + 1
	var future_damage: RefCounted = DAMAGE.new()
	var future_suit: RefCounted = SURVIVAL.new()
	var future_impact: Dictionary = {"schema_version": 1, "event_type": "physical_impact", "entity_id": "player:explorer", "tick": future_tick, "sequence": 1, "generation": 0, "payload": {"impact_id": "future:impact", "source_entity_id": "source", "authority": "2d", "energy_j": 1.0, "expected_damage_generation": 0}}
	_check(future_damage.apply_impact(future_impact, future_suit, future_tick, 0).ok, "future-clock fixture is otherwise a valid confirmed impact")
	corrupt.damage = future_damage.snapshot()
	_check(not restored.restore(corrupt, world).ok, "physical impact history cannot extend past saved gameplay time")
	restored.refresh_environment(sim.env)
	restored.set_infrastructure_bridge(Callable(sim, "command"))
	_check(restored.perform("set_difficulty", "", {"difficulty": "demanding"}).ok, "survival configuration remains accessible after reload")
	var sequence: int = int(restored.action_sequence) + 1
	_check(restored.perform("inspect", "", {"sequence": sequence}).ok, "explicit input sequence accepted")
	_check(not restored.perform("inspect", "", {"sequence": sequence}).ok, "duplicate input sequence rejected")
	_check(not restored.perform("inspect", "", {"expected_generation": -1}).ok, "stale gameplay generation rejected")
	var stamped: Array = game.take_events()
	_check(not stamped.is_empty() and stamped[0].has("tick") and stamped[0].has("sequence"), "gameplay events use shared tick and sequence envelope")
	var requests: Array = game.take_physical_requests()
	var has_attachment: bool = false
	var has_mass_update: bool = false
	for request: Dictionary in requests:
		has_attachment = has_attachment or request.event_type == "construction_attachment_request"
		has_mass_update = has_mass_update or request.event_type == "inventory_mass_update_request"
	_check(has_attachment, "construction emits explicit downstream physics request")
	_check(has_mass_update, "salvage and consumption notify physical inventory mass owner")
	_check(game.available_actions().size() > 0, "contextual actions remain available")

func _test_autonomy() -> void:
	var world: Dictionary = _world()
	var sim: RefCounted = InfrastructureFixture.new()
	sim.setup(world)
	sim.env.compartments["anchorage:coolant_gallery"].oxygen_partial_pa = 2000.0
	sim.open_edge("anchorage:coolant_gallery", "anchorage:archive")
	var actors: RefCounted = AUTONOMY.new()
	_check(actors.setup(world).ok, "three autonomous inhabitants configured")
	_check(actors.actors.size() == 3, "only representative inhabitants are instantiated")
	actors.advance(1.0, sim.env, "anchorage:dock")
	_check(actors.actors["anchorage:survivor"].sector_id == "anchorage:archive", "survivor evacuates genuine hypoxic compartment through accessible route")
	var security: Dictionary = actors.actors["anchorage:security"]
	_check(str(security.last_seen_player_sector).is_empty(), "security cannot perceive distant player")
	_check(actors.take_physics_requests().is_empty(), "no attack without local observation")
	actors.advance(1.0, sim.env, "anchorage:machine_vault")
	_check(str(security.last_seen_player_sector) == "anchorage:machine_vault", "security records actual local observation")
	_check(actors.take_physics_requests().size() == 1, "security emits a physical attack request for local target")
	actors.advance(7.0, sim.env, "anchorage:dock")
	_check(str(security.last_seen_player_sector).is_empty(), "security observation expires instead of following omnisciently")
	_check(actors.take_physics_requests().is_empty(), "security cannot continue firing through closed sectors")
	_check(actors.authorize_security("anchorage:machine_vault").ok, "recognized local service handshake")
	actors.advance(1.0, sim.env, "anchorage:machine_vault")
	_check(actors.take_physics_requests().is_empty(), "understood machine protocol changes hostile behaviour")
	var game: RefCounted = GAME.new()
	game.setup(world)
	game.set_infrastructure_bridge(Callable(sim, "command"))
	game.autonomy.actors["anchorage:robot"].sector_id = "anchorage:coolant_gallery"
	sim.env.machines["anchorage:coolant_pump"].damaged = true
	game.advance(1.0, sim.env)
	_check(not sim.env.machines["anchorage:coolant_pump"].damaged, "maintenance robot repairs an actual local fault")
	_check(int(game.autonomy.actors["anchorage:robot"].repair_parts) == 0, "robot consumes finite maintenance supply")
	sim.env.machines["anchorage:coolant_pump"].damaged = true
	game.advance(1.0, sim.env)
	_check(sim.env.machines["anchorage:coolant_pump"].damaged, "robot cannot invent another replacement part")
	_check(int(game.autonomy.actors["anchorage:robot"].repairs) == 1, "robot repair history persists")
	var restored: RefCounted = AUTONOMY.new()
	_check(restored.restore(JSON.parse_string(JSON.stringify(actors.snapshot())), world).ok, "local NPC observations persist")
	_check(VALUES.equivalent(restored.snapshot(), actors.snapshot()), "NPC needs, goal, memory, authorization round trip")
	var corrupt: Dictionary = actors.snapshot()
	corrupt.actors["anchorage:robot"].sector_id = "unavailable"
	_check(not restored.restore(corrupt, world).ok, "NPC unavailable sector rejected")
	corrupt = actors.snapshot()
	corrupt.actors["anchorage:robot"].repair_parts = 2
	_check(not restored.restore(corrupt, world).ok, "NPC part ledger excludes item creation")
	corrupt = actors.snapshot()
	corrupt.actors["anchorage:robot"].energy_j = 3600000.0
	_check(not restored.restore(corrupt, world).ok, "NPC battery capacity validated")

func _test_functional_construction() -> void:
	var world: Dictionary = _world()
	world.construction_slots.append({"id": "anchorage:workshop_beacon_mount", "sector_id": "anchorage:workshop", "position_m": [7.0, 1.0, 0.0], "allowed": ["beacon"]})
	var sim: RefCounted = InfrastructureFixture.new()
	sim.setup(world)
	var game: RefCounted = GAME.new()
	_check(game.setup(world, "anchorage:workshop").ok, "construction expedition setup")
	game.set_infrastructure_bridge(Callable(sim, "command"))
	game.refresh_environment(sim.env)
	_check(game.perform("salvage", "anchorage:workshop_salvage").ok, "construction starts from actual salvage")
	game.perform("observe", "anchorage:workshop_record")
	game.perform("decipher", "anchorage:workshop_record")
	_check(game.perform("construct", "anchorage:workshop_mount", {"recipe": "storage"}).ok, "material-backed storage construction")
	_check(game.inventory.count("metal") == 2, "storage consumes two alloy units")
	_check(game.perform("store_items", "anchorage:workshop_mount").ok, "cache accepts carried salvage")
	_check(game.inventory.count("metal") == 0 and int(game.construction.placements["anchorage:workshop_mount"].state.stored_items.metal) == 2, "deposit transfers inventory without creation")
	_near(float(game.construction.placements["anchorage:workshop_mount"].mass_kg), 3.2, 0.000001, "cache mass includes deposited physical resources")
	var before: Dictionary = game.snapshot()
	_check(not game.perform("retrieve_items", "anchorage:workshop_mount", {"items": {"metal": 3}}).ok, "cache cannot overdraw")
	_check(game.inventory.count("metal") == 0 and int(game.construction.placements["anchorage:workshop_mount"].state.stored_items.metal) == 2, "failed withdrawal is atomic")
	_check(game.perform("retrieve_items", "anchorage:workshop_mount", {"items": {"metal": 1}}).ok, "partial withdrawal")
	_near(float(game.construction.placements["anchorage:workshop_mount"].mass_kg), 2.4, 0.000001, "cache mass follows withdrawal")
	var reloaded: RefCounted = GAME.new()
	_check(reloaded.restore(JSON.parse_string(JSON.stringify(game.snapshot())), world).ok, "stored resources round trip through source-backed journal")
	var corrupt: Dictionary = game.snapshot()
	corrupt.construction.placements["anchorage:workshop_mount"].state.stored_items.metal += 1
	corrupt.construction.placements["anchorage:workshop_mount"].mass_kg += 0.8
	_check(not reloaded.restore(corrupt, world).ok, "self-consistent cache mass cannot hide invented stored material")
	_check(game.perform("retrieve_items", "anchorage:workshop_mount").ok, "retrieve remaining cache contents")
	_check(game.inventory.count("metal") == 2 and game.construction.placements["anchorage:workshop_mount"].state.stored_items.is_empty(), "empty cache reconciles after full withdrawal")
	_check(not game.perform("construct", "anchorage:workshop_beacon_mount", {"recipe": "beacon"}).ok, "service beacon requires actual archaeological understanding and recovered interface")
	_walk(game, sim, "service_bypass")
	_walk(game, sim, "archive")
	game.perform("observe", "anchorage:archive_record")
	game.perform("decipher", "anchorage:archive_record")
	_walk(game, sim, "machine_vault")
	game.perform("authenticate_security")
	_check(game.perform("salvage", "anchorage:vault_salvage").ok, "recover compatible ancient interface")
	_walk(game, sim, "archive")
	_walk(game, sim, "service_bypass")
	_walk(game, sim, "workshop")
	_check(game.perform("construct", "anchorage:workshop_beacon_mount", {"recipe": "beacon"}).ok, "understood coupler becomes a functional service beacon")
	_check(game.inventory.count("battery") == 0 and game.inventory.count("sensor") == 0 and game.inventory.count("ancient_coupler") == 0, "beacon consumes a real battery sensor and coupler")
	var beacon: Dictionary = game.construction.placements["anchorage:workshop_beacon_mount"]
	_near(float(beacon.mass_kg), 3.7, 0.000001, "beacon construction mass equals consumed resources")
	sim.open_edge("anchorage:coolant_gallery", "anchorage:switchroom")
	sim.open_edge("anchorage:switchroom", "anchorage:workshop")
	_check(game.advance(1.0, sim.env).ok, "powered beacon update")
	_near(float(beacon.state.battery_j), 1799998.0, 0.000001, "beacon consumes explicit two watts")
	_check(beacon.state.last_report.environment.pressure_pa == sim.env.compartments["anchorage:workshop"].pressure_pa, "beacon reports actual local environment")
	_check(game.autonomy.actors["anchorage:survivor"].sector_id == "anchorage:switchroom" and game.autonomy.actors["anchorage:survivor"].goal == "follow_powered_service_beacon", "real beacon guides survivor through an observed safe immediate route")
	_check(game.perform("set_beacon", "anchorage:workshop_beacon_mount", {"enabled": false}).ok, "beacon can be isolated through normal actions")
	_check(not game.perform("set_beacon", "anchorage:workshop_beacon_mount", {"enabled": "false"}).ok, "beacon rejects ambiguous string state")
	var battery_before: float = float(beacon.state.battery_j)
	game.advance(5.0, sim.env)
	_near(float(beacon.state.battery_j), battery_before, 0.000001, "isolated beacon draws no energy")
	_check(beacon.state.last_report.is_empty(), "isolated beacon provides no live telemetry")
	_check(game.perform("set_beacon", "anchorage:workshop_beacon_mount", {"enabled": true}).ok, "beacon can resume from remaining finite reserve")
	game.advance(5.0, sim.env)
	_near(float(beacon.state.battery_j) + float(beacon.state.discharged_j), 1800000.0, 0.000001, "beacon energy ledger closes")
	_check(reloaded.restore(JSON.parse_string(JSON.stringify(game.snapshot())), world).ok, "functional cache and beacon persist with exact resource provenance")
	corrupt = game.snapshot()
	corrupt.construction.placements["anchorage:workshop_beacon_mount"].state.battery_j += 100.0
	_check(not reloaded.restore(corrupt, world).ok, "beacon cannot gain unaccounted stored energy on reload")
	var exposed: Dictionary = {}
	for action: Dictionary in game.available_actions():
		exposed[str(action.id)] = action
	_check(exposed.has("refill_oxygen") and exposed.has("replace_battery") and exposed.has("repair_suit") and exposed.has("treat_injury"), "all suit servicing appears in contextual controls")
	_check(exposed.has("store_items") and exposed.has("retrieve_items") and exposed.has("set_beacon"), "functional construction controls remain accessible")
	_check(exposed["set_beacon"].params.has("enabled"), "action records carry explicit operation parameters")

func _test_damage() -> void:
	var suit: RefCounted = SURVIVAL.new()
	var damage: RefCounted = DAMAGE.new()
	_check(not damage.apply_impact({"event_type": "physical_attack_request", "target_entity_id": "player:explorer"}, suit, 100, 7).ok, "aim request is not an authoritative hit")
	var receipt: Dictionary = {"schema_version": 1, "event_type": "physical_impact", "entity_id": "player:explorer", "tick": 100, "sequence": 1, "generation": 7, "payload": {"impact_id": "test:impact", "source_entity_id": "anchorage:security", "expected_damage_generation": 0, "authority": "2d", "energy_j": 40.0}}
	_check(damage.apply_impact(receipt, suit, 100, 7).ok, "normalized physical authority impact accepted with current clock and body generation")
	_near(float(suit.state.health), 98.0, 0.000001, "energy-mapped game injury")
	var before: Dictionary = suit.snapshot()
	_check(not damage.apply_impact(receipt, suit, 100, 7).ok and suit.snapshot() == before, "duplicate impact cannot injure twice")
	receipt.payload.impact_id = "test:second"
	receipt.payload.expected_damage_generation = 1
	_check(not damage.apply_impact(receipt, suit, 100, 7).ok, "renaming a replayed source impact does not bypass sequence fence")
	receipt.sequence = 2
	receipt.tick = 99
	_check(not damage.apply_impact(receipt, suit, 100, 7).ok, "older physical source tick rejected")
	receipt.tick = 101
	_check(not damage.apply_impact(receipt, suit, 100, 7).ok, "future physical impact rejected")
	_check(not damage.apply_impact(receipt, suit, 300, 7).ok, "old queued impact expires even with a new identity and sequence")
	var fresh: RefCounted = DAMAGE.new()
	var delayed: Dictionary = receipt.duplicate(true)
	delayed.payload.expected_damage_generation = 0
	_check(not fresh.apply_impact(delayed, suit, 1000, 7).ok, "an old first impact is also rejected against the caller's physical clock")
	_check(not damage.apply_impact(receipt, suit, 101, 8).ok, "retired physical-body generation cannot damage replacement body")
	receipt.payload.authority = "renderer"
	_check(not damage.apply_impact(receipt, suit, 101, 7).ok, "presentation cannot claim physics authority")
	receipt.payload.authority = "3d"
	receipt.generation = 8
	receipt.sequence = 1
	receipt.tick = 120
	_check(damage.apply_impact(receipt, suit, 120, 8).ok, "new physical domain and generation use their own source sequence with same damage journal")
	var restored: RefCounted = DAMAGE.new()
	_check(restored.restore(damage.snapshot()).ok, "damage replay fence persists")
	var lowered_fence: Dictionary = damage.snapshot()
	lowered_fence.sources.erase("2d|anchorage:security")
	_check(not restored.restore(lowered_fence).ok, "removing a persisted source replay fence is detected from confirmed impacts")
	lowered_fence = damage.snapshot()
	lowered_fence.sources["3d|anchorage:security"].sequence = 2
	_check(not restored.restore(lowered_fence).ok, "altered source sequence cannot disagree with historical impact receipts")
	before = suit.snapshot()
	receipt.payload.impact_id = "test:renamed-after-load"
	receipt.payload.expected_damage_generation = 2
	_check(not restored.apply_impact(receipt, suit, 120, 8).ok and suit.snapshot() == before, "source sequence replay remains rejected after reload")
	receipt.sequence = 2
	receipt.tick = NAN
	_check(not restored.apply_impact(receipt, suit, 120, 8).ok, "nonfinite event tick rejected before numeric conversion")
	var migrated: RefCounted = DAMAGE.new()
	_check(migrated.restore({"schema_version": 1, "generation": 0, "accepted_impacts": {}}).ok, "empty early experimental impact history migrates losslessly")
	_check(VALUES.nonnegative_integer(1080000), "five-hour fixed-tick IDs are not confused with bounded item counts")

func _walk(game: RefCounted, sim: RefCounted, alias: String) -> void:
	var destination: String = "anchorage:" + alias
	_check(sim.open_edge(str(game.player.sector_id), destination), "route exists to " + alias)
	var refreshed: Dictionary = game.refresh_environment(sim.env)
	_check(refreshed.ok, "live snapshot for " + alias + ": " + str(refreshed.get("reason", "")))
	var entered: Dictionary = game.enter_compartment(destination)
	_check(entered.ok, "traverse adjacent open route to " + alias + ": " + str(entered.get("reason", "")))

func _world() -> Dictionary:
	var roles: Dictionary = {}
	var compartments: Array = []
	var sectors: Array = []
	for alias: String in ["dock", "vestibule", "workshop", "switchroom", "coolant_gallery", "archive", "machine_vault", "refuge", "service_bypass", "scar"]:
		var id: String = "anchorage:" + alias
		roles[alias] = id
		compartments.append({"id": id, "volume_m3": 100.0, "temperature_k": 293.15, "gas_mol": {"O2": 800.0, "N2": 3000.0}})
		sectors.append({"id": id, "label": alias.capitalize()})
	var connections: Array = []
	for pair: Array in [["dock", "vestibule"], ["vestibule", "workshop"], ["workshop", "switchroom"], ["switchroom", "coolant_gallery"], ["coolant_gallery", "archive"], ["archive", "machine_vault"], ["machine_vault", "refuge"], ["workshop", "service_bypass"], ["service_bypass", "archive"], ["coolant_gallery", "scar"]]:
		connections.append({"id": "hatch:" + str(pair[0]) + ":" + str(pair[1]), "a": roles[pair[0]], "b": roles[pair[1]], "area_m2": 1.0, "open_fraction": 0.0})
	return {
		"schema_version": 1, "world_id": "test:anchorage", "roles": roles,
		"start_sector_id": roles.dock, "sectors": sectors,
		"graph": {"schema_version": 1, "graph_id": "test:graph", "compartments": compartments, "connections": connections},
		"resources": [
			{"id": "anchorage:workshop_salvage", "sector_id": roles.workshop, "label": "Service crate", "items": {"fuse": 1, "metal": 4, "sealant": 2}},
			{"id": "anchorage:bypass_salvage", "sector_id": roles.service_bypass, "label": "Repair locker", "items": {"coolant_patch": 1, "coolant_canister": 1, "metal": 2}},
			{"id": "anchorage:vault_salvage", "sector_id": roles.machine_vault, "label": "Isolated coupler", "items": {"ancient_coupler": 1, "data_core": 1}, "requires_knowledge": "vault_protocol"}
		],
		"discoveries": [
			{"id": "anchorage:workshop_record", "sector_id": roles.workshop, "label": "Overwritten service marks", "observation": "A newer return line crosses an older conduit.", "knowledge_id": "coolant_route", "unlocks": ["repair_coolant"]},
			{"id": "anchorage:archive_record", "sector_id": roles.archive, "label": "Layered service record", "observation": "The worn cadence repeats beneath the recent annotations.", "knowledge_id": "vault_protocol", "unlocks": ["vault_access", "authenticate_security"]}
		],
		"inhabitants": [
			{"id": "anchorage:survivor", "kind": "survivor", "sector_id": roles.coolant_gallery, "label": "Stranded surveyor"},
			{"id": "anchorage:robot", "kind": "maintenance_robot", "sector_id": roles.switchroom, "label": "Service automaton"},
			{"id": "anchorage:security", "kind": "security", "sector_id": roles.machine_vault, "label": "Obsolete defence"}
		],
		"construction_slots": [
			{"id": "anchorage:refuge_mount", "sector_id": roles.refuge, "position_m": [4.0, 1.0, 0.0], "allowed": ["shelter", "storage", "beacon"]},
			{"id": "anchorage:workshop_mount", "sector_id": roles.workshop, "position_m": [3.0, 1.0, 0.0], "allowed": ["storage", "beacon"]}
		]
	}
