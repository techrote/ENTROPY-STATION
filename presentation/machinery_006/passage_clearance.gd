extends RefCounted
## Authored route cross-section clearance, not pixel collision or a physical solver.
## Offline source witnesses are bound to the carrier, supporting floor and capsule.

const NATIVE_SAFE_MARGIN_M: float = 0.005
const Gate = preload("res://presentation/machinery_006/machinery_state_gate.gd")
const ROOT_KEYS := ["schema_version", "model", "component_id", "rest_boundary_px", "open_boundary_px", "capsule_limit_px", "margin_px", "source_witness_px", "source_alpha_threshold", "source_albedo_sha256", "binding", "measurement"]
const BINDING_KEYS := ["albedo", "translation_m", "offset_m", "dimensions_px", "extent_m", "depth_m", "parallax", "spatial_sidecar", "gate_id", "gate_points_px", "standing_capsule", "support_surface"]
const CAPSULE_KEYS := ["height_m", "crouch_height_m", "radius_m", "z_m", "native_safe_margin_m", "reference_foot_px"]

static func validate_definition(definition: Dictionary) -> Dictionary:
	var fixture_value: Variant = definition.get("fixture", {})
	if not fixture_value is Dictionary: return _fail("Fixture configuration must be an object.")
	var fixture: Dictionary = fixture_value
	var kind: String = str(fixture.get("kind", "generic"))
	var fallback: float = 0.999 if kind == "membrane" else 0.85
	if not fixture.has("passage_clearance"):
		return {"ok": true, "geometry": {}, "fraction": fallback, "scope": "unbound_generic_fixture_default"}
	var g: Variant = fixture.passage_clearance
	if not g is Dictionary or not _keys(g, ROOT_KEYS): return _fail("Incomplete or unknown passage-clearance schema fields.")
	if kind not in ["curtain", "divider", "membrane"] or not Gate.counter(g.schema_version) or g.schema_version != 1:
		return _fail("Passage clearance requires schema1 and a supported translated gate.")
	if g.model not in ["horizontal_boundary", "overhead_boundary"]: return _fail("Unknown authored clearance model.")
	if not g.component_id is String or not Gate.valid_id(g.component_id): return _fail("Invalid clearance component identity.")
	if not g.measurement is String or g.measurement.is_empty() or g.measurement.length() > 4096: return _fail("Clearance requires bounded measurement provenance.")
	for key: String in ["rest_boundary_px", "open_boundary_px", "capsule_limit_px", "margin_px"]:
		if not Gate.number(g[key]) or absf(float(g[key])) > 20000.0: return _fail("Nonfinite or excessive clearance geometry.")
	if float(g.margin_px) < 0.0 or float(g.margin_px) > 4.0: return _fail("Clearance margin must be explicitly bounded to0..4 source pixels.")
	if not _vector(g.source_witness_px, 2): return _fail("Clearance witness needs finite source coordinates.")
	if not Gate.counter(g.source_alpha_threshold) or int(g.source_alpha_threshold) < 1 or int(g.source_alpha_threshold) > 254:
		return _fail("Offline source-support threshold must be1..254.")
	if not g.source_albedo_sha256 is String or g.source_albedo_sha256.length() != 64: return _fail("Source-art SHA256 is required for offline requalification.")
	for character: String in g.source_albedo_sha256:
		if character not in "0123456789abcdef": return _fail("Source-art SHA256 must be lowercase hexadecimal.")
	var b: Variant = g.binding
	if not b is Dictionary or not _keys(b, BINDING_KEYS): return _fail("Incomplete or unknown clearance binding fields.")
	if not definition.get("components", null) is Array: return _fail("Clearance requires component definitions.")
	var component: Dictionary = {}
	for item: Variant in definition.components:
		if item is Dictionary and item.get("id", "") == g.component_id: component = item
	if component.is_empty() or component.get("motion", "") != "translation" or component.get("field", "") != "position_fraction" or component.has("parent_component"):
		return _fail("Clearance requires its exact unparented position-fraction translation carrier.")
	for key: String in ["albedo", "translation_m", "dimensions_px", "extent_m", "depth_m", "parallax"]:
		if b[key] != component.get(key, null): return _fail("Registered carrier changed; recompute clearance: " + key)
	if b.offset_m != component.get("offset_m", [0.0, 0.0]): return _fail("Carrier offset changed; recompute clearance.")
	if not _vector(b.translation_m, 3) or not _vector(b.offset_m, 2) or not _vector(b.dimensions_px, 2) or not _vector(b.extent_m, 2):
		return _fail("Invalid registered frame or translation vectors.")
	if not Gate.number(b.depth_m) or not Gate.number(b.parallax) or float(b.depth_m) != 0.0 or float(b.parallax) != 1.0:
		return _fail("This clearance model requires the registered primary art plane.")
	for dimension_axis in 2:
		if float(b.dimensions_px[dimension_axis]) <= 0.0 or float(b.extent_m[dimension_axis]) <= 0.0: return _fail("Clearance frame dimensions must be positive.")
	if not b.spatial_sidecar is String or not b.spatial_sidecar.begins_with("res://content/spatial_006/") or not b.spatial_sidecar.ends_with(".json") or b.spatial_sidecar.contains(".."):
		return _fail("Clearance needs its safe authored spatial sidecar.")
	var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string(b.spatial_sidecar))
	if not layout is Dictionary or not layout.get("actor", null) is Dictionary: return _fail("Clearance spatial binding is unavailable.")
	if layout.get("image_size_px", null) != b.dimensions_px or layout.get("extent_m", null) != b.extent_m:
		return _fail("Spatial art scale changed; recompute clearance.")
	var capsule: Variant = b.standing_capsule
	if not capsule is Dictionary or not _keys(capsule, CAPSULE_KEYS): return _fail("Incomplete standing/crouched capsule binding.")
	for key: String in ["height_m", "crouch_height_m", "radius_m", "z_m"]:
		if not Gate.number(capsule[key]) or not _same(capsule[key], layout.actor.get(key, null)):
			return _fail("Actor geometry changed; recompute clearance: " + key)
	if not _same(capsule.native_safe_margin_m, NATIVE_SAFE_MARGIN_M) or not _vector(capsule.reference_foot_px, 2):
		return _fail("Native contact margin or measured foot reference is stale.")
	if float(capsule.crouch_height_m) <= 0.0 or float(capsule.height_m) < float(capsule.crouch_height_m) or float(capsule.radius_m) <= 0.0:
		return _fail("Capsule dimensions are invalid.")
	var obstacle: Dictionary = {}
	for item: Variant in layout.get("obstacles", []):
		if item is Dictionary and item.get("id", "") == b.gate_id: obstacle = item
	if obstacle.is_empty() or obstacle.get("points_px", null) != b.gate_points_px or obstacle.get("machinery_id", "") != definition.get("id", ""):
		return _fail("Passage proxy changed; recompute clearance.")
	if not b.gate_points_px is Array or b.gate_points_px.size() < 2 or not _vector(b.gate_points_px[0], 2):
		return _fail("Passage proxy coordinates are invalid.")
	var support: Dictionary = {}
	if not b.support_surface is Dictionary: return _fail("Clearance supporting surface is required.")
	for item: Variant in layout.get("surfaces", []):
		if item is Dictionary and item.get("id", "") == b.support_surface.get("id", ""): support = item
	if support.is_empty() or support != b.support_surface: return _fail("Supporting floor changed; recompute clearance.")
	var axis_index: int = 0 if g.model == "horizontal_boundary" else 1
	var scale: float = float(b.dimensions_px[axis_index]) / float(b.extent_m[axis_index])
	var coordinate_sign: float = 1.0 if axis_index == 0 else -1.0
	var delta: float = coordinate_sign * float(b.translation_m[axis_index]) * scale
	if absf(delta) < 0.00001 or not _same(float(g.open_boundary_px) - float(g.rest_boundary_px), delta):
		return _fail("Boundary travel disagrees with the registered carrier.")
	if not _same(g.rest_boundary_px, float(g.source_witness_px[axis_index]) + coordinate_sign * float(b.offset_m[axis_index]) * scale):
		return _fail("Boundary rest position disagrees with the registered source witness.")
	if axis_index == 0:
		var gate_x: float = float(b.gate_points_px[0][0])
		var horizontal_limit: float = gate_x + signf(delta) * (float(capsule.radius_m) * scale + float(g.margin_px))
		if not _same(g.capsule_limit_px, horizontal_limit): return _fail("Horizontal clearance limit disagrees with the actual capsule radius.")
	else:
		if delta >= 0.0: return _fail("Overhead clearance requires upward registered retraction.")
		var overhead_limit: float = float(capsule.reference_foot_px[1]) - float(capsule.height_m) * scale - float(g.margin_px)
		if not _same(g.capsule_limit_px, overhead_limit): return _fail("Overhead clearance limit disagrees with measured capsule headroom.")
	var fraction: float = threshold_for_height(g, float(capsule.height_m))
	var crouched: float = threshold_for_height(g, float(capsule.crouch_height_m))
	if not is_finite(fraction) or fraction <= 0.0 or fraction >= 1.0 or not is_finite(crouched) or crouched < 0.0 or crouched >= 1.0:
		return _fail("Registered motion does not contain the claimed clearance crossover.")
	return {"ok": true, "geometry": g.duplicate(true), "fraction": fraction, "crouched_fraction": crouched, "scope": "authored_route_capsule_clearance"}

