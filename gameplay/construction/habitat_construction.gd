extends RefCounted
## Named authored slots are placement authority until physical integration 004.
## Resulting entities retain canonical metre poses and domain none.
const VALUES = preload("res://gameplay/habitat/habitat_values.gd")
const ACCOUNT = preload("res://gameplay/construction/resource_account.gd")
const BEACON_CAPACITY_J: float = 1800000.0
const BEACON_POWER_W: float = 2.0
const RECIPES: Dictionary = {
	"shelter": {"label": "Survey shelter", "cost": {"metal": 2, "sealant": 1}, "knowledge": "", "mass_kg": 1.75},
	"storage": {"label": "Salvage cache", "cost": {"metal": 2}, "knowledge": "", "mass_kg": 1.6},
	"beacon": {"label": "Service relay beacon", "cost": {"metal": 1, "sensor": 1, "battery": 1, "ancient_coupler": 1}, "knowledge": "vault_protocol", "mass_kg": 3.7}
}
var placements: Dictionary = {}
var slots: Dictionary = {}

func setup(world: Dictionary) -> Dictionary:
	var staged: Dictionary = {}
	for row: Variant in world.get("construction_slots", []):
		if not row is Dictionary or not row.get("id") is String or staged.has(row.id) or not row.get("sector_id") is String or not row.get("position_m") is Array or row.position_m.size() != 3 or not row.get("allowed") is Array:
			return VALUES.receipt(false, "Invalid construction slot")
		for coordinate: Variant in row.position_m:
			if not VALUES.finite_number(coordinate):
				return VALUES.receipt(false, "Invalid construction coordinates")
		staged[row.id] = row.duplicate(true)
	slots = staged
	placements.clear()
	return VALUES.receipt(true)

func check_placement(recipe: String, slot_id: String, sector_id: String, knowledge: Dictionary, environment: Dictionary) -> Dictionary:
	if not RECIPES.has(recipe) or not slots.has(slot_id):
		return VALUES.receipt(false, "Unknown construction recipe or slot")
	var slot: Dictionary = slots[slot_id]
	if slot.sector_id != sector_id:
		return VALUES.receipt(false, "Construction requires local access")
	if placements.has(slot_id):
		return VALUES.receipt(false, "Construction slot already occupied")
	if recipe not in slot.allowed:
		return VALUES.receipt(false, "Recipe is incompatible with this mounting point")
	var required: String = str(RECIPES[recipe].knowledge)
	if not required.is_empty() and not knowledge.has(required):
		return VALUES.receipt(false, "Operating principle is not yet understood")
	if recipe == "shelter":
		if float(environment.get("pressure_pa", 0.0)) < 50000.0 or float(environment.get("oxygen_partial_pa", 0.0)) < 16000.0 or float(environment.get("fire_w", 0.0)) > 0.0 or float(environment.get("radiation_sv_s", 0.0)) > 0.000001:
			return VALUES.receipt(false, "Restore a breathable, cool, shielded compartment first")
		if float(environment.get("temperature_k", 0.0)) < 275.0 or float(environment.get("temperature_k", 0.0)) > 310.0:
			return VALUES.receipt(false, "Shelter temperature is outside operational limits")
	return VALUES.receipt(true, "", {"cost": RECIPES[recipe].cost.duplicate(true)})

func commit_placement(recipe: String, slot_id: String, transaction_id: String) -> Dictionary:
	if not RECIPES.has(recipe) or not slots.has(slot_id) or placements.has(slot_id):
		return VALUES.receipt(false, "Placement changed before construction")
	var slot: Dictionary = slots[slot_id]
	var entity: Dictionary = {
		"schema_version": 1, "entity_id": "construction:" + slot_id,
		"sector_id": slot.sector_id, "kind": recipe, "physics_domain": "none",
		"generation": 0,
		"pose_m": {"position_xyz": slot.position_m.duplicate(), "quaternion_xyzw": [0.0, 0.0, 0.0, 1.0]},
		"linear_velocity_m_s": [0.0, 0.0, 0.0], "angular_velocity_rad_s": [0.0, 0.0, 0.0],
		"mass_kg": float(RECIPES[recipe].mass_kg),
		"state": {"slot_id": slot_id, "transaction_id": transaction_id, "physical_attachment": "pending_mission_001"}
	}
	if recipe == "storage":
		entity.state.stored_items = {}
	if recipe == "beacon":
		entity.state.enabled = true
		entity.state.battery_j = BEACON_CAPACITY_J
		entity.state.discharged_j = 0.0
		entity.state.last_report = {}
	placements[slot_id] = entity
	return VALUES.receipt(true, "", {"entity": entity.duplicate(true)})

