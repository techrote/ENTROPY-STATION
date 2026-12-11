extends SceneTree
## Real generated expedition and actual UI signal bindings. No edited world state,
## fake infrastructure bridge, free resources, teleports, or synthetic attacks.
const Expedition = preload("res://scenes/laboratories/habitat/habitat_expedition.gd")
const Values = preload("res://gameplay/habitat/habitat_values.gd")
var checks: int = 0
var failures: Array = []
var findings: Dictionary = {}
var save_path: String = ""

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)
	return condition

func _ok(receipt: Dictionary, message: String) -> bool:
	return _check(bool(receipt.get("ok", false)), message + " :: " + JSON.stringify(receipt))

func _wait(expedition: RefCounted, seconds: float) -> bool:
	if not _ok(expedition.queue_wait(seconds), "Queue measured elapsed time"):
		return false
	var calls: int = 0
	while float(expedition.pending_s) >= 0.1 - 0.0000001 and calls < 2000:
		var receipt: Dictionary = expedition.advance(0.0)
		if not receipt.get("ok", false):
			return _ok(receipt, "Advance complete coupled world")
		calls += 1
	return _check(calls < 2000, "Bounded work drains retained simulation debt")

func _go(expedition: RefCounted, alias: String) -> bool:
	var target: String = str(expedition.world.roles[alias])
	var edge: Dictionary = {}
	for candidate: Dictionary in expedition.exits():
		if candidate.target_id == target:
			edge = candidate
	if not _check(not edge.is_empty(), "Actual connected route to " + alias):
		return false
	if not _ok(expedition.set_hatch(str(edge.connection_id), true), "Open pressure hatch toward " + alias):
		return false
	var steps: int = 0
	while expedition.distance_to_exit(target) > 1.3 and steps < 800:
		var p: Array = expedition.player_entity.pose_m.position_xyz
		var delta: Vector2 = expedition.exit_anchor(target) - Vector2(float(p[0]), float(p[1]))
		if not delta.is_finite():
			return _check(false, "Traversal uses a finite authored hatch anchor")
		expedition.move_local(delta.normalized(), 0.1)
		var receipt: Dictionary = expedition.advance(0.1)
		if not receipt.get("ok", false):
			return _ok(receipt, "Actual simulation advances during walking")
		steps += 1
	if not _check(steps < 800, "Walk continuously to local hatch"):
		return false
	if not _ok(expedition.travel(target), "Cross into " + alias):
		return false
	return _ok(expedition.set_hatch(str(edge.connection_id), false), "Close pressure hatch behind explorer")

func _button(scene: Control, id: String, target: String = "", params: Dictionary = {}) -> Button:
	scene._refresh()
	var rows: Array = scene.model.actions()
	for index: int in range(rows.size()):
		var row: Dictionary = rows[index]
		if str(row.id) == id and str(row.get("target_id", "")) == target and Values.equivalent(row.get("params", {}), params):
			if not _check(index < scene._actions.get_child_count(), "Action table has a corresponding UI button"):
				return null
			var found: Button = scene._actions.get_child(index) as Button
			_check(found != null and found.text == str(row.label), "UI label and action binding refer to the same operation")
			return found
	_check(false, "Missing contextual UI action " + id + " at " + target + " with " + JSON.stringify(params))
	return null

func _click(scene: Control, id: String, target: String = "", params: Dictionary = {}) -> bool:
	var button: Button = _button(scene, id, target, params)
	if button == null or not _check(not button.disabled, "Player can activate " + id + " from Actions"):
		return false
	# Emit the real connected signal; the production UI must carry target and params.
	button.pressed.emit()
	return _check(scene._status.modulate == scene.TEAL, "UI reports accepted " + id + " :: " + scene._status.text)

func _mass(expedition: RefCounted) -> void:
	_check(absf(float(expedition.player_entity.mass_kg) - 100.0 - float(expedition.gameplay.inventory.mass_kg())) < 0.000001, "Canonical explorer mass includes exactly the carried inventory")
	_check(expedition.player_entity.physics_domain == "none", "Mass bookkeeping does not claim a rigid-body owner")

func _disk_roundtrip(expedition: RefCounted, label: String) -> void:
	if save_path.is_empty():
		save_path = "user://habitat-tests/construction-%s.json" % str(Time.get_ticks_usec())
	if not _ok(expedition.save_to(save_path), "Publish atomic expedition save with " + label):
		return
	var clone = Expedition.new()
	if _ok(clone.load_from(save_path), "Load actual disk save with " + label):
		_check(Values.equivalent(expedition.gameplay.snapshot(), clone.gameplay.snapshot()), "Construction, inventory, knowledge and needs survive a real JSON disk roundtrip")
		_check(Values.equivalent(expedition.simulation.snapshot(), clone.simulation.snapshot()), "Saving functional equipment does not replenish or alter physical reserves")
		_mass(clone)

