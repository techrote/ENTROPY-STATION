extends RefCounted
## Deterministic modular district with independently authored physical topology.
const DEFINITION = preload("res://content/orbitals/anchorage_definition.gd")
const JSON_CONTRACT = preload("res://core/persistence/json_contract.gd")
const GENERATION_VERSION: int = 1
const GAS_R: float = 8.31446261815324

static func generate(seed: int = 31003) -> Dictionary:
	var state: Array = [seed & 0x7fffffff]
	var roles: Dictionary = {}
	var sectors: Array = []
	var compartments: Array = []
	var environments: Array = []
	var landmarks: Array = []
	var x_m: float = 0.0
	var definitions: Array = DEFINITION.rooms()
	var main_count: int = 8
	for i in range(definitions.size()):
		var def: Dictionary = definitions[i]
		var alias: String = str(def.alias)
		var id: String = "anchorage:" + alias
		roles[alias] = id
		var variation: float = float(_next(state) % 3 - 1)
		var width: float = float(def.width_m) + variation
		var height: float = float(def.height_m)
		var origin: Array = [x_m, 0.0, 0.0]
		if i == 8:
			origin = [float(sectors[2].origin_m[0]) + 5.0, 16.0, 0.0]
			width = float(sectors[5].origin_m[0]) - float(origin[0]) + 7.0
		elif i == 9:
			origin = [float(sectors[4].origin_m[0]) + 2.0, -14.0, 0.0]
		var depth: float = 2.8 + 0.1 * float(_next(state) % 4)
		var volume: float = width * height * depth
		var temperature: float = float(def.temperature_k)
		var amount: float = float(def.pressure_pa) * volume / (GAS_R * temperature)
		compartments.append({"id": id, "volume_m3": volume, "temperature_k": temperature, "gas_mol": {"O2": amount * 0.21, "N2": amount * 0.79}})
		var anchors: Array = [
			{"id": id + ":entry", "position_m": [0.8, 1.0, 0.0]},
			{"id": id + ":exit", "position_m": [width - 0.8, 1.0, 0.0]},
			{"id": id + ":service", "position_m": [width * 0.5, height - 0.8, 0.0]}
		]
		var environment_id: String = id + ":environment"
		var landmark_id: String = id + ":landmark"
		var sector: Dictionary = {
			"id": id, "alias": alias, "label": str(def.label), "kind": "compartment",
			"district_id": "anchorage:maintenance_district", "origin_m": origin,
			"extent_m": [width, height], "depth_m": depth, "volume_m3": volume,
			"environment_id": environment_id, "tradition_id": "tradition:" + str(def.tradition),
			"landmark_id": landmark_id, "description": str(def.description),
			"tags": def.tags.duplicate(), "anchors": anchors
		}
		sectors.append(sector)
		landmarks.append({"id": landmark_id, "sector_id": id, "label": str(def.label), "observation": str(def.description), "authored": true})
		environments.append(_environment(environment_id, width, height, str(def.tradition), anchors))
		if i < main_count:
			x_m += width
	var connections: Array = []
	var traversal: Array = []
	for i in range(main_count - 1):
		_add_route(sectors[i], sectors[i + 1], "main_%d" % i, connections, traversal)
	_add_route(sectors[2], sectors[8], "bypass_west", connections, traversal, "service", "entry")
	_add_route(sectors[8], sectors[5], "bypass_east", connections, traversal, "exit", "service")
	_add_route(sectors[4], sectors[9], "scar_access", connections, traversal, "entry", "service")
	connections.append({"id": "anchorage:scar_breach", "a": roles.scar, "b": "vacuum", "area_m2": 0.002, "open_fraction": 1.0})
	var slots: Array = [
		{"id": "anchorage:refuge_slot", "label": "Primary refuge berth", "sector_id": roles.refuge, "position_m": [4.0, 1.0, 0.0], "allowed": ["shelter"]},
		{"id": "anchorage:workshop_slot", "label": "Workshop equipment pad", "sector_id": roles.workshop, "position_m": [6.0, 1.0, 0.0], "allowed": ["storage", "beacon"]},
		{"id": "anchorage:refuge_aux_slot", "label": "Refuge auxiliary rack", "sector_id": roles.refuge, "position_m": [9.0, 1.0, 0.0], "allowed": ["storage", "beacon"]},
		{"id": "anchorage:workshop_beacon_mount", "label": "Workshop signal mount", "sector_id": roles.workshop, "position_m": [12.0, 1.0, 0.0], "allowed": ["beacon"]},
		{"id": "anchorage:refuge_storage_mount", "label": "Refuge storage rack", "sector_id": roles.refuge, "position_m": [6.5, 1.0, 0.0], "allowed": ["storage"]},
		{"id": "anchorage:refuge_beacon_mount", "label": "Refuge signal mount", "sector_id": roles.refuge, "position_m": [12.5, 1.0, 0.0], "allowed": ["beacon"]}
	]
	var world: Dictionary = {
		"schema_version": 1, "generation_version": GENERATION_VERSION, "namespace": "anchorage", "seed": seed & 0x7fffffff,
		"world_id": "world:sepulchral:%d" % (seed & 0x7fffffff),
		"content_version": DEFINITION.CONTENT_VERSION, "label": "Sepulchral Anchorage — Maintenance District",
		"hierarchy": [
			{"id": "anchorage:system", "kind": "star_system", "parent_id": "", "label": "Uncharted primary"},
			{"id": "anchorage:region", "kind": "orbital_region", "parent_id": "anchorage:system", "label": "Distributed anchorage"},
			{"id": "anchorage:structure", "kind": "megastructure", "parent_id": "anchorage:region", "label": "Sepulchral Anchorage"},
			{"id": "anchorage:maintenance_district", "kind": "district", "parent_id": "anchorage:structure", "label": "Maintenance district"}
		],
		"roles": roles, "start_sector_id": roles.dock, "sectors": sectors, "traversal": traversal,
		"graph": {"schema_version": 1, "graph_id": "anchorage:habitat", "compartments": compartments, "connections": connections},
		"infrastructure": {"config_id": "anchorage:infrastructure-v1", "roles": roles.duplicate(true)},
		"traditions": DEFINITION.traditions(), "landmarks": landmarks,
		"resources": DEFINITION.resources(roles), "discoveries": DEFINITION.discoveries(roles),
		"inhabitants": DEFINITION.inhabitants(roles), "construction_slots": slots,
		"environment_packages": environments, "content_catalog": content_catalog()
	}
	return world

