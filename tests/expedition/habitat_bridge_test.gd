extends SceneTree
## Isolated transaction/clock/recovery tests. OwnerProbe deliberately supplies
## completed snapshot/receipt samples. It is NOT physical integration evidence;
## the native campaign exercises the actual owner separately.
const Bridge = preload("res://gameplay/expedition/expedition_bridge.gd")
const JsonContract = preload("res://core/persistence/json_contract.gd")
var checks: int = 0
var failures: Array = []

class OwnerProbe extends RefCounted:
	var world: Dictionary = {}
	var location: Dictionary = {"entity_id": "player:explorer", "generation": 0, "tick": 1,
		"sector_id": "anchorage:dock", "physics_domain": "3d", "is_interior": false,
		"position_m": [0.0, 0.0, 0.0], "world_position_m": [0.0, 0.0, 0.0],
		"mass_kg": 100.0, "base_mass_kg": 100.0, "inventory_mass_kg": 0.0, "aboard": false}
	var placements: Dictionary = {}
	var sources: Dictionary = {}
	var transactions: Dictionary = {}
	var hatch_snapshot: Dictionary = {}
	var ledger: Dictionary = {"flight": false, "dock": false}
	var reject_next: bool = false
	var reject_hatch: bool = false
	var reject_restore: bool = false
	var effect_count: int = 0
	func configure(source_world: Dictionary) -> void:
		world = source_world.duplicate(true)
	func location_snapshot() -> Dictionary:
		return location.duplicate(true)
	func sync_hatches(environment: Dictionary) -> Dictionary:
		if reject_hatch:
			return {"ok": false, "reason": "Occupied aperture"}
		hatch_snapshot = environment.duplicate(true)
		return {"ok": true, "receipts": []}
	func apply_habitat_transaction(requests: Array, context: Dictionary) -> Dictionary:
		if reject_next:
			reject_next = false
			return {"ok": false, "reason": "Injected atomic owner refusal"}
		if int(context.expected_actor_generation) != int(location.generation) or int(context.tick) != int(location.tick):
			return {"ok": false, "reason": "Retired physical generation or tick"}
		if transactions.has(str(context.transaction_id)):
			return {"ok": false, "reason": "Duplicate physical transaction"}
		var staged_location: Dictionary = location.duplicate(true)
		var staged_placements: Dictionary = placements.duplicate(true)
		var staged_sources: Dictionary = sources.duplicate(true)
		var receipts: Array = []
		for request: Dictionary in requests:
			match str(request.event_type):
				"inventory_mass_update_request":
					if absf(float(request.payload.previous_inventory_mass_kg) - float(staged_location.inventory_mass_kg)) > 0.000001:
						return {"ok": false, "reason": "Mass precondition differs"}
					if str(context.action_id) == "salvage":
						var source_id: String = str(request.payload.source_entity_id)
						if staged_sources.has(source_id):
							return {"ok": false, "reason": "Source already claimed"}
						staged_sources[source_id] = request.payload.source_items.duplicate(true)
					staged_location.inventory_mass_kg = float(request.payload.inventory_mass_kg)
					staged_location.mass_kg = 100.0 + float(request.payload.inventory_mass_kg)
				"construction_attachment_request":
					if staged_placements.has(str(request.entity_id)):
						return {"ok": false, "reason": "Duplicate body identity"}
					staged_placements[str(request.entity_id)] = request.payload.duplicate(true)
				"construction_mass_update_request":
					if not staged_placements.has(str(request.entity_id)):
						return {"ok": false, "reason": "No physical cache"}
					staged_placements[str(request.entity_id)].mass_kg = float(request.payload.mass_kg)
				"pressure_flow_request", "physical_attack_request":
					effect_count += 1
				_:
					return {"ok": false, "reason": "Unsupported request"}
			receipts.append({"accepted": true, "status": "completed", "event_type": request.event_type, "sequence": request.sequence,
				"entity_id": request.get("entity_id", ""), "graph_id": request.get("graph_id", ""), "generation": request.generation, "tick": request.tick})
		location = staged_location
		placements = staged_placements
		sources = staged_sources
		transactions[str(context.transaction_id)] = true
		return {"ok": true, "transaction_id": context.transaction_id, "receipts": receipts}
	func capture_state() -> Dictionary:
		return {"schema_version": 1, "location": location.duplicate(true), "placements": placements.duplicate(true), "sources": sources.duplicate(true),
			"transactions": transactions.duplicate(true), "ledger": ledger.duplicate(true)}
	func validate_state(data: Dictionary, _world: Dictionary) -> Dictionary:
		if not data.get("location") is Dictionary or str(data.location.get("entity_id", "")) != "player:explorer":
			return {"ok": false, "reason": "Invalid saved body"}
		return {"ok": true}
	func restore_state(data: Dictionary, source_world: Dictionary) -> Dictionary:
		if reject_restore:
			return {"ok": false, "reason": "Injected atomic restore refusal"}
		var checked: Dictionary = validate_state(data, source_world)
		if not checked.ok:
			return checked
		location = data.location.duplicate(true)
		placements = data.placements.duplicate(true)
		sources = data.sources.duplicate(true)
		transactions = data.transactions.duplicate(true)
		ledger = data.ledger.duplicate(true)
		world = source_world.duplicate(true)
		return {"ok": true, "status": "completed"}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var expedition = Bridge.new()
	_check(expedition.start().ok, "habitat source composes")
	_check(expedition.actions().is_empty(), "no actions before actual physical binding")
	_check(expedition.world.sectors.size() == 10 and expedition.world.traversal.size() == 10, "original eight-room route and branches retained")
	_check(expedition.world.expedition_interactions.size() >= 20, "physical reach mounts authored independently of pictures")
	var owner = OwnerProbe.new()
	owner.configure(expedition.world)
	_check(expedition.bind_physical(owner).ok, "physical mass binding receipt accepted")
	_check(is_equal_approx(owner.location.mass_kg, 103.3), "only one finite initial inventory contributes mass")
	_check(expedition.gameplay.player.entity_id == owner.location.entity_id, "logical metadata references same physical identity")
	_check(not expedition.snapshot().has("player_entity"), "save contains no synthetic second survey entity")
	_check(expedition.environment().boundary == "external_vacuum", "EVA exposure comes from exterior boundary")
	_check(not expedition.perform("salvage", "anchorage:workshop_salvage").ok, "no remote salvage from EVA")
	var reservoir_before: float = float(expedition.simulation.snapshot().reservoirs["anchorage:coolant_reservoir"].mass_kg)
	_ticks(expedition, owner, 60)
	_check(absf(expedition.elapsed_s - 1.0) < 0.0000001 and expedition.pending_s < 0.0000001, "sixty physical samples produce ten infrastructure steps")
	_check(expedition.simulation.snapshot().metrics.control_steps == 2, "slower controls retain half-second cadence")
	_check(float(expedition.simulation.snapshot().reservoirs["anchorage:coolant_reservoir"].mass_kg) < reservoir_before, "unseen connected coolant still evolves")
	var clock_before: float = expedition.elapsed_s
	_check(expedition.advance_fixed().duplicate_tick_ignored, "duplicate fixed tick cannot advance shared time")
	_check(expedition.elapsed_s == clock_before, "duplicate call preserves elapsed time")
	owner.location.aboard = true
	owner.location.tick += 1
	expedition.sync_physical_presence()
	_check(expedition.environment().boundary == "sealed_spacecraft_cockpit", "aboard exposure explicitly distinct from exterior")
	_save_checkpoint(expedition, "user://es-expedition-004-tests/approach.json")
	owner.location.aboard = false
	owner.location.physics_domain = "2d"
	owner.location.is_interior = true
	owner.location.position_m = [2.0, 1.15, 0.0]
	owner.location.tick += 1
	_check(expedition.sync_physical_presence().ok, "real planar admission adopts original dock membership")
	var retained_location: Dictionary = owner.location.duplicate(true)
	owner.location.sector_id = "anchorage:workshop"
	owner.location.tick += 1
	_check(not expedition.sync_physical_presence().ok, "unrelated closed-room crossing cannot forge progression")
	_check(expedition.gameplay.player.sector_id == "anchorage:dock", "rejected crossing preserves location authority")
	owner.location = retained_location
	owner.location.tick += 2
	_check(expedition.sync_physical_presence().ok, "prior admissible physical sample remains usable")
	_cross(expedition, owner, "anchorage:vestibule")
	_cross(expedition, owner, "anchorage:workshop")
	_set_point(expedition, owner, "anchorage:workshop_diagram")
	# Discovery identity is obtained from authored content, never assumed from UI.
	var workshop_discovery: String = ""
	for discovery: Dictionary in expedition.world.discoveries:
		if discovery.sector_id == "anchorage:workshop":
			workshop_discovery = str(discovery.id)
	_set_point(expedition, owner, workshop_discovery)
	_check(expedition.perform("observe", workshop_discovery).ok, "physical proximity admits local observation")
	_check(expedition.perform("decipher", workshop_discovery).ok, "observed evidence unlocks operating knowledge")
	_set_point(expedition, owner, "anchorage:workshop_salvage")
	var game_before: String = JsonContract.canonical(expedition.gameplay.snapshot())
	var sim_before: String = JsonContract.canonical(expedition.simulation.snapshot())
	owner.reject_next = true
	_check(not expedition.perform("salvage", "anchorage:workshop_salvage").ok, "rejected physical mass receipt prevents credit")
	_check(JsonContract.canonical(expedition.gameplay.snapshot()) == game_before, "failed salvage retains all inventory, sequence and knowledge state")
	_check(JsonContract.canonical(expedition.simulation.snapshot()) == sim_before, "failed salvage retains complete infrastructure")
	_check(not owner.sources.has("anchorage:workshop_salvage"), "failed source transfer cannot consume physical cache")
	_check(expedition.perform("salvage", "anchorage:workshop_salvage").ok, "accepted source transfer credits finite inventory")
	_check(owner.sources.has("anchorage:workshop_salvage"), "physical source contents claimed once")
	_check(absf(float(owner.location.mass_kg) - 100.0 - expedition.gameplay.inventory.mass_kg()) < 0.000001, "carried body mass equals the actual ledger")
	_check(not expedition.perform("salvage", "anchorage:workshop_salvage").ok, "repeat salvage cannot duplicate source")
	_set_point(expedition, owner, "anchorage:workshop_slot")
	owner.reject_next = true
	game_before = JsonContract.canonical(expedition.gameplay.snapshot())
	_check(not expedition.perform("construct", "anchorage:workshop_slot", {"recipe": "storage"}).ok, "construction cannot commit without attachment")
	_check(JsonContract.canonical(expedition.gameplay.snapshot()) == game_before and owner.placements.is_empty(), "rejected attachment preserves both resources and occupancy")
	_check(expedition.perform("construct", "anchorage:workshop_slot", {"recipe": "storage"}).ok, "real attachment confirmation publishes construction")
	_check(owner.placements.has("construction:anchorage:workshop_slot"), "construction has exactly one physical stable identity")
	var carried_before: float = expedition.gameplay.inventory.mass_kg()
	_check(expedition.perform("store_items", "anchorage:workshop_slot", {"items": {"metal": 1}}).ok, "storage debit waits for actor and cache mass receipts")
	_check(is_equal_approx(expedition.gameplay.inventory.mass_kg(), carried_before - 0.8), "cache transfer removes actual carried mass")
	_check(is_equal_approx(owner.placements["construction:anchorage:workshop_slot"].mass_kg, 2.4), "cache body receives exactly the stored mass")
	_check(expedition.perform("retrieve_items", "anchorage:workshop_slot", {"items": {"metal": 1}}).ok, "cache contents can return with paired receipts")
	_check(is_equal_approx(owner.location.mass_kg, 100.0 + carried_before), "round-trip transfer conserves carried contents")
	_save_checkpoint(expedition, "user://es-expedition-004-tests/interior.json")
	var coherent: Dictionary = expedition.snapshot()
	_check(expedition._stage_save(coherent).ok, "full physical/gameplay save stages coherently")
	var broken: Dictionary = coherent.duplicate(true)
	broken.convergence.location.mass_kg += 1.0
	_check(not expedition.restore(broken).ok, "save cannot invent one kg on physical actor")
	broken = coherent.duplicate(true)
	broken.gameplay.inventory.items.metal += 1
	_check(not expedition.restore(broken).ok, "save cannot fabricate resources without source journal")
	broken = coherent.duplicate(true)
	broken.simulation.connections["anchorage:hatch:main_0"].b = "anchorage:refuge"
	_check(not expedition.restore(broken).ok, "save cannot reconnect atmosphere behind authored topology")
	broken = coherent.duplicate(true)
	broken.integration.time_scale = 20.0
	_check(not expedition.restore(broken).ok, "physical play refuses independently accelerated habitat clock")
	broken = coherent.duplicate(true)
	broken.gameplay.player.entity_id = "duplicate:explorer"
	_check(not expedition.restore(broken).ok, "save rejects alternate player identity")
	owner.reject_restore = true
	game_before = JsonContract.canonical(expedition.gameplay.snapshot())
	_check(not expedition.restore(coherent).ok, "body owner can refuse interrupted restore")
	_check(JsonContract.canonical(expedition.gameplay.snapshot()) == game_before, "refused physical restore leaves gameplay authoritative state intact")
	owner.reject_restore = false
	_check(expedition.restore(coherent).ok, "coherent save reinstates without extra actor")
	_check(owner.sources.size() == 1 and owner.placements.size() == 1, "save restore neither recreates salvage nor duplicates construction")
	_cross(expedition, owner, "anchorage:switchroom")
	_set_point(expedition, owner, "anchorage:switchroom:service_panel")
	_check(expedition.perform("diagnose", "anchorage:generator").ok, "generator diagnostics require local physical console")
	owner.reject_next = true
	game_before = JsonContract.canonical(expedition.gameplay.snapshot())
	sim_before = JsonContract.canonical(expedition.simulation.snapshot())
	_check(not expedition.perform("replace_fuse", "anchorage:generator").ok, "paid repair rejects missing physical mass outcome")
	_check(JsonContract.canonical(expedition.gameplay.snapshot()) == game_before, "paid repair refusal restores fuse and resource fence")
	_check(JsonContract.canonical(expedition.simulation.snapshot()) == sim_before, "paid repair refusal restores physical machinery damage")
	_check(expedition.perform("replace_fuse", "anchorage:generator").ok, "accepted finite fuse repair restores machinery")
	_check(not expedition.simulation.snapshot().machines["anchorage:generator"].damaged, "successful repair changes actual infrastructure")
	_check(expedition.gameplay.inventory.count("fuse") == 0, "successful repair consumes exactly one fuse")
	_test_hatch_refusal(expedition, owner)
	_test_save_recovery(expedition, owner)
	_test_pressure_refusal(expedition, owner)
	_test_confirmed_impacts(expedition, owner)
	_test_fractional_impact_save()
	_test_slot_revisions(expedition)
	var report: Dictionary = {"mission": "ES-EXPEDITION-CONVERGENCE-004", "suite": "habitat_bridge_contract",
		"checks": checks, "failures": failures, "ok": failures.is_empty(), "evidence_scope": "Headless isolated cross-authority adapter with explicitly supplied owner snapshots/receipts; not a native physical campaign", "godot": Engine.get_version_info().string}
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func _ticks(expedition: RefCounted, owner: OwnerProbe, count: int) -> void:
	for i in range(count):
		owner.location.tick += 1
		var result: Dictionary = expedition.advance_fixed(1.0 / 60.0)
		if not result.ok:
			_check(false, "fixed progression: " + str(result))
			return