func _attacks(requests: Array) -> Array:
	var result: Array = []
	for request: Dictionary in requests:
		if request.get("event_type") == "physical_attack_request":
			result.append(request)
	return result

func _first_build(expedition: RefCounted, recipe: String) -> Dictionary:
	for action: Dictionary in expedition.actions():
		if action.id == "construct" and action.params.get("recipe") == recipe:
			return action
	return {}

func _bind_scene(scene: Control, expedition: RefCounted) -> void:
	scene.model = expedition
	scene.habitat_view.expedition = expedition
	scene._action_signature = ""
	scene._refresh()

func _first_cache_preserves_shelter(scene: Control, expedition: RefCounted) -> void:
	# Resume the real pre-construction disk checkpoint as an independent test branch.
	# Both alternatives use exactly the resources that the actual expedition recovered.
	var cache_branch = Expedition.new()
	if not _ok(cache_branch.load_from(save_path), "Resume real checkpoint to test the first offered cache choice"):
		return
	_bind_scene(scene, cache_branch)
	var first: Dictionary = _first_build(cache_branch, "storage")
	if _check(not first.is_empty() and str(first.target_id) != "anchorage:refuge_slot", "The first offered cache occupies a separate utility mount"):
		_click(scene, "construct", str(first.target_id), first.params)
		_click(scene, "establish_refuge", "anchorage:refuge_slot")
		_check(cache_branch.gameplay.construction.placements.get("anchorage:refuge_slot", {}).get("kind") == "shelter", "Choosing the first cache cannot occupy the only refuge mount")
	_bind_scene(scene, expedition)

func _security(expedition: RefCounted) -> void:
	_wait(expedition, 0.1)
	var fresh: Array = _attacks(expedition.take_physics_requests())
	if _check(fresh.size() == 1, "Actually entering an unauthorized sentinel room emits one fresh physical attack intent"):
		var request: Dictionary = fresh[0]
		_check(request.entity_id == "anchorage:security" and request.target_entity_id == "player:explorer", "Physical intent names observed local entities")
		_check(request.payload.requires_physics_owner and int(request.payload.expires_tick) == int(request.tick) + 120, "Aim intent explicitly requires physics authority and expires after two seconds")
		_check(int(request.tick) <= int(floor(expedition.elapsed_s * 60.0)) and int(request.payload.expires_tick) >= int(floor(expedition.elapsed_s * 60.0)), "Fresh intent is delivered within its simulation tick lifetime")
		findings["fresh_security_intent"] = request.duplicate(true)
	_wait(expedition, 5.2)
	var queued: Array = _attacks(expedition.physics_outbox)
	_check(queued.size() == 1, "A real second sentinel observation produces a queued intent")
	_wait(expedition, 2.2)
	_check(_attacks(expedition.take_physics_requests()).is_empty(), "Queued physical attack intent is discarded after its two-second lifetime")
	_check(int(expedition.gameplay.damage_adapter.generation) == 0, "Intent alone does not fabricate an impact or injure through a duplicate authority")