static func threshold_for_height(clearance_geometry: Dictionary, height_m: float) -> float:
	if clearance_geometry.is_empty() or not is_finite(height_m): return NAN
	var b: Dictionary = clearance_geometry.get("binding", {})
	var capsule: Dictionary = b.get("standing_capsule", {})
	if capsule.is_empty() or height_m < float(capsule.crouch_height_m) - 0.000001 or height_m > float(capsule.height_m) + 0.000001: return NAN
	var limit: float = float(clearance_geometry.capsule_limit_px)
	if clearance_geometry.model == "overhead_boundary":
		limit += (float(capsule.height_m) - height_m) * float(b.dimensions_px[1]) / float(b.extent_m[1])
	return (limit - float(clearance_geometry.rest_boundary_px)) / (float(clearance_geometry.open_boundary_px) - float(clearance_geometry.rest_boundary_px))

static func _vector(value: Variant, count: int) -> bool:
	if not value is Array or value.size() != count: return false
	for item: Variant in value:
		if not Gate.number(item) or absf(float(item)) > 20000.0: return false
	return true

static func _same(a: Variant, b: Variant) -> bool:
	return Gate.number(a) and Gate.number(b) and absf(float(a) - float(b)) <= 0.00001

static func _keys(value: Dictionary, expected: Array) -> bool:
	if value.size() != expected.size(): return false
	for key: String in expected:
		if not value.has(key): return false
	return true

static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
