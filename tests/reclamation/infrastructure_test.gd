extends SceneTree
const Bridge = preload("res://scripts/reclamation/habitat_bridge.gd")
const Save = preload("res://core/persistence/planar_save_store.gd")
var failures: Array = []
var checks: int = 0
func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
func _initialize() -> void:
	var bridge = Bridge.new()
	var initial: Dictionary = bridge.initialise()
	check(initial.ok, "valid district gas/infrastructure graph")
	if not initial.ok:
		print(JSON.stringify(initial)); quit(1); return
	check(bridge.power_fraction("gravity") == 0.0, "damaged generator has no synthetic gravity power")
	var oxygen: float = float(bridge.simulation.state.compartments.gallery.gas_mol.O2)
	bridge.advance(1.0)
	check(float(bridge.simulation.state.compartments.gallery.gas_mol.O2) <= oxygen, "finite gas state evolves")
	check(bridge.restore_power().ok, "paid fuse accepted")
	check(bridge.inventory.count("fuse") == 0 and bridge.power_fraction("gravity") > 0.9, "one fuse establishes actual electrical delivery")
	check(not bridge.restore_power().ok, "replayed generator repair rejected")
	check(bridge.salvage().ok and not bridge.salvage().ok, "salvage credited exactly once")
	check(bridge.inventory.count("data_core") == 1, "stable salvage inventory")
	var restored = Bridge.new()
	restored.initialise()
	bridge.charging_actor="drone"
	check(restored.restore(bridge.snapshot()).ok, "habitat/resources/progress restore")
	check(restored.charging_actor=="drone","charging connection identity survives restore")
	var foreign: Dictionary=bridge.snapshot();foreign.simulation.graph_id="other_district"
	check(not restored.restore(foreign).ok,"foreign district topology explicitly rejected")
	var bad: Dictionary = bridge.snapshot(); bad.progress.salvage_collected = false
	check(not restored.restore(bad).ok, "inconsistent paid progression rejected")
	var pressure: float = float(bridge.simulation.compartment("gallery").pressure_pa)
	bridge.set_completed_opening("main_gate", 1.0)
	bridge.command("set_machine", "ventilator", {"enabled": false})
	bridge.advance(2.0)
	check(float(bridge.simulation.compartment("gallery").pressure_pa) < pressure, "physical aperture vents actual compartment")
	check(bridge.toggle_gravity().ok and bridge.power_fraction("gravity") == 0.0, "gravity failure uses infrastructure power")
	var legacy: Dictionary = Save.decode(JSON.stringify({"format":"entropy.habitat","schema_version":1}))
	check(not legacy.ok and legacy.reason == "unknown_save_format", "legacy3D/habitat save explicitly rejected")
	print(JSON.stringify({"suite":"ES007 infrastructure", "checks":checks, "failures":failures, "status":"PASS" if failures.is_empty() else "FAIL"}))
	quit(0 if failures.is_empty() else 1)