func _campaign(scene: Control) -> void:
	var expedition: RefCounted = scene.model
	_check(expedition.ready, "The actual laboratory scene starts its expedition")
	_mass(expedition)
	_check(scene._profile.item_count == 3 and scene._speed.item_count == 4, "Survival and time profiles remain visible controls")
	_check(scene._tabs.get_child(0) is ScrollContainer, "Long contextual action lists retain accessible scrolling")
	var unconsumed: Dictionary = expedition.gameplay.survival.snapshot()
	scene._profile.item_selected.emit(1)
	_check(expedition.gameplay.survival.difficulty == "standard", "Actual profile control selects standard survival")
	_check(Values.equivalent(unconsumed.state, expedition.gameplay.survival.state), "Changing difficulty does not refill or reset survival meters")
	if not _go(expedition, "vestibule") or not _go(expedition, "workshop"):
		return
	_click(scene, "observe", "anchorage:coolant_observation")
	_click(scene, "decipher", "anchorage:coolant_observation")
	_click(scene, "salvage", "anchorage:workshop_salvage")
	var unknown_beacon: Button = _button(scene, "construct", "anchorage:workshop_beacon_mount", {"recipe": "beacon"})
	_check(unknown_beacon != null and unknown_beacon.disabled and not unknown_beacon.tooltip_text.is_empty(), "Unavailable beacon explains its knowledge/resource prerequisites")
	if not _click(scene, "construct", "anchorage:workshop_slot", {"recipe": "storage"}):
		return
	var cache: Dictionary = expedition.gameplay.construction.placements["anchorage:workshop_slot"]
	_check(cache.kind == "storage" and expedition.gameplay.inventory.count("metal") == 2, "UI construction params create a cache and consume two recovered alloy units")
	var before_mass: float = float(expedition.player_entity.mass_kg)
	_click(scene, "store_items", "anchorage:workshop_slot")
	_check(int(cache.state.stored_items.get("metal", 0)) == 2 and expedition.gameplay.inventory.count("metal") == 0, "Visible cache action transfers rather than duplicates recovered resources")
	_check(absf(float(cache.mass_kg) - 3.2) < 0.000001 and absf(before_mass - float(expedition.player_entity.mass_kg) - 1.6) < 0.000001, "Cache and carried masses account for the same transferred alloy")
	_check(scene._inventory.text.contains("metal × 2"), "Kit panel displays the actual contents of the local cache")
	_mass(expedition)
	_disk_roundtrip(expedition, "occupied-cache")
	_click(scene, "retrieve_items", "anchorage:workshop_slot")
	_check(cache.state.stored_items.is_empty() and expedition.gameplay.inventory.count("metal") == 2, "Player can recover cached construction material through the UI")
	var empty_cache: Button = _button(scene, "retrieve_items", "anchorage:workshop_slot")
	_check(empty_cache != null and empty_cache.disabled, "Empty cache does not advertise an executable withdrawal")
	if not _go(expedition, "service_bypass"):
		return
	_click(scene, "salvage", "anchorage:bypass_salvage")
	if not _go(expedition, "workshop") or not _go(expedition, "switchroom") or not _go(expedition, "coolant_gallery"):
		return
	_click(scene, "repair_coolant", "anchorage:coolant_return")
	if not _go(expedition, "switchroom"):
		return
	var diagnose: Button = _button(scene, "diagnose", "anchorage:generator")
	_check(diagnose != null and not diagnose.text.contains("anchorage:"), "Machinery action uses a human-readable label while retaining its stable target")
	_click(scene, "diagnose", "anchorage:generator")
	_click(scene, "replace_fuse", "anchorage:generator")
	_click(scene, "reset_breaker", "anchorage:service_bus")
	_click(scene, "restore_ventilation", "anchorage:ventilator")
	_wait(expedition, 5.0)
	if not _go(expedition, "coolant_gallery") or not _go(expedition, "archive"):
		return
	_click(scene, "observe", "anchorage:service_record")
	_click(scene, "decipher", "anchorage:service_record")
	if not _go(expedition, "machine_vault"):
		return
	_security(expedition)
	scene._refresh()
	_check(expedition.gameplay.status().warnings.has("Ambient atmosphere cannot support an unsealed suit"), "Actual vault environment produces meaningful survival feedback")
	_check(scene._warnings.visible, "Real low-pressure and radiation hazards produce a persistent visible warning")
	for warning: String in expedition.gameplay.status().warnings:
		_check(scene._warnings.text.contains(warning), "Field instruments expose actual survival alarm: " + warning)
	_check(scene._telemetry.text.contains("Health  100%") and scene._telemetry.text.contains("Suit O₂") and scene._telemetry.text.contains("Integrity"), "Field instruments display suit protection and correct 0–100 health scale")
	findings["vault_warnings"] = expedition.gameplay.status().warnings
	_click(scene, "authenticate_security")
	_wait(expedition, 6.0)
	_check(_attacks(expedition.take_physics_requests()).is_empty(), "Recovered operational knowledge stops further local sentinel challenges")
	_click(scene, "salvage", "anchorage:vault_salvage")
	if not _go(expedition, "refuge"):
		return
	_wait(expedition, 100.0)
	scene._refresh()
	_check(expedition.gameplay.status().warnings.is_empty() and not scene._warnings.visible, "Survival warning clears after genuine safe refuge conditions")
	var labels: Dictionary = {}
	for action: Dictionary in expedition.actions():
		if action.id == "construct":
			_check(action.target_id != "anchorage:refuge_slot", "Utility construction never offers the sole shelter mount")
			_check(not labels.has(action.label), "Each offered construction button identifies a distinct mount")
			labels[action.label] = true
	_disk_roundtrip(expedition, "preconstruction-refuge")
	_first_cache_preserves_shelter(scene, expedition)
	var first_beacon: Dictionary = _first_build(expedition, "beacon")
	if not _check(not first_beacon.is_empty() and str(first_beacon.target_id) != "anchorage:refuge_slot", "The first offered beacon uses a separate utility mount"):
		return
	var beacon_slot: String = str(first_beacon.target_id)
	if not _click(scene, "construct", beacon_slot, first_beacon.params):
		return
	if not _click(scene, "establish_refuge", "anchorage:refuge_slot"):
		return
	var beacon: Dictionary = expedition.gameplay.construction.placements[beacon_slot]
	_check(beacon.kind == "beacon" and bool(beacon.state.enabled), "Knowledge unlocks a functional beacon at a distinct mount beside the shelter")
	_check(expedition.gameplay.inventory.count("metal") == 1 and expedition.gameplay.inventory.count("sensor") == 0 and expedition.gameplay.inventory.count("battery") == 0 and expedition.gameplay.inventory.count("ancient_coupler") == 0, "Cache, shelter and beacon all fit the finite expedition resource budget with exact costs")
	_mass(expedition)
	var installed_energy: float = float(beacon.state.battery_j)
	_wait(expedition, 10.0)
	_check(absf(installed_energy - float(beacon.state.battery_j) - 20.0) < 0.00001, "Beacon draws two watts from its installed finite battery")
	var observations: Dictionary = expedition.gameplay.autonomy.actors["anchorage:survivor"].observations
	_check(observations.has(expedition.world.roles.refuge) and str(observations[expedition.world.roles.refuge].get("source_id", "")) == str(beacon.entity_id), "Beacon broadcasts genuine refuge measurements to the surviving explorer")
	_click(scene, "set_beacon", beacon_slot, {"enabled": false})
	var isolated_energy: float = float(beacon.state.battery_j)
	_wait(expedition, 3.0)
	_check(not beacon.state.enabled and absf(float(beacon.state.battery_j) - isolated_energy) < 0.000001, "Isolate button carries its false parameter and stops beacon drain")
	_click(scene, "set_beacon", beacon_slot, {"enabled": true})
	_wait(expedition, 1.0)
	_check(beacon.state.enabled and float(beacon.state.battery_j) < isolated_energy, "Enable button reactivates actual finite beacon operation")
	_check(scene._inventory.text.contains("Beacon") and scene._inventory.text.contains("Battery"), "Kit panel exposes installed beacon battery state")
	var battery_button: Button = _button(scene, "replace_battery")
	_check(battery_button != null and battery_button.disabled, "Using the spare battery for construction removes that suit-servicing option")
	var oxygen_before: float = float(expedition.gameplay.survival.state.oxygen_mol)
	_click(scene, "refill_oxygen")
	_check(float(expedition.gameplay.survival.state.oxygen_mol) > oxygen_before and expedition.gameplay.inventory.count("oxygen_cartridge") == 0, "Reachable suit-servicing control consumes its finite cartridge and restores actual reserve")
	_mass(expedition)
	_disk_roundtrip(expedition, "powered-beacon-and-shelter")
	findings["elapsed_s"] = expedition.elapsed_s
	findings["resources_remaining"] = expedition.gameplay.inventory.items.duplicate(true)
	findings["construction"] = expedition.gameplay.construction.snapshot()
	findings["survival"] = expedition.gameplay.survival.state.duplicate(true)

func _run() -> void:
	var packed: PackedScene = load("res://scenes/laboratories/habitat/habitat_lab.tscn") as PackedScene
	if not _check(packed != null, "Actual playable laboratory loads"):
		quit(1)
		return
	var scene: Control = packed.instantiate()
	# Prevent automatic load of a user's saved expedition and real-time advancement.
	# The normal _ready and production button callbacks still run unchanged.
	scene._capture_path = "test-harness-no-capture"
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(scene)
	await process_frame
	_campaign(scene)
	scene.queue_free()
	await process_frame
	for suffix: String in ["", ".previous", ".pending", ".previous.pending"]:
		if not save_path.is_empty() and FileAccess.file_exists(save_path + suffix):
			DirAccess.remove_absolute(save_path + suffix)
	print(JSON.stringify({"suite": "habitat_player_construction", "checks": checks, "failures": failures, "findings": findings, "evidence": "actual generated world, finite inventory, real infrastructure and UI signal bindings; headless functional qualification, not visual polish or rigid-body combat"}))
	quit(0 if failures.is_empty() else 1)
