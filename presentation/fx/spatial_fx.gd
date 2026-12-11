extends Node3D
## ES-LAYERED-VISUAL-002: bounded, depth-tested presentation effects.
## Accepts immutable event/snapshot data; owns no physics or habitat authority.
## Event sources are fenced independently from snapshot sources.

const EFFECT = preload("res://presentation/fx/spatial_effect.gd")
const MAX_REGIONS: int = 32
const MAX_SOURCE_STREAMS: int = 1024
const KINDS: Array[String] = [
	"sparks", "arc", "steam", "smoke", "thruster", "plasma", "debris",
	"hologram", "distortion", "dust", "light_pulse"
]
const PROFILES: Dictionary = {
	"low": {
		"particle_scale": 0.35, "particle_budget": 1024, "transient_capacity": 12,
		"light_budget": 4, "fog_budget": 0, "debris_per_effect": 6,
		"arc_segments": 8, "distortion": false, "volumetric": false
	},
	"balanced": {
		"particle_scale": 0.65, "particle_budget": 3072, "transient_capacity": 24,
		"light_budget": 8, "fog_budget": 0, "debris_per_effect": 10,
		"arc_segments": 12, "distortion": false, "volumetric": false
	},
	"high": {
		"particle_scale": 1.0, "particle_budget": 6144, "transient_capacity": 32,
		"light_budget": 12, "fog_budget": 4, "debris_per_effect": 16,
		"arc_segments": 18, "distortion": true, "volumetric": true
	}
}
const EVENT_KIND: Dictionary = {
	"thruster.command": "thruster",
	"hull.breach": "steam",
	"electrical.failure": "arc",
	"machinery.activation": "light_pulse",
	"compartment.atmosphere": "smoke",
	"structure.failure": "debris"
}

signal event_receipt(receipt: Dictionary)
signal environment_changed(environment_id: String)

var quality: String = "high"
var environment_id: String = ""
var fx_enabled: bool = true
var accepted_events: int = 0
var rejected_events: int = 0
var dropped_transients: int = 0
var retired_effects: int = 0

var _regions: Dictionary = {}
var _region_descriptors: Array[Dictionary] = []
var _pool: Array = []
var _event_watermarks: Dictionary = {}
var _snapshot_watermarks: Dictionary = {}
var _kind_enabled: Dictionary = {}
var _rejection_reasons: Dictionary = {}

func _process(delta: float) -> void:
	advance_presentation(delta)

func advance_presentation(delta: float) -> void:
	# This function is public for reproducible lifecycle tests. It changes visuals only.
	if not is_finite(delta) or delta < 0.0:
		return
	for effect in _regions.values():
		effect.advance(delta)
	for effect in _pool:
		var was_active: bool = effect.active
		effect.advance(delta)
		if was_active and not effect.active:
			retired_effects += 1

func set_environment(manifest: Dictionary) -> Dictionary:
	var requested_id: String = str(manifest.get("environment_id", ""))
	if requested_id.is_empty():
		return {"accepted": false, "reason": "environment_id is required"}
	var entries: Variant = manifest.get("fx_regions", [])
	if not entries is Array:
		return {"accepted": false, "reason": "fx_regions must be an array"}
	if entries.size() > MAX_REGIONS:
		return {"accepted": false, "reason": "fx_regions exceeds capacity %d" % MAX_REGIONS}
	var validated: Array[Dictionary] = []
	var ids: Dictionary = {}
	for index: int in entries.size():
		if not entries[index] is Dictionary:
			return {"accepted": false, "reason": "fx_regions[%d] must be an object" % index}
		var data: Dictionary = entries[index].duplicate(true)
		var error: String = validate_region(data)
		if not error.is_empty():
			return {"accepted": false, "reason": "fx_regions[%d]: %s" % [index, error]}
		var id: String = str(data["id"])
		if ids.has(id):
			return {"accepted": false, "reason": "duplicate FX region id: " + id}
		ids[id] = true
		validated.append(data)
	validated.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))
	# Validation completes before any live resource is changed.
	clear_effects(true)
	environment_id = requested_id
	_region_descriptors = validated
	_rebuild_regions()
	environment_changed.emit(environment_id)
	return {"accepted": true, "environment_id": environment_id, "region_count": _regions.size()}

