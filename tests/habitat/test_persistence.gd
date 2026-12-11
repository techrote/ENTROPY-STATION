extends SceneTree
const GENERATOR = preload("res://core/world/orbital_generator.gd")
const STORE = preload("res://core/persistence/habitat_save_store.gd")
const STREAM = preload("res://core/streaming/sector_streamer.gd")
const JSON_CONTRACT = preload("res://core/persistence/json_contract.gd")
var checks: int = 0
var failures: Array = []
var slot: String = ""

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		push_error(label)

func _payload(world: Dictionary) -> Dictionary:
	var player: Dictionary = {"schema_version": 1, "entity_id": "test:explorer", "sector_id": world.start_sector_id, "kind": "explorer", "physics_domain": "none", "generation": 0, "pose_m": {"position_xyz": [2.0, 1.0, 0.0], "quaternion_xyzw": [0.0, 0.0, 0.0, 1.0]}, "linear_velocity_m_s": [0.0, 0.0, 0.0], "angular_velocity_rad_s": [0.0, 0.0, 0.0], "mass_kg": 92.0, "state": {"inventory": {"metal": 2}}}
	return {"schema_version": 1, "world": world, "simulation": {"schema_version": 1, "time_s": 0.0, "compartments": world.graph.compartments.duplicate(true)}, "gameplay": {"schema_version": 1, "time_s": 0.0, "inventory": {"metal": 2}, "knowledge": ["coolant_route"], "discoveries": ["anchorage:coolant_observation"]}, "player_entity": player, "elapsed_s": 0.0, "events": []}

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "test fixture opens: " + path)
	if file != null:
		file.store_string(text)
		file.close()