static func _next(state: Array) -> int:
	state[0] = (int(state[0]) * 1103515245 + 12345) & 0x7fffffff
	return int(state[0])

static func _environment(id: String, width: float, height: float, tradition: String, anchors: Array) -> Dictionary:
	return {
		"schema_version": 1, "environment_id": id, "projection": "side", "extent_m": [width, height],
		"layers": [
			{"id": id + ":rear", "depth_m": 4.0, "order": 0, "albedo": "res://content/orbitals/placeholders/" + tradition + "_rear.svg", "alpha_mode": "blend", "parallax": 0.6},
			{"id": id + ":foreground", "depth_m": -0.5, "order": 1, "albedo": "res://content/orbitals/placeholders/" + tradition + "_foreground.svg", "alpha_mode": "blend", "parallax": 1.05}
		],
		"colliders": [], "anchors": anchors.duplicate(true)
	}

static func _anchor(sector: Dictionary, label: String) -> Array:
	for anchor in sector.anchors:
		if str(anchor.id).ends_with(":" + label):
			return anchor.position_m.duplicate()
	return [1.0, 1.0, 0.0]

static func _add_route(a: Dictionary, b: Dictionary, name: String, connections: Array, traversal: Array, anchor_a: String = "exit", anchor_b: String = "entry") -> void:
	var connection_id: String = "anchorage:hatch:" + name
	connections.append({"id": connection_id, "a": a.id, "b": b.id, "area_m2": 0.7, "open_fraction": 0.0})
	traversal.append({
		"id": "anchorage:route:" + name, "a": a.id, "b": b.id, "connection_id": connection_id,
		"a_anchor_m": _anchor(a, anchor_a), "b_anchor_m": _anchor(b, anchor_b),
		"kind": "hatch", "blocked": false, "damaged": name == "scar_access",
		"requires_knowledge": "", "pressure_boundary": true
	})