func set_quality(name_value: String) -> Dictionary:
	name_value = {"performance": "low", "full": "high"}.get(name_value, name_value)
	if not PROFILES.has(name_value):
		return {"accepted": false, "reason": "unknown quality profile: " + name_value}
	if name_value == quality:
		return {"accepted": true, "quality": quality}
	quality = name_value
	var profile: Dictionary = PROFILES[quality]
	var capacity: int = int(profile["transient_capacity"])
	# Shrinking the visual pool drops oldest tails, without touching authoritative events.
	while _pool.size() > capacity:
		var removed = _pool.pop_back()
		if removed.active:
			dropped_transients += 1
		_dispose(removed)
	for effect in _regions.values():
		_dispose(effect)
	_regions.clear()
	_rebuild_regions()
	for index: int in _pool.size():
		var effect = _pool[index]
		var active_before: bool = effect.active
		var previous_age: float = effect.age_s
		_configure_transient(effect, effect.descriptor, index)
		effect.age_s = previous_age
		if not active_before:
			effect.deactivate()
	_apply_visibility()
	return {"accepted": true, "quality": quality}

func set_enabled(value: bool) -> void:
	fx_enabled = value
	_apply_visibility()

func set_kind_enabled(kind_value: String, value: bool) -> Dictionary:
	if not kind_value in KINDS:
		return {"accepted": false, "reason": "unknown kind: " + kind_value}
	_kind_enabled[kind_value] = value
	_apply_visibility()
	return {"accepted": true, "kind": kind_value, "enabled": value}

func set_region_intensity(id: String, value: float) -> Dictionary:
	if not _regions.has(id):
		return {"accepted": false, "reason": "unknown FX region: " + id}
	if not is_finite(value) or value < 0.0 or value > 1.0:
		return {"accepted": false, "reason": "intensity must be finite in [0, 1]"}
	_regions[id].set_intensity(value)
	for data: Dictionary in _region_descriptors:
		if str(data["id"]) == id:
			data["intensity"] = value
	return {"accepted": true, "region_id": id, "intensity": value}