func _run() -> void:
	var world: Dictionary = GENERATOR.generate(31003)
	var payload: Dictionary = _payload(world)
	slot = "user://habitat_test_" + str(OS.get_process_id()) + "/expedition.json"
	_cleanup()
	_check(STORE.load_save(slot).reason == "missing_save", "fresh slot missing")
	_check(STORE.validate_payload(payload).ok, "representative authoritative payload valid")
	var first: Dictionary = STORE.save(slot, payload, 0)
	_check(first.ok and first.revision == 1, "first atomic publication")
	var loaded: Dictionary = STORE.load_save(slot)
	_check(loaded.ok and loaded.revision == 1 and not loaded.recovered, "committed load")
	if loaded.ok:
		_check(loaded.payload.player_entity.entity_id == payload.player_entity.entity_id, "stable player identity")
		_check(loaded.payload.gameplay.knowledge == payload.gameplay.knowledge, "persistent operational knowledge")
		_check(loaded.payload.world.graph.compartments[0].gas_mol.O2 == payload.world.graph.compartments[0].gas_mol.O2, "gas round trip full precision")
		_check(loaded.payload.player_entity.pose_m.position_xyz == payload.player_entity.pose_m.position_xyz, "sector-local pose round trip")
	var original_text: String = FileAccess.get_file_as_string(slot)
	_check(not STORE.save(slot, payload, 99).ok, "stale publication revision rejected")
	_check(FileAccess.get_file_as_string(slot) == original_text, "stale write does not mutate committed bytes")
	var changed: Dictionary = payload.duplicate(true)
	changed.elapsed_s = 12.5
	changed.simulation.time_s = 12.5
	changed.gameplay.time_s = 12.5
	changed.gameplay.inventory.metal = 1
	var staged: Dictionary = STORE.save(slot, changed, 1, {"interrupt_after": "stage"})
	_check(not staged.ok and staged.reason == "injected_interruption", "interruption after staging injected")
	loaded = STORE.load_save(slot)
	_check(loaded.ok and loaded.revision == 1 and loaded.pending_ignored, "staged but uncommitted save ignored")
	_check(loaded.payload.gameplay.inventory.metal == 2, "interrupted save preserves old inventory")
	var backed: Dictionary = STORE.save(slot, changed, 1, {"interrupt_after": "backup"})
	_check(not backed.ok and backed.phase == "backup", "interruption after backup injected")
	loaded = STORE.load_save(slot)
	_check(loaded.ok and loaded.revision == 1 and loaded.payload.elapsed_s == 0.0, "backup interruption leaves complete previous world")
	var second: Dictionary = STORE.save(slot, changed, 1)
	_check(second.ok and second.revision == 2, "second publication")
	loaded = STORE.load_save(slot)
	_check(loaded.ok and loaded.payload.gameplay.inventory.metal == 1 and loaded.payload.elapsed_s == 12.5, "state changes survive actual disk round trip")
	_check(FileAccess.file_exists(slot + ".previous"), "previous committed save retained")
	_write(slot, "{interrupted")
	loaded = STORE.load_save(slot)
	_check(loaded.ok and loaded.recovered and loaded.revision == 1, "corrupt primary recovers verified previous")
	_check(loaded.payload.gameplay.inventory.metal == 2, "recovery contents visible, no invented state")
	var recovered_save: Dictionary = STORE.save(slot, changed, 1)
	_check(recovered_save.ok and recovered_save.recovered_before_save, "new save after recovery preserves good backup")
	var bad: Dictionary = payload.duplicate(true)
	bad.world.sectors.append(bad.world.sectors[0].duplicate(true))
	_check(not STORE.save(slot, bad).ok, "duplicate world identity cannot publish")
	bad = payload.duplicate(true)
	bad.entities = [bad.player_entity.duplicate(true)]
	_check(not STORE.validate_payload(bad).ok, "duplicate persistent player identity rejected")
	bad = payload.duplicate(true)
	bad.player_entity.sector_id = "unavailable"
	_check(not STORE.validate_payload(bad).ok, "unavailable sector references rejected")
	bad = payload.duplicate(true)
	bad.world.content_catalog[0].path = "res://content/orbitals/not_available.gd"
	_check(not STORE.save(slot, bad).ok, "unavailable content cannot publish")
	bad = payload.duplicate(true)
	bad.simulation.time_s = INF
	_check(not STORE.save(slot, bad).ok, "nonfinite simulation cannot publish")
	bad = payload.duplicate(true)
	bad.player_entity.state.engine_rid = 123
	_check(not STORE.save(slot, bad).ok, "temporary engine handles cannot publish")
	bad = payload.duplicate(true)
	bad.simulation.time_s = "0"
	_check(not STORE.validate_payload(bad).ok, "string simulation clock rejected")
	bad = payload.duplicate(true)
	bad.simulation.time_s = []
	_check(not STORE.validate_payload(bad).ok, "array simulation clock rejected")
	bad = payload.duplicate(true)
	bad.gameplay.time_s = 1.0
	_check(not STORE.validate_payload(bad).ok, "completed subsystem clock mismatch rejected")
	bad = payload.duplicate(true)
	bad.entities = 1
	_check(not STORE.validate_payload(bad).ok, "wrong entity container rejected without cast exception")
	bad = payload.duplicate(true)
	bad.integration = {"pending_s": 0.4, "paused": false, "time_scale": 2.0, "command_sequence": 3, "event_sequence": 1}
	var debt_check: Dictionary = STORE.validate_payload(bad)
	_check(debt_check.ok, "explicit unprocessed time debt accepted without changing completed clock: " + str(debt_check))
	var debt_envelope: Dictionary = STORE.encode(bad, 1)
	_check(debt_envelope.ok and STORE.decode(str(debt_envelope.get("text", ""))).ok, "dot-assigned integration record round trips through JSON envelope")
	bad.integration.pending_s = []
	_check(not STORE.validate_payload(bad).ok, "invalid integration debt rejected")
	bad.integration.pending_s = 0.4
	bad.integration.paused = "false"
	_check(not STORE.validate_payload(bad).ok, "string paused flag rejected")
	bad.integration.paused = false
	bad.integration.command_sequence = 1.5
	_check(not STORE.validate_payload(bad).ok, "fractional mutation sequence rejected")
	bad.integration.command_sequence = 3
	bad.integration.time_scale = 999.0
	_check(not STORE.validate_payload(bad).ok, "unavailable simulation speed rejected")
	_check(not STORE.save("res://test.json", payload).ok, "project files protected from save path")
	_check(not STORE.save("user://../escape.json", payload).ok, "parent path escape refused")
	var encoded: Dictionary = STORE.encode(payload, 1)
	_check(encoded.ok, "standalone envelope encode")
	var parsed: Dictionary = JSON.parse_string(str(encoded.text))
	parsed.payload_json = str(parsed.payload_json).replace("coolant_route", "vault_protocol")
	_check(STORE.decode(JSON.stringify(parsed)).reason == "checksum_mismatch", "tampered knowledge detected")
	parsed = JSON.parse_string(str(encoded.text))
	parsed.revision = 99
	_check(STORE.decode(JSON.stringify(parsed)).reason == "checksum_mismatch", "tampered envelope revision detected")
	parsed = JSON.parse_string(str(encoded.text))
	parsed.schema_version = 999
	parsed.checksum_sha256 = STORE._checksum(999, int(parsed.revision), str(parsed.payload_json))
	_check(STORE.decode(JSON.stringify(parsed)).reason == "unsupported_save_version", "future save version rejected")
	var good_primary: String = FileAccess.get_file_as_string(slot)
	_write(slot, JSON.stringify(parsed))
	var incompatible: Dictionary = STORE.load_save(slot)
	_check(not incompatible.ok and incompatible.reason == "incompatible_committed_save" and incompatible.previous_preserved, "verified future-format save cannot silently roll back")
	_check(STORE.save(slot, payload).reason == "refuse_overwrite_incompatible_slot", "future-format committed bytes preserved against overwrite")
	_write(slot, good_primary)
	parsed = JSON.parse_string(str(encoded.text))
	var missing_content: Dictionary = payload.duplicate(true)
	missing_content.world.content_catalog[0].path = "res://content/orbitals/required-but-unavailable.gd"
	parsed.payload_json = JSON_CONTRACT.canonical(missing_content)
	parsed.checksum_sha256 = STORE._checksum(1, int(parsed.revision), str(parsed.payload_json))
	_write(slot, JSON.stringify(parsed))
	incompatible = STORE.load_save(slot)
	_check(not incompatible.ok and incompatible.reason == "incompatible_committed_save" and incompatible.primary_failure.reason == "unavailable_content", "missing required content does not roll back progress")
	_write(slot, good_primary)
	parsed = JSON.parse_string(str(encoded.text))
	var future_payload: Dictionary = payload.duplicate(true)
	future_payload.world.generation_version = 2
	parsed.payload_json = JSON_CONTRACT.canonical(future_payload)
	parsed.checksum_sha256 = STORE._checksum(1, int(parsed.revision), str(parsed.payload_json))
	_write(slot, JSON.stringify(parsed))
	incompatible = STORE.load_save(slot)
	_check(not incompatible.ok and incompatible.primary_failure.reason == "unsupported_payload_version", "future world format cannot silently roll back")
	_write(slot, good_primary)
	_check(not STORE.migration_status(999).supported and STORE.migration_status(1).supported, "explicit migration policy")
	_check(not STORE.decode("[]").ok and not STORE.decode("{").ok, "corrupt envelope forms rejected")
	_check(not STORE.decode(str(encoded.text), ["unavailable:content"]).ok, "unavailable installed content catalog rejected")
	_write(slot, "broken")
	_write(slot + ".previous", "also broken")
	_check(not STORE.load_save(slot).ok, "both corrupt slots fail without mutating live state")
	_check(STORE.save(slot, payload).reason == "refuse_overwrite_corrupt_slot", "preserve corrupt evidence instead of destructive overwrite")
	_test_streaming(world)
	_cleanup()
	print(JSON.stringify({"suite": "habitat_persistence_streaming", "checks": checks, "failures": failures, "publication": "staging-and-backup fault injection", "evidence": "headless filesystem functional only"}))
	quit(0 if failures.is_empty() else 1)