static func content_catalog() -> Array:
	var result: Array = [{"content_id": "anchorage:definition-v1", "version": DEFINITION.CONTENT_VERSION, "path": "res://content/orbitals/anchorage_definition.gd", "kind": "world_definition"}]
	for tradition in ["ribbed", "ceramic", "patched"]:
		for layer in ["rear", "foreground"]:
			result.append({"content_id": "anchorage:art:" + tradition + ":" + layer, "version": 1, "path": "res://content/orbitals/placeholders/" + tradition + "_" + layer + ".svg", "kind": "layer_placeholder"})
	return result

static func validate(world: Variant, check_content: bool = true) -> Dictionary:
	if not world is Dictionary:
		return {"ok": false, "errors": ["world must be an object"]}
	var json_check: Dictionary = JSON_CONTRACT.validate(world)
	if not json_check.ok:
		return json_check
	var errors: Array = []
	for key in ["world_id", "schema_version", "generation_version", "hierarchy", "sectors", "traversal", "graph", "roles", "start_sector_id", "content_catalog", "environment_packages"]:
		if not world.has(key):
			errors.append("missing world field " + key)
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	if not JSON_CONTRACT.is_integer(world.schema_version) or not JSON_CONTRACT.is_integer(world.generation_version) or world.schema_version != 1 or world.generation_version != GENERATION_VERSION:
		errors.append("unsupported world/generator version")
	if not JSON_CONTRACT.is_integer(world.get("content_version", 1)) or int(world.get("content_version", 1)) < 1 or int(world.get("content_version", 1)) > DEFINITION.CONTENT_VERSION:
		errors.append("unsupported world content version")
	if not JSON_CONTRACT.is_integer(world.get("seed")) or float(world.get("seed", -1.0)) < 0.0 or float(world.get("seed", 2147483648.0)) > 2147483647.0:
		errors.append("invalid generation seed")
	if not world.world_id is String or str(world.world_id).is_empty():
		errors.append("invalid world ID")
	for key in ["hierarchy", "sectors", "traversal", "content_catalog", "environment_packages"]:
		if not world[key] is Array:
			errors.append("world " + key + " must be an array")
	if not world.graph is Dictionary or not world.roles is Dictionary:
		errors.append("invalid graph or roles")
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	var all_ids: Dictionary = {}
	var hierarchy_ids: Dictionary = {}
	for row in world.hierarchy:
		if not _row_id(row, "id", all_ids, errors, "hierarchy"):
			continue
		var parent: String = str(row.get("parent_id", ""))
		if not parent.is_empty() and not hierarchy_ids.has(parent):
			errors.append("hierarchy parent must precede child: " + parent)
		hierarchy_ids[row.id] = true
	var sector_ids: Dictionary = {}
	for row in world.sectors:
		if not _row_id(row, "id", all_ids, errors, "sector"):
			continue
		if row.id == "vacuum":
			errors.append("reserved vacuum identity")
		sector_ids[row.id] = row
		if not hierarchy_ids.has(row.get("district_id")):
			errors.append("unknown district")
		if not JSON_CONTRACT.vector(row.get("origin_m"), 3) or not JSON_CONTRACT.vector(row.get("extent_m"), 2):
			errors.append("invalid sector geometry")
		elif float(row.extent_m[0]) <= 0.0 or float(row.extent_m[1]) <= 0.0:
			errors.append("nonpositive sector extent")
		if not row.get("anchors") is Array:
			errors.append("sector anchors must be an array")
		else:
			var anchor_ids: Dictionary = {}
			for anchor in row.anchors:
				if not _row_id(anchor, "id", anchor_ids, errors, "anchor"):
					continue
				if not _within_sector(anchor.get("position_m"), row):
					errors.append("sector anchor outside authored extent")
	if not sector_ids.has(world.start_sector_id):
		errors.append("unavailable start sector")
	for role in world.roles:
		if not sector_ids.has(world.roles[role]):
			errors.append("role references unavailable sector: " + str(role))
	var graph: Dictionary = world.graph
	if graph.get("schema_version") != 1 or not graph.get("compartments") is Array or not graph.get("connections") is Array:
		errors.append("invalid habitat graph")
		return {"ok": false, "errors": errors}
	var compartments: Dictionary = {}
	for room in graph.compartments:
		if not room is Dictionary or not room.get("id") is String or compartments.has(room.get("id")):
			errors.append("invalid/duplicate compartment ID")
			continue
		compartments[room.id] = room
		if not sector_ids.has(room.id):
			errors.append("compartment has no sector")
		if not JSON_CONTRACT.is_number(room.get("volume_m3")) or float(room.get("volume_m3", 0.0)) <= 0.0 or not JSON_CONTRACT.is_number(room.get("temperature_k")) or float(room.get("temperature_k", 0.0)) <= 0.0:
			errors.append("invalid compartment volume or temperature")
		if not room.get("gas_mol") is Dictionary or room.gas_mol.is_empty():
			errors.append("invalid gas composition")
		else:
			for species in room.gas_mol:
				if not JSON_CONTRACT.is_number(room.gas_mol[species]) or float(room.gas_mol[species]) < 0.0:
					errors.append("negative/invalid gas amount")
	if compartments.size() != sector_ids.size():
		errors.append("sector/compartment coverage mismatch")
	var connections: Dictionary = {}
	for edge in graph.connections:
		if not _row_id(edge, "id", all_ids, errors, "connection"):
			continue
		connections[edge.id] = edge
		if not compartments.has(edge.get("a")) or (not compartments.has(edge.get("b")) and edge.get("b") != "vacuum") or edge.get("a") == edge.get("b"):
			errors.append("invalid connection endpoint")
		if not JSON_CONTRACT.is_number(edge.get("area_m2")) or float(edge.get("area_m2", -1.0)) < 0.0 or not JSON_CONTRACT.is_number(edge.get("open_fraction")) or float(edge.get("open_fraction", -1.0)) < 0.0 or float(edge.get("open_fraction", 2.0)) > 1.0:
			errors.append("invalid connection aperture")
	var adjacency: Dictionary = {}
	for id in sector_ids:
		adjacency[id] = []
	for route in world.traversal:
		if not _row_id(route, "id", all_ids, errors, "route"):
			continue
		if not sector_ids.has(route.get("a")) or not sector_ids.has(route.get("b")) or not connections.has(route.get("connection_id")):
			errors.append("invalid traversal endpoint")
			continue
		var connection: Dictionary = connections[route.connection_id]
		if not (connection.a == route.a and connection.b == route.b) and not (connection.b == route.a and connection.a == route.b):
			errors.append("traversal/pressure connection mismatch")
		if not _within_sector(route.get("a_anchor_m"), sector_ids[route.a]) or not _within_sector(route.get("b_anchor_m"), sector_ids[route.b]):
			errors.append("invalid traversal anchors")
		if typeof(route.get("blocked")) != TYPE_BOOL or typeof(route.get("damaged")) != TYPE_BOOL:
			errors.append("invalid traversal flags")
			continue
		if not bool(route.get("blocked", false)):
			adjacency[route.a].append(route.b)
			adjacency[route.b].append(route.a)
	if sector_ids.has(world.start_sector_id):
		var reached: Array = _reachable(str(world.start_sector_id), adjacency)
		if reached.size() != sector_ids.size():
			errors.append("unreachable sector without declared access route")
	for key in ["resources", "discoveries", "inhabitants", "construction_slots", "landmarks"]:
		if not world.get(key, []) is Array:
			errors.append("invalid " + key)
			continue
		for row in world.get(key, []):
			if not _row_id(row, "id", all_ids, errors, key):
				continue
			if not sector_ids.has(row.get("sector_id")):
				errors.append(key + " references unavailable sector")
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	var knowledge_ids: Dictionary = {}
	for discovery in world.get("discoveries", []):
		if discovery is Dictionary:
			if not discovery.get("knowledge_id") is String or str(discovery.get("knowledge_id", "")).is_empty() or not discovery.get("observation") is String or not discovery.get("unlocks") is Array:
				errors.append("invalid operational discovery")
			else:
				knowledge_ids[discovery.knowledge_id] = true
	for resource in world.get("resources", []):
		if not resource is Dictionary:
			continue
		if not resource.get("items") is Dictionary or resource.get("items", {}).is_empty():
			errors.append("resource cache has no inventory")
		else:
			for item in resource.items:
				if not item is String or str(item).is_empty() or not JSON_CONTRACT.is_integer(resource.items[item]) or float(resource.items[item]) < 0.0:
					errors.append("invalid resource quantity")
		if resource.has("requires_knowledge") and not knowledge_ids.has(resource.requires_knowledge):
			errors.append("resource knowledge gate cannot be learned")
	for inhabitant in world.get("inhabitants", []):
		if inhabitant is Dictionary and not inhabitant.get("kind") in ["survivor", "maintenance_robot", "security"]:
			errors.append("unknown inhabitant archetype")
	for slot in world.get("construction_slots", []):
		if not slot is Dictionary or not sector_ids.has(slot.get("sector_id")):
			continue
		if not _within_sector(slot.get("position_m"), sector_ids[slot.sector_id]) or not slot.get("allowed") is Array or slot.allowed.is_empty():
			errors.append("invalid construction slot")
	# New content protects the expedition's only shelter opportunity. Historical
	# saves retain their own authored permissions and occupied mounting identities.
	if int(world.get("content_version", 1)) >= 3:
		var reserved_shelter: bool = false
		var other_storage: bool = false
		var other_beacon: bool = false
		for slot in world.get("construction_slots", []):
			if not slot is Dictionary or slot.get("sector_id") != world.roles.get("refuge") or not slot.get("allowed") is Array:
				continue
			if slot.allowed == ["shelter"]:
				reserved_shelter = true
			else:
				other_storage = other_storage or "storage" in slot.allowed
				other_beacon = other_beacon or "beacon" in slot.allowed
		if not reserved_shelter or not other_storage or not other_beacon:
			errors.append("refuge requires a reserved shelter berth and separate equipment mounts")
	var environment_ids: Dictionary = {}
	for package in world.environment_packages:
		if not _row_id(package, "environment_id", all_ids, errors, "environment"):
			continue
		environment_ids[package.environment_id] = true
		if not package.get("layers") is Array or package.layers.is_empty():
			errors.append("environment has no layers")
			continue
		var layer_ids: Dictionary = {}
		for layer in package.layers:
			if not _row_id(layer, "id", layer_ids, errors, "layer"):
				continue
			if not _safe_content_path(str(layer.get("albedo", ""))):
				errors.append("unsafe layer path")
			elif check_content and not ResourceLoader.exists(str(layer.albedo)) and not FileAccess.file_exists(str(layer.albedo)):
				errors.append("unavailable layer: " + str(layer.albedo))
	for sector in world.sectors:
		if sector is Dictionary and not environment_ids.has(sector.get("environment_id")):
			errors.append("missing environment package")
	var catalog_ids: Dictionary = {}
	for row in world.content_catalog:
		if not _row_id(row, "content_id", catalog_ids, errors, "content"):
			continue
		if not _safe_content_path(str(row.get("path", ""))):
			errors.append("unsafe content path")
		elif check_content and not ResourceLoader.exists(str(row.path)) and not FileAccess.file_exists(str(row.path)):
			errors.append("unavailable content: " + str(row.path))
	return {"ok": errors.is_empty(), "errors": errors, "sectors": sector_ids.size(), "connections": connections.size(), "generator_version": GENERATION_VERSION}