func apply_event(envelope: Dictionary) -> Dictionary:
	var validation: Dictionary = _validate_envelope(envelope, _event_watermarks)
	if not bool(validation.get("accepted", false)):
		return _reject(str(validation["reason"]), envelope)
	var type: String = str(envelope.get("event_type", ""))
	var payload: Dictionary = envelope.get("payload", {})
	var kind_value: String = str(payload.get("kind", "")) if type == "fx.trigger" else str(EVENT_KIND.get(type, ""))
	if not kind_value in KINDS:
		return _reject("unsupported event_type or FX kind", envelope)
	if payload.has("environment_id") and str(payload["environment_id"]) != environment_id:
		return _reject("event belongs to another environment", envelope)
	for field: String in ["intensity", "throttle", "power_fraction", "smoke_density"]:
		if payload.has(field) and (not _is_number(payload[field]) or not is_finite(float(payload[field]))):
			return _reject(field + " must be finite", envelope)
	var intensity_value: float = float(payload.get("intensity", 1.0))
	match type:
		"thruster.command":
			intensity_value = float(payload.get("throttle", intensity_value))
		"hull.breach":
			if payload.has("pressure_delta_pa"):
				var pressure: Variant = payload["pressure_delta_pa"]
				if not _is_number(pressure) or not is_finite(float(pressure)):
					return _reject("pressure_delta_pa must be finite", envelope)
				# Pure display mapping, not a fluid-flow model.
				intensity_value = clampf(sqrt(absf(float(pressure)) / 101325.0), 0.0, 1.0)
		"machinery.activation":
			intensity_value = float(payload.get("power_fraction", intensity_value))
		"compartment.atmosphere":
			intensity_value = float(payload.get("smoke_density", intensity_value))
	if not is_finite(intensity_value) or intensity_value < 0.0 or intensity_value > 1.0:
		return _reject("event intensity must be finite in [0, 1]", envelope)
	var region_id: String = str(payload.get("region_id", ""))
	if not region_id.is_empty():
		if not _regions.has(region_id):
			return _reject("unknown region_id", envelope)
		if str(_regions[region_id].kind) != kind_value:
			return _reject("event kind does not match region", envelope)
		set_region_intensity(region_id, intensity_value)
	else:
		if not payload.has("position_m"):
			return _reject("transient event requires position_m", envelope)
		var data: Dictionary = payload.duplicate(true)
		data["id"] = "%s:%d:%d" % [str(validation["source"]), int(envelope.get("generation", 0)), int(envelope["sequence"])]
		data["kind"] = kind_value
		data["intensity"] = intensity_value
		data["source_entity_id"] = str(envelope.get("entity_id", ""))
		var error: String = validate_region(data)
		if not error.is_empty():
			return _reject(error, envelope)
		var effect = _acquire_transient(data)
		if effect == null:
			return _reject("transient capacity exhausted", envelope)
		_apply_one_visibility(effect)
	_commit_watermark(envelope, _event_watermarks, str(validation["source"]))
	accepted_events += 1
	var receipt: Dictionary = {
		"accepted": true, "tick": int(envelope["tick"]), "sequence": int(envelope["sequence"]),
		"generation": int(envelope.get("generation", 0)), "source": str(validation["source"]),
		"event_type": type, "kind": kind_value, "region_id": region_id
	}
	event_receipt.emit(receipt.duplicate(true))
	return receipt

func update_snapshot(snapshot: Dictionary) -> Dictionary:
	if snapshot.has("environment_id") and str(snapshot["environment_id"]) != environment_id:
		return {"accepted": false, "reason": "snapshot belongs to another environment"}
	var validation: Dictionary = _validate_envelope(snapshot, _snapshot_watermarks, false)
	if not bool(validation.get("accepted", false)):
		return {"accepted": false, "reason": validation["reason"]}
	var pose_error: String = _validate_pose(snapshot)
	if not pose_error.is_empty():
		return {"accepted": false, "reason": pose_error}
	var source: String = str(validation["source"])
	var matched: int = 0
	for effect in _regions.values():
		if effect.source_entity_id == source:
			effect.update_pose(snapshot)
			matched += 1
	for effect in _pool:
		if effect.active and effect.source_entity_id == source:
			effect.update_pose(snapshot)
			matched += 1
	_commit_watermark(snapshot, _snapshot_watermarks, source)
	return {"accepted": true, "matched_effects": matched, "source": source}

func clear_effects(clear_regions: bool = true) -> void:
	for effect in _pool:
		_dispose(effect)
	_pool.clear()
	if clear_regions:
		for effect in _regions.values():
			_dispose(effect)
		_regions.clear()
		_region_descriptors.clear()
	# Watermarks survive sector unload: late packets cannot replay after streaming.

func reset_session() -> void:
	clear_effects(true)
	_event_watermarks.clear()
	_snapshot_watermarks.clear()
	environment_id = ""
	accepted_events = 0
	rejected_events = 0
	dropped_transients = 0
	retired_effects = 0
	_rejection_reasons.clear()

