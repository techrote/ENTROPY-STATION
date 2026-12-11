extends RefCounted
## Consumes confirmed impacts from the actual physics owner, never aim requests.
## The envelope entity/generation identify the target body. The payload identifies
## its source, energy and the separately fenced injury-journal generation.
const VALUES = preload("res://gameplay/habitat/habitat_values.gd")
const MAX_IMPACT_AGE_TICKS: int = 120
var accepted_impacts: Dictionary = {}
var sources: Dictionary = {}
var generation: int = 0
var last_tick: int = 0
var last_target_generation: int = 0

func apply_impact(receipt: Dictionary, survival: RefCounted, current_tick: int, target_physics_generation: int) -> Dictionary:
	if not VALUES.json_value(receipt) or not VALUES.nonnegative_integer(receipt.get("schema_version")) or receipt.get("schema_version") != 1 or receipt.get("event_type") != "physical_impact" or receipt.get("entity_id") != "player:explorer":
		return VALUES.receipt(false, "Expected a normalized physical impact envelope")
	if current_tick < 0 or target_physics_generation < 0 or not receipt.get("payload") is Dictionary:
		return VALUES.receipt(false, "Impact requires current physical clock and body-generation context")
	for key: String in ["tick", "sequence", "generation"]:
		if not VALUES.nonnegative_integer(receipt.get(key)):
			return VALUES.receipt(false, "Invalid impact envelope " + key)
	var tick: int = int(receipt.tick)
	var sequence: int = int(receipt.sequence)
	if sequence <= 0 or int(receipt.generation) != target_physics_generation or target_physics_generation < last_target_generation or tick > current_tick or current_tick - tick > MAX_IMPACT_AGE_TICKS or tick < last_tick:
		return VALUES.receipt(false, "Impact is stale, future-dated or belongs to a retired body generation")
	var payload: Dictionary = receipt.payload
	for key: String in ["impact_id", "source_entity_id", "authority"]:
		if not payload.get(key) is String and not payload.get(key) is StringName:
			return VALUES.receipt(false, "Physical impact identities must be stable strings")
	var id: String = str(payload.get("impact_id", ""))
	var source: String = str(payload.get("source_entity_id", ""))
	var authority: String = str(payload.get("authority", ""))
	if id.is_empty() or source.is_empty() or accepted_impacts.has(id) or not VALUES.nonnegative_integer(payload.get("expected_damage_generation")) or payload.get("expected_damage_generation") != generation:
		return VALUES.receipt(false, "Duplicate impact or stale injury-journal generation")
	if authority not in ["2d", "3d"] or not VALUES.nonnegative(payload.get("energy_j")):
		return VALUES.receipt(false, "Impact requires physical-domain authority and energy")
	if accepted_impacts.size() >= 10000:
		return VALUES.receipt(false, "Persistent impact history capacity reached")
	var source_key: String = authority + "|" + source
	var previous: Dictionary = sources.get(source_key, {"sequence": 0, "tick": 0})
	if sequence <= int(previous.sequence) or tick < int(previous.tick):
		return VALUES.receipt(false, "Duplicate or stale source impact sequence")
	var energy: float = minf(float(payload.energy_j), 1000000.0)
	var result: Dictionary = survival.apply_damage(minf(energy * 0.05, 100.0), minf(energy * 0.0005, 1.0))
	if not bool(result.ok):
		return result
	accepted_impacts[id] = {"source_key": source_key, "sequence": sequence, "tick": tick, "target_generation": target_physics_generation}
	sources[source_key] = {"sequence": sequence, "tick": tick}
	generation += 1
	last_tick = tick
	last_target_generation = target_physics_generation
	return VALUES.receipt(true, "", {"damage_generation": generation, "tick": tick, "injury": minf(energy * 0.05, 100.0)})

func snapshot() -> Dictionary:
	return {"schema_version": 2, "generation": generation, "last_tick": last_tick, "last_target_generation": last_target_generation, "accepted_impacts": accepted_impacts.duplicate(true), "sources": sources.duplicate(true)}

func restore(data: Dictionary) -> Dictionary:
	# Early experimental v1 saves had no confirmed physical impacts. Their empty
	# history can migrate losslessly; nonempty unsequenced histories cannot.
	if data.get("schema_version") == 1 and data.get("generation") == 0 and data.get("accepted_impacts") is Dictionary and data.accepted_impacts.is_empty() and data.get("sources", {}) == {} and data.get("last_tick", 0) == 0:
		data = data.duplicate(true)
		data.schema_version = 2
		data.sources = {}
		data.last_tick = 0
		data.last_target_generation = 0
	if not VALUES.json_value(data) or data.get("schema_version") != 2 or not VALUES.nonnegative_integer(data.get("generation")) or not data.get("accepted_impacts") is Dictionary or not data.get("sources") is Dictionary or not VALUES.nonnegative_integer(data.get("last_tick")) or not VALUES.nonnegative_integer(data.get("last_target_generation")):
		return VALUES.receipt(false, "Invalid impact history")
	var reconstructed_sources: Dictionary = {}
	var source_rows: Dictionary = {}
	var pairs: Dictionary = {}
	var highest_tick: int = 0
	var highest_target_generation: int = 0
	for id: String in data.accepted_impacts:
		var impact: Variant = data.accepted_impacts[id]
		if id.is_empty() or not impact is Dictionary or not impact.get("source_key") is String:
			return VALUES.receipt(false, "Invalid impact identity")
		var source: String = impact.source_key
		if (not source.begins_with("2d|") and not source.begins_with("3d|")) or source.length() < 4:
			return VALUES.receipt(false, "Invalid impact physical source")
		for key: String in ["sequence", "tick", "target_generation"]:
			if not VALUES.nonnegative_integer(impact.get(key)):
				return VALUES.receipt(false, "Invalid impact historical clock")
		var pair: String = source + "#" + str(int(impact.sequence))
		if int(impact.sequence) <= 0 or pairs.has(pair):
			return VALUES.receipt(false, "Repeated physical source sequence in impact history")
		pairs[pair] = true
		if not reconstructed_sources.has(source) or int(impact.sequence) > int(reconstructed_sources[source].sequence):
			reconstructed_sources[source] = {"sequence": int(impact.sequence), "tick": int(impact.tick)}
		if not source_rows.has(source):
			source_rows[source] = []
		source_rows[source].append(impact)
		highest_tick = maxi(highest_tick, int(impact.tick))
		highest_target_generation = maxi(highest_target_generation, int(impact.target_generation))
	if int(data.generation) != data.accepted_impacts.size() or data.sources.size() > data.accepted_impacts.size():
		return VALUES.receipt(false, "Impact generation mismatch")
	for source: String in source_rows:
		var rows: Array = source_rows[source]
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.sequence) < int(b.sequence))
		var previous_tick: int = -1
		for row: Dictionary in rows:
			if int(row.tick) < previous_tick:
				return VALUES.receipt(false, "Physical source history moves backwards in time")
			previous_tick = int(row.tick)
	if not VALUES.equivalent(reconstructed_sources, data.sources) or highest_tick != int(data.last_tick) or highest_target_generation != int(data.last_target_generation):
		return VALUES.receipt(false, "Physical replay fences do not reconcile to confirmed impacts")
	generation = int(data.generation)
	last_tick = int(data.last_tick)
	last_target_generation = int(data.last_target_generation)
	accepted_impacts = data.accepted_impacts.duplicate(true)
	sources = data.sources.duplicate(true)
	return VALUES.receipt(true)