func advance(delta_s: float, environment: Dictionary) -> Dictionary:
	if not is_finite(delta_s) or delta_s < 0.0 or delta_s > 3600.0:
		return VALUES.receipt(false, "Invalid construction update")
	var reports: Dictionary = {}
	for slot_id: String in placements:
		var entity: Dictionary = placements[slot_id]
		if entity.kind != "beacon" or not bool(entity.state.enabled):
			continue
		var energy_j: float = minf(float(entity.state.battery_j), BEACON_POWER_W * delta_s)
		entity.state.battery_j = float(entity.state.battery_j) - energy_j
		entity.state.discharged_j = float(entity.state.discharged_j) + energy_j
		if float(entity.state.battery_j) <= 0.0:
			entity.state.last_report = {}
			continue
		var room: Dictionary = environment.get("compartments", {}).get(str(entity.sector_id), {})
		if room.is_empty():
			continue
		var report: Dictionary = {"sector_id": entity.sector_id, "source_id": entity.entity_id, "environment": room.duplicate(true)}
		entity.state.last_report = report.duplicate(true)
		reports[entity.entity_id] = report
	return VALUES.receipt(true, "", {"beacon_reports": reports})

func set_beacon(slot_id: String, enabled: bool, sector_id: String) -> Dictionary:
	if not placements.has(slot_id) or placements[slot_id].kind != "beacon" or placements[slot_id].sector_id != sector_id:
		return VALUES.receipt(false, "Beacon requires local access")
	if enabled and float(placements[slot_id].state.battery_j) <= 0.0:
		return VALUES.receipt(false, "Beacon battery is exhausted")
	placements[slot_id].state.enabled = enabled
	if not enabled:
		placements[slot_id].state.last_report = {}
	return VALUES.receipt(true, "", {"message": "Service beacon enabled." if enabled else "Service beacon isolated."})

static func stored_mass_kg(items: Dictionary) -> float:
	var mass: float = 0.0
	for item: String in items:
		if ACCOUNT.CATALOG.has(item):
			mass += float(items[item]) * float(ACCOUNT.CATALOG[item].mass_kg)
	return mass

func snapshot() -> Dictionary:
	return {"schema_version": 1, "placements": placements.duplicate(true)}

func restore(data: Dictionary, source_world: Dictionary) -> Dictionary:
	if not VALUES.json_value(data) or data.get("schema_version") != 1 or not data.get("placements") is Dictionary:
		return VALUES.receipt(false, "Invalid construction snapshot")
	var staged_slots: Dictionary = {}
	for row: Dictionary in source_world.get("construction_slots", []):
		staged_slots[str(row.id)] = row
	for slot_id: String in data.placements:
		var entity: Variant = data.placements[slot_id]
		if not staged_slots.has(slot_id) or not entity is Dictionary or entity.get("entity_id") != "construction:" + slot_id or entity.get("sector_id") != staged_slots[slot_id].sector_id or not RECIPES.has(entity.get("kind")) or entity.get("physics_domain") != "none":
			return VALUES.receipt(false, "Invalid construction identity")
		if not entity.get("state") is Dictionary or entity.state.get("slot_id") != slot_id or not entity.state.get("transaction_id") is String:
			return VALUES.receipt(false, "Construction has no resource transaction")
		var expected_mass: float = float(RECIPES[entity.kind].mass_kg)
		if entity.kind == "storage":
			if not entity.state.get("stored_items") is Dictionary:
				return VALUES.receipt(false, "Storage inventory missing")
			for item: String in entity.state.stored_items:
				if not ACCOUNT.CATALOG.has(item) or not VALUES.integer_count(entity.state.stored_items[item]):
					return VALUES.receipt(false, "Invalid stored item")
			expected_mass += stored_mass_kg(entity.state.stored_items)
		if entity.kind == "beacon":
			if not entity.state.get("enabled") is bool or not VALUES.nonnegative(entity.state.get("battery_j")) or not VALUES.nonnegative(entity.state.get("discharged_j")) or not entity.state.get("last_report") is Dictionary:
				return VALUES.receipt(false, "Invalid beacon state")
			if absf(float(entity.state.battery_j) + float(entity.state.discharged_j) - BEACON_CAPACITY_J) > 0.001:
				return VALUES.receipt(false, "Beacon energy ledger mismatch")
			if not entity.state.last_report.is_empty() and (entity.state.last_report.get("sector_id") != entity.sector_id or entity.state.last_report.get("source_id") != entity.entity_id or not entity.state.last_report.get("environment") is Dictionary):
				return VALUES.receipt(false, "Invalid beacon observation")
		if entity.get("schema_version") != 1 or entity.get("generation") != 0 or entity.state.get("physical_attachment") != "pending_mission_001" or not VALUES.equivalent(entity.get("mass_kg"), expected_mass):
			return VALUES.receipt(false, "Construction mass or attachment authority changed")
		if not VALUES.equivalent(entity.get("linear_velocity_m_s"), [0.0, 0.0, 0.0]) or not VALUES.equivalent(entity.get("angular_velocity_rad_s"), [0.0, 0.0, 0.0]):
			return VALUES.receipt(false, "Unattached construction cannot acquire physical motion")
		if not VALUES.equivalent(entity.get("pose_m"), {"position_xyz": staged_slots[slot_id].position_m, "quaternion_xyzw": [0.0, 0.0, 0.0, 1.0]}):
			return VALUES.receipt(false, "Construction pose does not match mounting slot")
	slots = staged_slots.duplicate(true)
	placements = data.placements.duplicate(true)
	return VALUES.receipt(true)