func get_statistics() -> Dictionary:
	var particles: int = 0
	var lights: int = 0
	var fogs: int = 0
	var debris: int = 0
	var active_transients: int = 0
	var nodes: int = 1
	for effect in _regions.values() + _pool:
		particles += effect.particle_capacity
		lights += effect.light_capacity
		fogs += effect.fog_capacity
		debris += effect.debris_capacity
		nodes += effect.get_child_count() + 1
	for effect in _pool:
		if effect.active:
			active_transients += 1
	return {
		"environment_id": environment_id, "quality": quality, "enabled": fx_enabled,
		"region_count": _regions.size(), "retained_pool_slots": _pool.size(),
		"active_transients": active_transients, "particle_capacity": particles,
		"particle_budget": int(PROFILES[quality]["particle_budget"]),
		"light_capacity": lights, "light_budget": int(PROFILES[quality]["light_budget"]),
		"fog_capacity": fogs, "debris_capacity": debris, "node_count": nodes,
		"accepted_events": accepted_events, "rejected_events": rejected_events,
		"dropped_transients": dropped_transients, "retired_effects": retired_effects,
		"tracked_event_sources": _event_watermarks.size(),
		"tracked_snapshot_sources": _snapshot_watermarks.size(),
		"rejection_reasons": _rejection_reasons.duplicate(),
		"simulation_authority": false
	}

func get_region_nodes() -> Dictionary:
	return _regions.duplicate()

func get_quality_profile() -> Dictionary:
	return PROFILES[quality].duplicate(true)

func _rebuild_regions() -> void:
	var profile: Dictionary = PROFILES[quality]
	var count: int = maxi(1, _region_descriptors.size())
	var particle_limit: int = floori(float(profile["particle_budget"]) / 2.0 / float(count))
	var light_limit: int = floori(float(profile["light_budget"]) / 2.0)
	var fog_limit: int = int(profile["fog_budget"])
	var used_lights: int = 0
	var used_fogs: int = 0
	for data: Dictionary in _region_descriptors:
		var effect = EFFECT.new()
		effect.name = "Region_" + str(data["id"]).validate_node_name()
		add_child(effect)
		effect.configure(data, profile, particle_limit, used_lights < light_limit, used_fogs < fog_limit, true)
		used_lights += effect.light_capacity
		used_fogs += effect.fog_capacity
		_regions[str(data["id"])] = effect
		_apply_one_visibility(effect)

func _acquire_transient(data: Dictionary) -> EFFECT:
	var capacity: int = int(PROFILES[quality]["transient_capacity"])
	# Prefer same-kind inactive slots to keep matching allocations warm.
	for index: int in _pool.size():
		var effect = _pool[index]
		if not effect.active and effect.kind == str(data["kind"]):
			_configure_transient(effect, data, index)
			return effect
	for index: int in _pool.size():
		var effect = _pool[index]
		if not effect.active:
			_configure_transient(effect, data, index)
			return effect
	if _pool.size() < capacity:
		var effect = EFFECT.new()
		effect.name = "Transient_%02d" % _pool.size()
		add_child(effect)
		_pool.append(effect)
		_configure_transient(effect, data, _pool.size() - 1)
		return effect
	# Retire oldest visual tail deterministically. The event itself remains accepted.
	var oldest_index: int = 0
	var oldest_age: float = -1.0
	for index: int in _pool.size():
		if float(_pool[index].age_s) > oldest_age:
			oldest_age = float(_pool[index].age_s)
			oldest_index = index
	dropped_transients += 1
	var oldest = _pool[oldest_index]
	_configure_transient(oldest, data, oldest_index)
	return oldest

func _configure_transient(effect: EFFECT, data: Dictionary, index: int) -> void:
	var profile: Dictionary = PROFILES[quality]
	var particle_limit: int = floori(float(profile["particle_budget"]) / 2.0 / float(profile["transient_capacity"]))
	var light_limit: int = int(profile["light_budget"]) - floori(float(profile["light_budget"]) / 2.0)
	effect.configure(data, profile, particle_limit, index < light_limit, false, false)

func _apply_visibility() -> void:
	for effect in _regions.values() + _pool:
		_apply_one_visibility(effect)

