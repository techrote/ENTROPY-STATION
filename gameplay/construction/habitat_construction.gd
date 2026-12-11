extends RefCounted
## Named authored slots are placement authority until physical integration 004.
## Resulting entities retain canonical metre poses and domain none.
const VALUES = preload("res://gameplay/habitat/habitat_values.gd")
const RECIPES: Dictionary = {
	"shelter": {"label": "Survey shelter", "cost": {"metal": 2, "sealant": 1}, "knowledge": "", "mass_kg": 1.75},
	"storage": {"label": "Salvage cache", "cost": {"metal": 2}, "knowledge": "", "mass_kg": 1.6},
	"beacon": {"label": "Service relay beacon", "cost": {"metal": 1, "sensor": 1}, "knowledge": "vault_protocol", "mass_kg": 1.2}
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
	placements[slot_id] = entity
	return VALUES.receipt(true, "", {"entity": entity.duplicate(true)})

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
		if entity.get("pose_m") != {"position_xyz": staged_slots[slot_id].position_m, "quaternion_xyzw": [0.0, 0.0, 0.0, 1.0]}:
			return VALUES.receipt(false, "Construction pose does not match mounting slot")
	slots = staged_slots.duplicate(true)
	placements = data.placements.duplicate(true)
	return VALUES.receipt(true)
