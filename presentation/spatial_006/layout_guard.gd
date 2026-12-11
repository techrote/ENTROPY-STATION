@tool
extends RefCounted
## Additive ES-006 authoring contract. Pixel anchors are authored, never inferred depth.
const MAX_RECORDS := 512
const ANCHOR_KINDS := ["entry", "exit", "interaction", "tether", "docking", "light", "fx", "inspection", "route_link"]
const VOLUME_KINDS := ["atmosphere", "pressure_boundary", "climb", "magnetic", "occlusion", "clearance", "fx"]

static func read(source: Variant) -> Dictionary:
	var layout: Variant = source
	if source is String:
		if not safe_path(source) or not FileAccess.file_exists(source):
			return {"ok": false, "errors": ["Layout must be an existing project-relative JSON file."], "warnings": []}
		var file := FileAccess.open(source, FileAccess.READ)
		if file == null or file.get_length() > 2 * 1024 * 1024:
			return {"ok": false, "errors": ["Unreadable or oversized spatial layout."], "warnings": []}
		var parser := JSON.new()
		if parser.parse(file.get_as_text()) != OK:
			return {"ok": false, "errors": ["Invalid spatial JSON: " + parser.get_error_message()], "warnings": []}
		layout = parser.data
	if not layout is Dictionary:
		return {"ok": false, "errors": ["Spatial layout must be an object."], "warnings": []}
	return inspect(layout)

