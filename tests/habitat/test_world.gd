extends SceneTree
const GENERATOR = preload("res://core/world/orbital_generator.gd")
const REGISTRY = preload("res://core/entities/entity_registry.gd")
const JSON_CONTRACT = preload("res://core/persistence/json_contract.gd")
var checks: int = 0
var failures: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		push_error(label)

func _entity(id: String = "test:explorer") -> Dictionary:
	return {"schema_version": 1, "entity_id": id, "sector_id": "anchorage:dock", "kind": "explorer", "physics_domain": "none", "generation": 0, "pose_m": {"position_xyz": [1.0, 1.0, 0.0], "quaternion_xyzw": [0.0, 0.0, 0.0, 1.0]}, "linear_velocity_m_s": [0.0, 0.0, 0.0], "angular_velocity_rad_s": [0.0, 0.0, 0.0], "mass_kg": 92.0, "state": {"inventory": {}}}

func _construction_progression(world: Dictionary) -> void:
	_check(world.content_version == 3 and world.content_catalog[0].version == 3, "reserved shelter content revision is explicit")
	var slots: Dictionary = {}
	for slot in world.construction_slots:
		slots[slot.id] = slot
	_check(slots["anchorage:refuge_slot"].allowed == ["shelter"], "optional equipment cannot occupy the only shelter berth")
	_check(slots["anchorage:refuge_slot"].position_m == [4.0, 1.0, 0.0], "shelter mounting identity and physical anchor stay stable")
	_check(slots["anchorage:refuge_storage_mount"].allowed == ["storage"] and slots["anchorage:refuge_beacon_mount"].allowed == ["beacon"], "separate refuge equipment mounts remain usable")
	_check(slots["anchorage:refuge_aux_slot"].allowed == ["storage", "beacon"], "existing auxiliary mounting permissions remain available")
	var unsafe: Dictionary = world.duplicate(true)
	unsafe.construction_slots[0].allowed = ["shelter", "storage", "beacon"]
	_check(not GENERATOR.validate(unsafe).ok, "new content cannot regress to a shared sole shelter mount")
	unsafe = world.duplicate(true)
	unsafe.construction_slots.remove_at(0)
	_check(not GENERATOR.validate(unsafe).ok, "new content cannot omit its reserved refuge berth")
	var legacy: Dictionary = world.duplicate(true)
	legacy.content_version = 2
	legacy.content_catalog[0].version = 2
	legacy.construction_slots[0].allowed = ["shelter", "storage", "beacon"]
	for slot in legacy.construction_slots:
		slot.erase("label")
	var historical: String = JSON_CONTRACT.canonical(legacy)
	_check(GENERATOR.validate(legacy).ok, "saved revision two permissions remain readable")
	_check(JSON_CONTRACT.canonical(legacy) == historical, "legacy content validation does not relocate or rewrite mounting definitions")
	unsafe = world.duplicate(true)
	unsafe.content_version = 999
	_check(not GENERATOR.validate(unsafe).ok, "unknown content revision requires explicit migration")
	unsafe.content_version = []
	_check(not GENERATOR.validate(unsafe).ok, "hostile content revision type is rejected before conversion")