func _apply_one_visibility(effect: EFFECT) -> void:
	var enabled: bool = fx_enabled and bool(_kind_enabled.get(effect.kind, true))
	enabled = enabled and bool(effect.descriptor.get("enabled", true))
	effect.set_render_enabled(enabled)

func _dispose(effect: EFFECT) -> void:
	effect.deactivate()
	if effect.get_parent() == self:
		remove_child(effect)
	effect.free()

func _reject(reason: String, envelope: Dictionary) -> Dictionary:
	rejected_events += 1
	_rejection_reasons[reason] = int(_rejection_reasons.get(reason, 0)) + 1
	var receipt: Dictionary = {
		"accepted": false, "reason": reason,
		"tick": envelope.get("tick", -1), "sequence": envelope.get("sequence", -1)
	}
	event_receipt.emit(receipt.duplicate(true))
	return receipt

static func validate_region(data: Dictionary) -> String:
	var id: String = str(data.get("id", ""))
	if id.is_empty() or id.length() > 256:
		return "id must contain 1..256 characters"
	if not str(data.get("kind", "")) in KINDS:
		return "unsupported kind"
	if not _valid_vector(data.get("position_m", []), 1000000.0):
		return "position_m must contain three finite metre coordinates"
	if data.has("direction_xyz"):
		if not _valid_vector(data["direction_xyz"], 1000.0):
			return "direction_xyz must contain three finite components"
		var direction: Vector3 = EFFECT._vector(data["direction_xyz"])
		if direction.length_squared() < 0.000001:
			return "direction_xyz cannot be zero"
	if data.has("extent_m"):
		if not _valid_vector(data["extent_m"], 128.0):
			return "extent_m must contain three finite dimensions <=128m"
		for value: Variant in data["extent_m"]:
			if float(value) <= 0.0:
				return "extent_m dimensions must be positive"
	for field: String in ["intensity", "duration_s", "light_energy", "light_range_m"]:
		if data.has(field) and (not _is_number(data[field]) or not is_finite(float(data[field]))):
			return field + " must be finite"
	if data.has("intensity") and (float(data["intensity"]) < 0.0 or float(data["intensity"]) > 1.0):
		return "intensity must be in [0, 1]"
	if data.has("duration_s") and (float(data["duration_s"]) < 0.08 or float(data["duration_s"]) > 30.0):
		return "duration_s must be in [0.08, 30]"
	for field: String in ["enabled", "shadow"]:
		if data.has(field) and not data[field] is bool:
			return field + " must be boolean"
	if data.has("source_entity_id") and not data["source_entity_id"] is String:
		return "source_entity_id must be a string"
	if data.has("motion_mode") and not str(data["motion_mode"]) in ["decorative", "snapshot"]:
		return "motion_mode must be decorative or snapshot"
	if str(data.get("motion_mode", "decorative")) == "snapshot":
		if str(data.get("kind", "")) != "debris" or str(data.get("source_entity_id", "")).is_empty():
			return "snapshot debris requires a source_entity_id"
	if data.has("debris_size_m"):
		if not _valid_vector(data["debris_size_m"], 16.0):
			return "debris_size_m must contain three finite sizes <=16m"
		for value: Variant in data["debris_size_m"]:
			if float(value) <= 0.0:
				return "debris_size_m dimensions must be positive"
	if data.has("count"):
		if not _is_number(data["count"]) or not is_finite(float(data["count"])):
			return "count must be an integer in [1, 64]"
		var amount: float = float(data["count"])
		if amount < 1.0 or amount > 64.0 or floor(amount) != amount:
			return "count must be an integer in [1, 64]"
	if data.has("light_energy") and (float(data["light_energy"]) < 0.0 or float(data["light_energy"]) > 16.0):
		return "light_energy must be in [0, 16]"
	if data.has("light_range_m") and (float(data["light_range_m"]) < 0.25 or float(data["light_range_m"]) > 12.0):
		return "light_range_m must be in [0.25, 12]"
	if data.has("colour"):
		if not _valid_vector(data["colour"], 16.0):
			return "colour must contain three finite linear intensity values"
		for value: Variant in data["colour"]:
			if float(value) < 0.0:
				return "colour cannot be negative"
	return ""