static func inspect(layout: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	if layout.get("schema_version") != 1:
		errors.append("schema_version must be 1.")
	if not _id(layout.get("environment_id")):
		errors.append("environment_id must be a stable nonempty string.")
	if not safe_path(layout.get("environment_manifest", "")):
		errors.append("environment_manifest must remain within res://.")
	if not _vector(layout.get("image_size_px"), 2) or _minimum(layout.get("image_size_px", [])) < 1:
		errors.append("image_size_px must contain two positive dimensions.")
	if not _vector(layout.get("extent_m"), 2) or _minimum(layout.get("extent_m", [])) <= 0:
		errors.append("extent_m must contain two positive camera-plane extents.")
	if not layout.get("calibration", {}) is Dictionary or str(layout.get("calibration", {}).get("truth", "")) not in ["authored_geometry", "estimated_art_plane"]:
		errors.append("calibration.truth must explicitly distinguish authored geometry from estimated_art_plane.")
	elif layout.calibration.truth == "estimated_art_plane":
		warnings.append("Image-plane geometry and scale are manually estimated; this is not recovered metric scene geometry.")
	var actor: Variant = layout.get("actor", {})
	if not actor is Dictionary:
		errors.append("actor must be an object.")
	else:
		for key in ["height_m", "radius_m", "crouch_height_m", "speed_m_s"]:
			if not _number(actor.get(key)) or float(actor[key]) <= 0:
				errors.append("actor.%s must be finite and positive." % key)
		if not _vector(actor.get("spawn_px"), 2):
			errors.append("actor.spawn_px must be a source-pixel point.")
		if _number(actor.get("height_m")) and _number(actor.get("crouch_height_m")) and float(actor.crouch_height_m) > float(actor.height_m):
			errors.append("Crouch height cannot exceed standing height.")
		if _number(actor.get("radius_m")) and _number(actor.get("crouch_height_m")) and float(actor.radius_m) * 2.0 >= float(actor.crouch_height_m):
			errors.append("Crouch capsule must be taller than its diameter.")
	if _vector(layout.get("image_size_px"), 2):
		for component in layout.image_size_px:
			if float(component) > 8192 or float(component) != floorf(float(component)):
				errors.append("Image dimensions must be integral and at most 8192 pixels.")
	var lists := ["surfaces", "obstacles", "ladders", "anchors", "volumes", "navigation", "connections", "lanes", "fx_regions"]
	for key in lists:
		if not layout.get(key, []) is Array or layout.get(key, []).size() > MAX_RECORDS:
			errors.append("%s must be a bounded array." % key)
	if not errors.is_empty():
		return {"ok": false, "errors": errors, "warnings": warnings}
	var lane_ids: Dictionary = {}
	for lane in layout.get("lanes", []):
		if not lane is Dictionary or not _id(lane.get("id")) or not _number(lane.get("z_m")):
			errors.append("Traversal lane needs a stable id and finite z_m.")
		elif lane_ids.has(lane.id):
			errors.append("Duplicate traversal lane id.")
		else:
			lane_ids[lane.id] = lane.z_m
	var segment_count := 0
	var ids: Dictionary = {}
	for key in ["surfaces", "obstacles", "ladders", "anchors", "volumes"]:
		for item in layout.get(key, []):
			if not item is Dictionary or not _id(item.get("id")):
				errors.append("Every %s record needs a stable id." % key)
				continue
			if ids.has(item.id):
				errors.append("Duplicate spatial id: %s." % item.id)
			ids[item.id] = key
			if key in ["surfaces", "obstacles"]:
				if not _points(item.get("points_px"), 2):
					errors.append("%s needs two or more finite points_px." % item.id)
				else:
					segment_count += item.points_px.size() - 1
					for index in range(1, item.points_px.size()):
						if _v2(item.points_px[index]).distance_to(_v2(item.points_px[index - 1])) < 0.001:
							errors.append("%s has a zero-length segment." % item.id)
				if not _number(item.get("thickness_m", 0.08)) or float(item.get("thickness_m", 0.08)) <= 0:
					errors.append("%s thickness must be positive." % item.id)
			elif key == "ladders":
				if not _vector(item.get("bottom_px"), 2) or not _vector(item.get("top_px"), 2):
					errors.append("%s ladder needs finite top/bottom pixels." % item.id)
			elif key == "anchors":
				if item.get("kind") not in ANCHOR_KINDS or not _vector(item.get("position_px"), 2):
					errors.append("%s anchor kind or position invalid." % item.id)
				if not _number(item.get("reach_m", 1.2)) or float(item.get("reach_m", 1.2)) < 0:
					errors.append("%s reach_m must be finite and nonnegative." % item.id)
				if item.has("source_lane") and not lane_ids.has(item.source_lane):
					errors.append("%s references an unknown source lane." % item.id)
				if item.get("kind") == "route_link" and (not lane_ids.has(item.get("target_lane", "")) or not _vector(item.get("target_foot_px"), 2)):
					errors.append("%s route link needs an existing target lane and finite foot point." % item.id)
				if item.has("required_machine_id") and not _id(item.required_machine_id):
					errors.append("%s passage requires a nonempty machine identity." % item.id)
				if item.get("kind") == "interaction" and (not _id(item.get("machinery_id")) or not _id(item.get("command"))):
					errors.append("%s interaction requires machinery_id and command." % item.id)
			elif key == "volumes":
				if item.get("kind") not in VOLUME_KINDS or not _vector(item.get("rect_px"), 4):
					errors.append("%s volume kind or rect_px invalid." % item.id)
			for field in ["z_m", "clearance_m", "radius_m", "energy", "range_m", "depth_m"]:
				if item.has(field) and not _number(item[field]):
					errors.append("%s.%s must be finite." % [item.id, field])
	if layout.get("fx_regions", []).size() > 32:
		errors.append("At most 32 spatial FX regions are permitted.")
	for region in layout.get("fx_regions", []):
		if not region is Dictionary or not _id(region.get("id")):
			errors.append("FX region needs a stable id.")
			continue
		if ids.has(region.id): errors.append("Duplicate spatial id: %s." % region.id)
		ids[region.id] = "fx_regions"
		if region.get("kind") not in ["sparks","arc","steam","smoke","thruster","plasma","debris","hologram","distortion","dust","light_pulse"]:
			errors.append("%s has an unsupported FX kind." % region.id)
		if not _vector(region.get("position_px"),2) or not _number(region.get("z_m")) or not _vector(region.get("extent_m"),3) or _minimum(region.get("extent_m",[])) <= 0:
			errors.append("%s needs finite pixel registration, depth and positive extent." % region.id)
		if not _number(region.get("intensity")) or float(region.get("intensity",-1)) < 0 or float(region.get("intensity",2)) > 1:
			errors.append("%s FX intensity must be in [0,1]." % region.id)
		if not _id(region.get("source_entity_id")):
			errors.append("%s needs an explicit fixture or external source identity." % region.id)
	if segment_count > 2048:
		errors.append("Spatial layout exceeds the 2048-segment proxy budget.")
	for edge in layout.get("navigation", []):
		if not edge is Dictionary or not ids.has(edge.get("from", "")) or not ids.has(edge.get("to", "")):
			errors.append("Navigation edge references an unknown endpoint.")
		elif edge.get("mode") not in ["walk", "climb", "crouch", "door", "magnetic", "tether"]:
			errors.append("Navigation edge has an unsupported traversal mode.")
	for connection in layout.get("connections", []):
		if not connection is Dictionary or not ids.has(connection.get("anchor_id", "")) or not _id(connection.get("target_environment_id")) or not _id(connection.get("target_anchor_id")):
			errors.append("Connection needs an existing local anchor and explicit target environment/anchor IDs.")
		elif connection.has("required_machine_id") and not _id(connection.required_machine_id):
			errors.append("Connection requires a nonempty machine identity.")
	var camera: Variant = layout.get("camera", {})
	if not camera is Dictionary or not _vector(camera.get("pan_limit_px", [0, 0]), 2) or not _number(camera.get("overscan_fraction", 0.04)) or float(camera.get("overscan_fraction", 0.04)) < 0.0:
		errors.append("Camera policy needs finite nonnegative overscan and pixel pan limits.")
	elif float(camera.get("overscan_fraction", 0.04)) > 0.5 or _minimum(camera.get("pan_limit_px", [0, 0])) < 0:
		errors.append("Camera overscan must be <=0.5 and pan limits nonnegative.")
	if not _finite_tree(layout):
		errors.append("Layout contains a nonfinite number.")
	return {"ok": errors.is_empty(), "errors": errors, "warnings": warnings, "layout": layout.duplicate(true) if errors.is_empty() else {}}

static func pixel_to_art(layout: Dictionary, point_px: Vector2, z_m: float = 0.04) -> Vector3:
	var size := _v2(layout.image_size_px)
	var extent := _v2(layout.extent_m)
	return Vector3((point_px.x / size.x - 0.5) * extent.x, (0.5 - point_px.y / size.y) * extent.y, z_m)

static func art_to_pixel(layout: Dictionary, point: Vector3) -> Vector2:
	var size := _v2(layout.image_size_px)
	var extent := _v2(layout.extent_m)
	return Vector2((point.x / extent.x + 0.5) * size.x, (0.5 - point.y / extent.y) * size.y)

static func camera_policy(layout: Dictionary, aspect: float) -> Dictionary:
	if not is_finite(aspect) or aspect <= 0:
		return {"ok": false, "errors": ["Viewport aspect must be finite and positive."]}
	var extent := _v2(layout.extent_m)
	var pixels := _v2(layout.image_size_px)
	var settings: Dictionary = layout.get("camera", {})
	var overscan := maxf(0.0, float(settings.get("overscan_fraction", 0.04)))
	var zoom := maxf(1.0, aspect / (extent.x / extent.y)) * (1.0 + overscan)
	var visible := Vector2(extent.y * aspect, extent.y) / zoom
	var available := (extent - visible) * 0.5
	var limit_px := _v2(settings.get("pan_limit_px", [0, 0]))
	var limits := Vector2(minf(maxf(available.x, 0.0), absf(limit_px.x) * extent.x / pixels.x), minf(maxf(available.y, 0.0), absf(limit_px.y) * extent.y / pixels.y))
	if bool(settings.get("follow_uses_full_inset", false)):
		var guard_px := maxf(1.0, float(settings.get("edge_guard_px", 8.0)))
		var guard_m := Vector2(guard_px, guard_px) * extent / pixels
		limits = Vector2(maxf(0.0, available.x - guard_m.x), maxf(0.0, available.y - guard_m.y))
	return {"ok": true, "zoom": zoom, "pan_limits_m": limits, "visible_extent_m": visible, "safe_inset_m": available - limits}

static func safe_path(value: Variant) -> bool:
	return value is String and value.begins_with("res://") and value.ends_with(".json") and not ".." in value and not "\\" in value and not "%" in value and not "\n" in value and not "\r" in value and value.length() < 1024

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

static func _vector(value: Variant, length: int) -> bool:
	if not value is Array or value.size() != length:
		return false
	for component in value:
		if not _number(component):
			return false
	return true

static func _points(value: Variant, minimum: int) -> bool:
	if not value is Array or value.size() < minimum or value.size() > MAX_RECORDS:
		return false
	for point in value:
		if not _vector(point, 2):
			return false
	return true

static func _id(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty() and value.length() < 160

static func _minimum(values: Array) -> float:
	var minimum := INF
	for value in values:
		minimum = minf(minimum, float(value))
	return minimum

static func _v2(value: Array) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))

static func _finite_tree(value: Variant) -> bool:
	if value is float:
		return is_finite(value)
	if value is Dictionary:
		for key in value:
			if not _finite_tree(value[key]):
				return false
	elif value is Array:
		for item in value:
			if not _finite_tree(item):
				return false
	return true
