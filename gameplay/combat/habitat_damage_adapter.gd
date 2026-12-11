extends RefCounted
## Applies only explicit impact receipts from an authoritative physics integration.
## The habitat layer never invents a hit from a defence aim/attack request.
const VALUES = preload("res://gameplay/habitat/habitat_values.gd")
var accepted_impacts: Dictionary = {}
var generation: int = 0

func apply_impact(receipt: Dictionary, survival: RefCounted) -> Dictionary:
	if not VALUES.json_value(receipt) or receipt.get("event_type") != "physical_impact" or receipt.get("target_entity_id") != "player:explorer":
		return VALUES.receipt(false, "Expected a physical impact receipt")
	var id: String = str(receipt.get("impact_id", ""))
	if id.is_empty() or accepted_impacts.has(id) or receipt.get("expected_generation") != generation:
		return VALUES.receipt(false, "Duplicate or stale impact")
	if receipt.get("authority") not in ["2d", "3d"] or not VALUES.nonnegative(receipt.get("energy_j")):
		return VALUES.receipt(false, "Impact requires physical-domain authority and energy")
	var energy: float = minf(float(receipt.energy_j), 1000000.0)
	var result: Dictionary = survival.apply_damage(minf(energy * 0.05, 100.0), minf(energy * 0.0005, 1.0))
	if not bool(result.ok):
		return result
	accepted_impacts[id] = true
	generation += 1
	return VALUES.receipt(true, "", {"generation": generation, "injury": minf(energy * 0.05, 100.0)})

func snapshot() -> Dictionary:
	return {"schema_version": 1, "generation": generation, "accepted_impacts": accepted_impacts.duplicate(true)}

func restore(data: Dictionary) -> Dictionary:
	if not VALUES.json_value(data) or data.get("schema_version") != 1 or not VALUES.integer_count(data.get("generation")) or not data.get("accepted_impacts") is Dictionary:
		return VALUES.receipt(false, "Invalid impact history")
	for id: String in data.accepted_impacts:
		if id.is_empty() or data.accepted_impacts[id] != true:
			return VALUES.receipt(false, "Invalid impact identity")
	if int(data.generation) != data.accepted_impacts.size():
		return VALUES.receipt(false, "Impact generation mismatch")
	generation = int(data.generation)
	accepted_impacts = data.accepted_impacts.duplicate(true)
	return VALUES.receipt(true)