func _cross(expedition: RefCounted, owner: OwnerProbe, target: String) -> void:
	var route: Dictionary = {}
	for candidate: Dictionary in expedition.exits():
		if str(candidate.target_id) == target:
			route = candidate
	if route.is_empty():
		_check(false, "missing authored route to " + target)
		return
	owner.location.position_m = route.position_m.duplicate()
	owner.location.tick += 1
	expedition.sync_physical_presence()
	_check(expedition.set_hatch(str(route.connection_id), true).ok, "local hatch opens toward " + target)
	owner.location.sector_id = target
	owner.location.position_m = route.a_anchor_m.duplicate() if str(route.a) == target else route.b_anchor_m.duplicate()
	owner.location.tick += 1
	_check(expedition.sync_physical_presence().ok, "completed crossing accepted into " + target)
	_check(expedition.set_hatch(str(route.connection_id), false).ok, "local hatch reseals after crossing " + target)

func _set_point(expedition: RefCounted, owner: OwnerProbe, id: String) -> void:
	for point: Dictionary in expedition.world.expedition_interactions:
		if str(point.id) == id:
			owner.location.position_m = point.position_m.duplicate()
			owner.location.tick += 1
			expedition.sync_physical_presence()
			return

func _save_checkpoint(expedition: RefCounted, path: String) -> void:
	for suffix: String in ["", ".previous", ".pending", ".previous.pending"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	var previous_revision: int = expedition.save_revision
	expedition.save_revision = 0
	var result: Dictionary = expedition.save_to(path)
	_check(result.ok, "real disk checkpoint " + path + ": " + str(result))
	if result.ok:
		_check(Bridge.SaveStore.load_save(path).ok, "checkpoint read through checksum and semantics")
	expedition.save_revision = previous_revision

func _test_hatch_refusal(expedition: RefCounted, owner: OwnerProbe) -> void:
	var route: Dictionary = expedition.exits()[0]
	owner.location.position_m = route.position_m.duplicate()
	owner.location.tick += 1
	expedition.sync_physical_presence()
	var before: String = JsonContract.canonical(expedition.simulation.snapshot())
	owner.reject_hatch = true
	_check(not expedition.set_hatch(str(route.connection_id), true).ok, "occupied physical hatch rejects model aperture mutation")
	_check(JsonContract.canonical(expedition.simulation.snapshot()) == before, "hatch refusal leaves graph aperture and generation unchanged")
	owner.reject_hatch = false

func _test_save_recovery(expedition: RefCounted, owner: OwnerProbe) -> void:
	var path: String = "user://es-expedition-004-tests/recovery.json"
	_save_checkpoint(expedition, path)
	expedition.save_revision = 1
	_ticks(expedition, owner, 30)
	_check(expedition.save_to(path).ok, "second committed revision creates previous recovery")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{interrupted payload")
	file.close()
	var result: Dictionary = expedition.load_from(path)
	_check(result.ok and bool(result.get("recovered", false)), "corrupt primary restores previous physical/gameplay commit")
	_check(expedition.save_revision == 1, "recovery reports actual earlier committed revision")
	_check(absf(owner.location.mass_kg - 100.0 - expedition.gameplay.inventory.mass_kg()) < 0.000001, "recovered actor still carries exactly its restored resources")

func _test_pressure_refusal(expedition: RefCounted, owner: OwnerProbe) -> void:
	var route: Dictionary = expedition.exits()[0]
	owner.location.position_m = route.position_m.duplicate()
	owner.location.tick += 1
	expedition.sync_physical_presence()
	_check(expedition.set_hatch(str(route.connection_id), true).ok, "open real pressure graph for outgoing force test")
	owner.reject_next = true
	_ticks(expedition, owner, 6)
	_check(expedition.status().unconfirmed_physical_effects > 0, "refused pressure effect remains explicitly unconfirmed")
	var prior_tick: int = int(owner.location.tick)
	_ticks(expedition, owner, 6)
	_check(owner.effect_count > 0 and int(owner.location.tick) > prior_tick, "later fresh pressure step can complete without replaying old impulse")

func _test_confirmed_impacts(expedition: RefCounted, owner: OwnerProbe) -> void:
	var event: Dictionary = {"schema_version": 1, "event_type": "physical_impact", "entity_id": "player:explorer",
		"generation": int(owner.location.generation), "tick": int(owner.location.tick), "sequence": 1,
		"payload": {"impact_id": "contract:impact:1", "source_entity_id": "contract:source", "authority": "2d", "energy_j": 20.0, "expected_damage_generation": 0}}
	var previous_health: float = float(expedition.gameplay.survival.state.health)
	_check(expedition.apply_confirmed_impact(event).ok, "confirmed impact follows target physical generation")
	_check(float(expedition.gameplay.survival.state.health) < previous_health, "confirmed energy changes real suit injury")
	_check(not expedition.apply_confirmed_impact(event).ok, "duplicate physical impact cannot cause duplicate injury")
	event = event.duplicate(true)
	event.payload.impact_id = "contract:future"
	event.sequence = 2
	event.tick += 10
	event.payload.expected_damage_generation = 1
	_check(not expedition.apply_confirmed_impact(event).ok, "future physical impact cannot be accepted")
	_check(expedition._stage_save(expedition.snapshot()).ok, "physical injury history survives coherent save staging")

func _test_slot_revisions(expedition: RefCounted) -> void:
	var manual: String = "user://es-expedition-004-tests/manual-slot.json"
	var automatic: String = "user://es-expedition-004-tests/auto-slot.json"
	for path: String in [manual, automatic]:
		for suffix: String in ["", ".previous", ".pending", ".previous.pending"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
	_check(expedition.save_to(manual).ok, "manual slot acquires its own revision lease")
	_check(expedition.save_to(automatic).ok, "autosave uses independent revision rather than manual revision")
	var second: Dictionary = expedition.save_to(manual)
	_check(second.ok and int(second.get("revision", 0)) == 2, "alternating slots preserves manual publication sequence")
	var fresh = Bridge.new()
	_check(fresh.start().ok, "fresh game session initialized for existing-slot save")
	var other_owner = OwnerProbe.new()
	other_owner.configure(fresh.world)
	_check(fresh.bind_physical(other_owner).ok, "fresh single physical explorer binds")
	var replacement: Dictionary = fresh.save_to(manual)
	_check(replacement.ok and int(replacement.get("revision", 0)) == 3, "first explicit save in new session acquires verified existing revision")
	_check(Bridge.SaveStore.load_save(manual + ".previous").ok, "new-game replacement preserves previous committed expedition")
	var stale: Dictionary = expedition.save_to(manual)
	_check(not stale.ok and stale.get("reason") == "stale_revision", "intervening independent writer remains fenced after lease acquisition")
	var automatic_next: Dictionary = expedition.save_to(automatic)
	_check(automatic_next.ok and int(automatic_next.get("revision", 0)) == 2, "manual-slot conflict cannot corrupt independent autosave lease")
	_check(expedition.load_from(manual).ok, "explicit load adopts newer compatible slot and refreshes only its lease")
	var after_load: Dictionary = expedition.save_to(manual)
	_check(after_load.ok and int(after_load.get("revision", 0)) == 4, "save after explicit load uses adopted slot revision")

func _test_fractional_impact_save() -> void:
	var expedition = Bridge.new()
	expedition.start()
	var owner = OwnerProbe.new()
	owner.configure(expedition.world)
	expedition.bind_physical(owner)
	_ticks(expedition, owner, 60)
	var event: Dictionary = {"schema_version": 1, "event_type": "physical_impact", "entity_id": "player:explorer",
		"generation": int(owner.location.generation), "tick": int(owner.location.tick), "sequence": 1,
		"payload": {"impact_id": "contract:fractional-clock-impact", "source_entity_id": "contract:source", "authority": "3d", "energy_j": 20.0, "expected_damage_generation": 0}}
	_check(expedition.apply_confirmed_impact(event).ok, "confirmed impact accepted after ten real infrastructure intervals")
	_check(expedition.gameplay.damage_adapter.last_tick <= int(floor(expedition.gameplay.time_s * 60.0)), "impact timestamp remains within completed donor gameplay clock")
	var staged: Dictionary = expedition._stage_save(expedition.snapshot())
	_check(staged.ok, "immediate save after physical injury remains valid across fractional clock rounding: " + str(staged.get("reason", "")))

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("FAIL: " + label)