static func _within_sector(position: Variant, sector: Dictionary) -> bool:
	if not JSON_CONTRACT.vector(position, 3) or not JSON_CONTRACT.vector(sector.get("extent_m"), 2):
		return false
	return float(position[0]) >= 0.0 and float(position[0]) <= float(sector.extent_m[0]) and float(position[1]) >= 0.0 and float(position[1]) <= float(sector.extent_m[1]) and abs(float(position[2])) < 0.000001

static func _row_id(row: Variant, key: String, ids: Dictionary, errors: Array, label: String) -> bool:
	if not row is Dictionary or not row.get(key) is String or str(row.get(key, "")).is_empty():
		errors.append("invalid " + label + " ID")
		return false
	if ids.has(row[key]):
		errors.append("duplicate identity: " + str(row[key]))
		return false
	ids[row[key]] = true
	return true

static func _safe_content_path(path: String) -> bool:
	if not path.begins_with("res://") or path.length() <= 6 or "\\" in path:
		return false
	var relative: String = path.substr(6)
	if ":" in relative:
		return false
	for component in relative.split("/"):
		if component in ["", ".", ".."]:
			return false
	return true

static func _reachable(start: String, adjacency: Dictionary) -> Array:
	var result: Array = [start]
	var cursor: int = 0
	while cursor < result.size():
		var id: String = str(result[cursor])
		cursor += 1
		for neighbor in adjacency.get(id, []):
			if not neighbor in result:
				result.append(neighbor)
	return result