static func _validate_envelope(data: Dictionary, watermarks: Dictionary, event: bool = true) -> Dictionary:
	if data.get("schema_version", -1) != 1:
		return {"accepted": false, "reason": "unsupported event schema_version"}
	for field: String in ["tick", "sequence", "generation"]:
		if field == "generation" and data.has("graph_id") and not data.has("entity_id") and not data.has("generation"):
			continue
		if not data.has(field) or not _is_number(data[field]):
			return {"accepted": false, "reason": field + " must be a nonnegative integer"}
		var value: float = float(data[field])
		if not is_finite(value) or value < 0.0 or value != floor(value) or value > 9007199254740991.0:
			return {"accepted": false, "reason": field + " must be a nonnegative integer"}
	if data.has("entity_id") and data.has("graph_id"):
		return {"accepted": false, "reason": "specify entity_id or graph_id, not both"}
	var raw_source: Variant = data.get("entity_id", data.get("graph_id", ""))
	if not raw_source is String:
		return {"accepted": false, "reason": "source identity must be a string"}
	var source: String = str(raw_source)
	if source.is_empty() or source.length() > 256:
		return {"accepted": false, "reason": "entity_id or graph_id is required"}
	if event and (not data.get("payload", {}) is Dictionary or not data.has("event_type")):
		return {"accepted": false, "reason": "event_type and object payload are required"}
	if watermarks.has(source):
		var previous: Dictionary = watermarks[source]
		var generation: int = int(data.get("generation", 0))
		if generation < int(previous["generation"]):
			return {"accepted": false, "reason": "stale generation"}
		if generation == int(previous["generation"]):
			if int(data["sequence"]) <= int(previous["sequence"]):
				return {"accepted": false, "reason": "duplicate or out-of-order sequence"}
			if int(data["tick"]) < int(previous["tick"]):
				return {"accepted": false, "reason": "stale tick"}
	elif watermarks.size() >= MAX_SOURCE_STREAMS:
		return {"accepted": false, "reason": "source tracking capacity reached; reset session explicitly"}
	return {"accepted": true, "source": source}

static func _commit_watermark(data: Dictionary, watermarks: Dictionary, source: String) -> void:
	watermarks[source] = {
		"generation": int(data.get("generation", 0)), "tick": int(data["tick"]), "sequence": int(data["sequence"])
	}

static func _validate_pose(data: Dictionary) -> String:
	var pose: Variant = data.get("pose_m", {})
	if not pose is Dictionary:
		return "pose_m must be an object"
	if data.has("position_m") and not _valid_vector(data["position_m"], 1000000.0):
		return "position_m must contain finite metre coordinates"
	if pose.has("position_xyz") and not _valid_vector(pose["position_xyz"], 1000000.0):
		return "pose_m.position_xyz must contain finite metre coordinates"
	var q: Variant = pose.get("quaternion_xyzw", data.get("quaternion_xyzw", []))
	if not q is Array:
		return "quaternion_xyzw must be an array"
	if not q.is_empty():
		if q.size() != 4:
			return "quaternion_xyzw must contain four finite numbers"
		var length_squared: float = 0.0
		for value: Variant in q:
			if not _is_number(value) or not is_finite(float(value)):
				return "quaternion_xyzw must contain four finite numbers"
			length_squared += float(value) * float(value)
		if absf(length_squared - 1.0) > 0.01:
			return "quaternion_xyzw must be normalized"
	return ""

static func _valid_vector(value: Variant, bound: float) -> bool:
	if not value is Array or value.size() != 3:
		return false
	for component: Variant in value:
		if not _is_number(component) or not is_finite(float(component)) or absf(float(component)) > bound:
			return false
	return true

static func _is_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT]