func _test_streaming(world: Dictionary) -> void:
	var stream = STREAM.new()
	_check(stream.configure(world).ok, "streaming configured")
	_check(world.start_sector_id in stream.resident_sectors(), "focus resident")
	_check(stream.cache_sector_state(world.roles.dock, {"gas_mol": {"O2": 10.0}, "damage": 0.2}, 0.0).ok, "initial sector cache")
	var before: Dictionary = stream.cached_sector(world.roles.dock)
	_check(stream.set_focus(world.roles.archive).ok, "retire old visual sector")
	_check(not world.roles.dock in stream.resident_sectors(), "distant dock visuals retired")
	_check(stream.cached_sector(world.roles.dock).state == before.state, "visual retirement preserves physical state")
	_check(stream.advance_clock(10000.0).ok, "long absence explicitly accumulated")
	_check(stream.pending_elapsed_s(world.roles.dock) == 10000.0, "dormant elapsed time never discarded")
	var plan: Dictionary = stream.plan_reconciliation(world.roles.dock, 60.0, 2.0)
	_check(plan.ok and plan.elapsed_s == 60.0 and plan.remaining_elapsed_s == 9940.0, "bounded reconciliation retains remainder")
	var step_sum: float = 0.0
	for step in plan.steps_s:
		step_sum += float(step)
	_check(abs(step_sum - 60.0) < 0.000001, "reconciliation schedule accounts every second")
	_check(not stream.commit_reconciliation(world.roles.dock, 61.0, before.state).ok, "incorrect reconciliation commit rejected")
	_check(stream.commit_reconciliation(world.roles.dock, plan.through_s, {"gas_mol": {"O2": 9.5}, "damage": 0.2}).ok, "explicit physical result committed")
	_check(stream.pending_elapsed_s(world.roles.dock) == 9940.0, "unprocessed debt retained after partial work")
	_check(not stream.commit_reconciliation(world.roles.dock, plan.through_s, before.state).ok, "duplicate reconciliation rejected")
	_check(not stream.cache_sector_state(world.roles.dock, {}, 10001.0).ok, "cannot stamp future simulation")
	_check(not stream.advance_clock(-1.0).ok, "cannot reverse global clock")
	_check(not stream.advance_clock(NAN).ok, "invalid clock rejected")
	_check(not stream.plan_reconciliation(world.roles.dock, 0.0).ok, "zero reconciliation budget rejected")
	_check(not stream.plan_reconciliation(world.roles.dock, 3600.0, 0.00001).ok, "unbounded substep count rejected")
	_check(not stream.set_focus("missing").ok, "unknown sector cannot stream")
	var saved: Dictionary = stream.snapshot()
	var restored = STREAM.new()
	_check(restored.restore(saved, world).ok, "streaming round trip")
	_check(restored.pending_elapsed_s(world.roles.dock) == stream.pending_elapsed_s(world.roles.dock), "dormant debt persisted")
	_check(restored.cached_sector(world.roles.dock).state == stream.cached_sector(world.roles.dock).state, "cached physical state persisted")
	var poisoned: Dictionary = saved.duplicate(true)
	poisoned.sectors.append(poisoned.sectors[0].duplicate(true))
	_check(not restored.restore(poisoned, world).ok, "duplicate streamed identity rejected")
	_check(restored.snapshot() == saved, "failed streaming restore is transactional")
	poisoned = saved.duplicate(true)
	poisoned.sectors[0].simulated_until_s = 10001.0
	_check(not restored.restore(poisoned, world).ok, "future per-sector simulation stamp rejected")
	poisoned = saved.duplicate(true)
	poisoned.sectors[0].simulated_until_s = "0"
	_check(not restored.restore(poisoned, world).ok, "string streamed simulation clock rejected")
	poisoned = saved.duplicate(true)
	poisoned.sectors[0].generation = []
	_check(not restored.restore(poisoned, world).ok, "array streamed generation rejected")
	poisoned = saved.duplicate(true)
	poisoned.clock_s = []
	_check(not restored.restore(poisoned, world).ok, "array global clock rejected")
	poisoned = saved.duplicate(true)
	poisoned.resident = [saved.focus, saved.focus]
	_check(not restored.restore(poisoned, world).ok, "duplicate residency rejected")
	poisoned = saved.duplicate(true)
	poisoned.world_id = "other-world"
	_check(not restored.restore(poisoned, world).ok, "foreign world streaming restore rejected")
	var groups: Dictionary = STREAM.coupled_groups(world.graph)
	_check(groups.ok and groups.groups.size() == 10, "closed atmosphere boundaries permit ten graph islands")
	var graph: Dictionary = world.graph.duplicate(true)
	graph.connections[0].open_fraction = 1.0
	groups = STREAM.coupled_groups(graph)
	_check(groups.ok and groups.groups.size() == 9, "open hatch joins update islands")
	groups = STREAM.coupled_groups(graph, [{"a": world.roles.dock, "b": world.roles.archive}])
	_check(groups.ok and groups.groups.size() == 8, "thermal/power/coolant coupling prevents independent sleep")
	_check(not STREAM.coupled_groups(graph, [{"a": "missing", "b": world.roles.dock}]).ok, "dangling intersystem coupling rejected")
	var invalid_group_graph: Dictionary = graph.duplicate(true)
	invalid_group_graph.connections[0].area_m2 = -1.0
	invalid_group_graph.connections[0].open_fraction = -1.0
	_check(not STREAM.coupled_groups(invalid_group_graph).ok, "negative apertures cannot multiply into a fictitious open coupling")
	var small = STREAM.new()
	small.configure(world)
	small.advance_clock(120.5)
	var accounted: float = 0.0
	for i in range(3):
		var part: Dictionary = small.plan_reconciliation(world.roles.refuge, 60.0, 0.5)
		accounted += float(part.elapsed_s)
		_check(small.commit_reconciliation(world.roles.refuge, float(part.through_s), {"test_elapsed_s": accounted}).ok, "successive catch-up transaction %d" % i)
	_check(abs(accounted - 120.5) < 0.000001 and small.pending_elapsed_s(world.roles.refuge) <= 0.000001, "complete catch-up accounts elapsed remainder exactly")
	_check(small.cached_sector(world.roles.refuge).ready, "activation ready only after actual catch-up")

func _cleanup() -> void:
	if slot.is_empty():
		return
	for suffix in ["", ".pending", ".previous", ".previous.pending"]:
		if FileAccess.file_exists(slot + suffix):
			DirAccess.remove_absolute(slot + suffix)
	if DirAccess.dir_exists_absolute(slot.get_base_dir()):
		DirAccess.remove_absolute(slot.get_base_dir())