func _run() -> void:
	var world: Dictionary = GENERATOR.generate(31003)
	_check(GENERATOR.validate(world).ok, "default district validates with real content")
	_construction_progression(world)
	_check(world.sectors.size() == 10 and world.graph.compartments.size() == 10, "ten persistent compartments")
	_check(world.traversal.size() > world.sectors.size() - 1, "alternative routes exist")
	_check(world.graph.connections.size() == world.traversal.size() + 1, "explicit vacuum boundary distinct from traversal")
	_check(JSON_CONTRACT.canonical(world) == JSON_CONTRACT.canonical(GENERATOR.generate(31003)), "same seed exactly reproduces JSON")
	_check(JSON_CONTRACT.canonical(world) != JSON_CONTRACT.canonical(GENERATOR.generate(31004)), "different seed changes physical modular dimensions")
	var previous_ids: Array = []
	for room in world.sectors:
		previous_ids.append(room.id)
	for seed in range(100):
		var candidate: Dictionary = GENERATOR.generate(seed)
		_check(GENERATOR.validate(candidate).ok, "seed %d connectivity, identity and content" % seed)
		_check(candidate.resources[0].items.fuse >= 1 and candidate.resources[1].items.coolant_patch >= 1, "seed %d guaranteed recovery resources" % seed)
		var ids: Array = []
		for room in candidate.sectors:
			ids.append(room.id)
		_check(ids == previous_ids, "seed %d authored stable roles" % seed)
	var changed: Dictionary = world.duplicate(true)
	changed.sectors.append(changed.sectors[0].duplicate(true))
	_check(not GENERATOR.validate(changed).ok, "duplicate sector identity rejected")
	changed = world.duplicate(true)
	changed.graph.compartments[0].gas_mol.O2 = -1.0
	_check(not GENERATOR.validate(changed).ok, "negative gas rejected")
	changed = world.duplicate(true)
	changed.graph.connections[0].a = "missing"
	_check(not GENERATOR.validate(changed).ok, "dangling graph endpoint rejected")
	changed = world.duplicate(true)
	for edge in changed.traversal:
		if edge.a == changed.roles.dock or edge.b == changed.roles.dock:
			edge.blocked = true
	_check(not GENERATOR.validate(changed).ok, "disconnected start rejected")
	changed = world.duplicate(true)
	changed.content_catalog[0].path = "res://content/orbitals/missing.gd"
	_check(not GENERATOR.validate(changed).ok, "unavailable content rejected")
	changed = world.duplicate(true)
	changed.environment_packages[0].layers[0].albedo = "res://../escape.svg"
	_check(not GENERATOR.validate(changed).ok, "unsafe asset traversal rejected")
	changed = world.duplicate(true)
	changed.generation_version = 999
	_check(not GENERATOR.validate(changed).ok, "future generator version rejected")
	changed = world.duplicate(true)
	changed.sectors[0].origin_m[0] = NAN
	_check(not GENERATOR.validate(changed).ok, "nonfinite world rejected")
	changed = world.duplicate(true)
	changed.inhabitants.append(changed.resources[0].duplicate(true))
	_check(not GENERATOR.validate(changed).ok, "identity duplicated across registries rejected")
	_check(not GENERATOR.validate({"world_id": "bad"}).ok, "incomplete world rejected")
	_check(not GENERATOR.validate([]).ok, "non-object world rejected")
	changed = world.duplicate(true)
	changed.resources[0].items.metal = -1
	_check(not GENERATOR.validate(changed).ok, "negative resource inventory rejected")
	changed = world.duplicate(true)
	changed.resources[0].items.fuse = "1"
	_check(not GENERATOR.validate(changed).ok, "numeric strings are not physical quantities")
	changed = world.duplicate(true)
	changed.resources[2].requires_knowledge = "unlearnable"
	_check(not GENERATOR.validate(changed).ok, "impossible knowledge gate rejected")
	changed = world.duplicate(true)
	changed.traversal[0].a_anchor_m[0] = 10000.0
	_check(not GENERATOR.validate(changed).ok, "off-room traversal anchor rejected")
	changed = world.duplicate(true)
	changed.traversal[0].blocked = "false"
	_check(not GENERATOR.validate(changed).ok, "string traversal flag rejected")
	changed = world.duplicate(true)
	changed.construction_slots[0].position_m[1] = -5.0
	_check(not GENERATOR.validate(changed).ok, "construction outside physical compartment rejected")
	changed = world.duplicate(true)
	changed.resources = 3
	_check(not GENERATOR.validate(changed).ok, "noniterable resource input rejected without exception")
	changed = world.duplicate(true)
	changed.graph.compartments[0].volume_m3 = []
	_check(not GENERATOR.validate(changed).ok, "array quantity rejected without conversion")
	var named_a: Dictionary = GENERATOR.generate_namespaced(31003, "outer_anchorage")
	var named_b: Dictionary = GENERATOR.generate_namespaced(31003, "inner_anchorage")
	_check(named_a.ok and named_b.ok and GENERATOR.validate(named_a.world).ok and GENERATOR.validate(named_b.world).ok, "independent hierarchical instances validate")
	var overlap: bool = false
	for a in named_a.world.sectors:
		for b in named_b.world.sectors:
			if a.id == b.id:
				overlap = true
	_check(not overlap, "distinct orbital instances have no sector identity collisions")
	_check(named_a.world.content_catalog == named_b.world.content_catalog, "instances reuse immutable content catalog")
	_check(not GENERATOR.generate_namespaced(1, "../escape").ok, "invalid identity namespace rejected")
	var registry = REGISTRY.new()
	var entity: Dictionary = _entity()
	_check(registry.register(entity, previous_ids).ok, "register authoritative entity")
	_check(not registry.register(entity, previous_ids).ok, "duplicate physical owner rejected")
	_check(not registry.update_state(entity.entity_id, 9, {}).ok, "stale generation rejected")
	_check(registry.update_state(entity.entity_id, 0, {"inventory": {"metal": 2}}).ok, "generation-fenced state mutation")
	_check(registry.get_record(entity.entity_id).generation == 1, "generation increments")
	var record: Dictionary = registry.get_record(entity.entity_id)
	record.state.inventory.metal = 999
	_check(registry.get_record(entity.entity_id).state.inventory.metal == 2, "snapshot alias cannot mutate authoritative state")
	var saved: Dictionary = registry.snapshot()
	var restored = REGISTRY.new()
	_check(restored.restore(saved, previous_ids).ok, "registry round trip")
	_check(JSON_CONTRACT.canonical(saved) == JSON_CONTRACT.canonical(restored.snapshot()), "registry stable identity round trip")
	saved.entities.append(saved.entities[0].duplicate(true))
	_check(not restored.restore(saved, previous_ids).ok, "duplicate entity load rejected")
	_check(restored.snapshot().entities.size() == 1, "rejected load is transactional")
	entity = _entity()
	entity.physics_domain = "2d"
	entity.linear_velocity_m_s[2] = 0.1
	_check(not REGISTRY.validate_record(entity).ok, "off-plane momentum not silently discarded")
	entity = _entity()
	entity.pose_m.quaternion_xyzw = [0.0, 0.0, 0.0, 0.5]
	_check(not REGISTRY.validate_record(entity).ok, "unnormalized orientation rejected")
	entity = _entity()
	entity.generation = "0"
	_check(not REGISTRY.validate_record(entity).ok, "string entity generation rejected")
	entity = _entity()
	entity.mass_kg = []
	_check(not REGISTRY.validate_record(entity).ok, "array mass rejected")
	entity = _entity()
	entity.extra_runtime_field = "temporary"
	_check(not REGISTRY.validate_record(entity).ok, "foundation entity schema extra field rejected")
	entity = _entity()
	entity.state.runtime_handle = 19
	_check(not REGISTRY.validate_record(entity).ok, "temporary engine handle forbidden")
	var node := Node.new()
	_check(not JSON_CONTRACT.validate({"node": node}).ok, "engine object forbidden")
	node.free()
	_check(not JSON_CONTRACT.validate({"n": INF}).ok, "infinite JSON forbidden")
	var textual_keys: Dictionary = {}
	textual_keys.added_field = 12
	_check(JSON_CONTRACT.validate(textual_keys).ok, "GDScript interned dictionary keys are textual")
	_check(JSON.parse_string(JSON_CONTRACT.canonical(textual_keys)).added_field == 12, "interned keys round trip as JSON text")
	_check(not JSON_CONTRACT.validate({12: "not a textual key"}).ok, "numeric dictionary keys rejected")
	print(JSON.stringify({"suite": "habitat_world", "checks": checks, "failures": failures, "seed_range": [0, 99], "evidence": "headless functional only"}))
	quit(0 if failures.is_empty() else 1)