static func sector(world: Dictionary, id: String) -> Dictionary:
	for row in world.get("sectors", []):
		if row.id == id:
			return row.duplicate(true)
	return {}

static func route_between(world: Dictionary, a: String, b: String) -> Dictionary:
	for route in world.get("traversal", []):
		if (route.a == a and route.b == b) or (route.a == b and route.b == a):
			return route.duplicate(true)
	return {}

static func generate_namespaced(seed: int, namespace_id: String) -> Dictionary:
	# An additive expansion API; the playable demo keeps its established IDs.
	if namespace_id.is_empty() or namespace_id.length() > 80 or not namespace_id.is_valid_identifier():
		return {"ok": false, "reason": "invalid_namespace"}
	var source: Dictionary = generate(seed)
	var result: Dictionary = _namespace_value(source, namespace_id)
	result["namespace"] = namespace_id
	result["world_id"] = "world:" + namespace_id + ":" + str(seed & 0x7fffffff)
	# Catalog identities identify shared content packages, not world instances.
	result["content_catalog"] = content_catalog()
	result.infrastructure.config_id = "anchorage:infrastructure-v1"
	return {"ok": true, "world": result}

static func _namespace_value(value: Variant, namespace_id: String) -> Variant:
	if value is String:
		if str(value).begins_with("anchorage:"):
			return namespace_id + ":" + str(value).substr(10)
		return value
	if value is Array:
		var result: Array = []
		for item in value:
			result.append(_namespace_value(item, namespace_id))
		return result
	if value is Dictionary:
		var result: Dictionary = {}
		for key in value:
			result[_namespace_value(key, namespace_id)] = _namespace_value(value[key], namespace_id)
		return result
	return value
