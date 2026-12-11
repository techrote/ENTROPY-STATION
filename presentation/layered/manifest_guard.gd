extends RefCounted
## Lightweight runtime guard. Full pack/provenance validation lives in the authoring addon.
## No texture loads and no scene instantiation occur during validation.

const MAX_LAYERS: int = 256
const MAX_MANIFEST_BYTES: int = 4 * 1024 * 1024
const MAX_TEXTURE_DIMENSION: int = 8192
const MAX_DECLARED_TEXTURE_BYTES: int = 1536 * 1024 * 1024
const IMAGE_EXTENSIONS := ["png", "webp", "jpg", "jpeg", "svg", "exr", "hdr", "dds", "ktx", "ktx2"]
const MAP_CHANNELS := ["normal", "depth", "emissive", "roughness", "ao", "material"]

static func safe_resource_path(value: Variant, texture_only: bool = false) -> bool:
	if not value is String:
		return false
	var path: String = value
	if not path.begins_with("res://") or path.length() < 8:
		return false
	if "\\" in path or "%" in path or ":" in path.substr(6):
		return false
	for character in path:
		if character.unicode_at(0) < 32:
			return false
	for part in path.substr(6).split("/"):
		if part.is_empty() or part.begins_with("."):
			return false
	return not texture_only or path.get_extension().to_lower() in IMAGE_EXTENSIONS

static func finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func finite_array(value: Variant, length: int, positive: bool = false) -> bool:
	if not value is Array or value.size() != length:
		return false
	for number in value:
		if not finite_number(number) or absf(float(number)) > 100000.0 or (positive and float(number) <= 0.0):
			return false
	return true

static func parse_source(source: Variant) -> Dictionary:
	var errors: Array[String] = []
	var manifest: Dictionary = {}
	if source is Dictionary:
		manifest = source.duplicate(true)
	elif source is String:
		if not safe_resource_path(source) or source.get_extension().to_lower() != "json":
			errors.append("Manifest path must be a safe project-relative res:// JSON file.")
		else:
			var file := FileAccess.open(source, FileAccess.READ)
			if file == null:
				errors.append("Cannot open manifest: %s (error %s)." % [source, FileAccess.get_open_error()])
			elif file.get_length() > MAX_MANIFEST_BYTES:
				errors.append("Manifest exceeds the 4 MiB runtime limit: %s." % source)
			else:
				var parser := JSON.new()
				var error := parser.parse(file.get_as_text())
				if error != OK:
					errors.append("JSON line %s: %s." % [parser.get_error_line(), parser.get_error_message()])
				elif not parser.data is Dictionary:
					errors.append("Manifest root must be an object.")
				else:
					manifest = parser.data
	else:
		errors.append("Manifest source must be a Dictionary or a res:// JSON path.")
	if not errors.is_empty():
		return {"ok": false, "errors": errors, "warnings": [], "manifest": {}}
	var result := validate(manifest)
	result["manifest"] = manifest if result.ok else {}
	return result

static func validate(manifest: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var version: Variant = manifest.get("schema_version")
	if not finite_number(version) or float(version) != floor(float(version)) or not int(version) in [1, 2]:
		errors.append("schema_version must be 1 or 2; no implicit migration is performed.")
	if not manifest.get("environment_id") is String or str(manifest.get("environment_id", "")).is_empty():
		errors.append("environment_id must be a nonempty string.")
	if not manifest.get("projection") in ["side", "oblique", "perspective"]:
		errors.append("projection must be side, oblique or perspective.")
	if not finite_array(manifest.get("extent_m"), 2, true):
		errors.append("extent_m must contain two finite, positive metres, each at most 100000 m.")
	for key in ["anchors", "colliders"]:
		if not manifest.get(key) is Array:
			errors.append("%s must be an array." % key)
	var layers: Variant = manifest.get("layers")
	if not layers is Array:
		errors.append("layers must be an array.")
		return {"ok": false, "errors": errors, "warnings": warnings}
	if layers.is_empty() or layers.size() > MAX_LAYERS:
		errors.append("layers must contain between 1 and %d entries." % MAX_LAYERS)
	var ids: Dictionary = {}
	var declared_bytes: int = 0
	var declared_dimensions: Dictionary = {}
	var smallest_depth: float = INF
	var largest_depth: float = -INF
	for index in layers.size():
		var layer: Variant = layers[index]
		var label := "layers[%d]" % index
		if not layer is Dictionary:
			errors.append("%s must be an object." % label)
			continue
		var id: Variant = layer.get("id")
		if not id is String or str(id).is_empty():
			errors.append("%s.id must be a nonempty string." % label)
		elif ids.has(id):
			errors.append("%s.id is duplicated: %s." % [label, id])
		else:
			ids[id] = true
		if not finite_number(layer.get("depth_m")) or abs(float(layer.get("depth_m", 0.0))) > 10000.0:
			errors.append("%s.depth_m must be finite and within +/-10000 m." % label)
		else:
			smallest_depth = minf(smallest_depth, float(layer.depth_m))
			largest_depth = maxf(largest_depth, float(layer.depth_m))
		if not finite_number(layer.get("order")) or floor(float(layer.get("order", 0))) != float(layer.get("order", 0)):
			errors.append("%s.order must be an integer." % label)
		if not layer.get("alpha_mode") in ["opaque", "cutout", "blend"]:
			errors.append("%s.alpha_mode must be opaque, cutout or blend." % label)
		if not finite_number(layer.get("parallax")) or float(layer.get("parallax", -1.0)) < 0.0 or float(layer.get("parallax", 0.0)) > 8.0:
			errors.append("%s.parallax must be finite, between 0 and 8." % label)
		if not safe_resource_path(layer.get("albedo"), true):
			errors.append("%s.albedo must be a safe res:// image path; traversal, encoded paths and executable resources are rejected." % label)
		var maps: Variant = layer.get("maps", {})
		if not maps is Dictionary:
			errors.append("%s.maps must be an object." % label)
			maps = {}
		for channel in maps:
			if not channel in MAP_CHANNELS:
				errors.append("%s.maps has unknown channel %s." % [label, channel])
			elif not safe_resource_path(maps[channel], true):
				errors.append("%s.maps.%s must be a safe res:// image path." % [label, channel])
		var spaces: Variant = layer.get("map_color_spaces", {})
		if not spaces is Dictionary:
			errors.append("%s.map_color_spaces must be an object." % label)
		else:
			for channel in spaces:
				var expected: String = str(layer.get("emissive_color_space", "srgb")) if channel == "emissive" else "linear"
				if not channel in MAP_CHANNELS or spaces[channel] != expected:
					errors.append("%s.map_color_spaces.%s must be %s." % [label, channel, expected])
		if layer.get("color_space", "srgb") != "srgb":
			errors.append("%s.color_space must be srgb for colour artwork." % label)
		if not layer.get("emissive_color_space", "srgb") in ["srgb", "linear"]:
			errors.append("%s.emissive_color_space must be srgb or linear." % label)
		if not layer.get("alpha_encoding", "straight") in ["straight"]:
			errors.append("%s.alpha_encoding must be straight; premultiplied sources must be converted before import." % label)
		if not layer.get("surface_kind", "albedo") in ["albedo", "baked_lit_color"]:
			errors.append("%s.surface_kind must be albedo or baked_lit_color." % label)
		if not layer.get("normal_space", "camera_opengl") in ["camera_opengl", "tangent_opengl"]:
			errors.append("%s.normal_space must be camera_opengl or tangent_opengl (+X right, +Y up, +Z outward)." % label)
		for key in ["lit", "cast_shadow"]:
			if layer.has(key) and not layer[key] is bool:
				errors.append("%s.%s must be a boolean." % [label, key])
		for key in ["normal_strength", "emission_strength", "roughness", "alpha_cutoff", "baked_preserve", "relight_strength"]:
			if layer.has(key) and (not finite_number(layer[key]) or float(layer[key]) < 0.0):
				errors.append("%s.%s must be finite and nonnegative." % [label, key])
		for key in ["roughness", "alpha_cutoff", "baked_preserve"]:
			if finite_number(layer.get(key)) and float(layer[key]) > 1.0:
				errors.append("%s.%s must be at most 1." % [label, key])
		for key in ["normal_strength", "relight_strength", "emission_strength"]:
			var upper: float = 128.0 if key == "emission_strength" else 4.0
			if finite_number(layer.get(key)) and float(layer[key]) > upper:
				errors.append("%s.%s exceeds the supported response range (maximum %s)." % [label, key, upper])
		for key in ["offset_m", "extent_m"]:
			if layer.has(key) and not finite_array(layer[key], 2, key == "extent_m"):
				errors.append("%s.%s must contain two finite numbers%s, with magnitude at most 100000." % [label, key, " > 0" if key == "extent_m" else ""])
		if layer.has("dimensions_px"):
			var dimensions: Variant = layer.dimensions_px
			if not finite_array(dimensions, 2, true):
				errors.append("%s.dimensions_px must contain two positive integers." % label)
			else:
				for dimension in dimensions:
					if float(dimension) > MAX_TEXTURE_DIMENSION or floor(float(dimension)) != float(dimension):
						errors.append("%s dimensions must be integer pixels, maximum %d." % [label, MAX_TEXTURE_DIMENSION])
				if float(dimensions[0]) <= MAX_TEXTURE_DIMENSION and float(dimensions[1]) <= MAX_TEXTURE_DIMENSION:
					var declared_size := Vector2i(int(dimensions[0]), int(dimensions[1]))
					var paths: Array = [layer.get("albedo", "")]
					paths.append_array(maps.values())
					for path in paths:
						if declared_dimensions.has(path) and declared_dimensions[path] != declared_size:
							errors.append("%s declares conflicting dimensions for shared texture %s." % [label, path])
						elif not declared_dimensions.has(path):
							declared_dimensions[path] = declared_size
							declared_bytes += declared_size.x * declared_size.y * 4
		else:
			warnings.append("%s has no declared dimensions; actual texture dimensions will be checked during staging." % label)
		if layer.has("depth_subdivisions") and (not finite_number(layer.depth_subdivisions) or floor(float(layer.depth_subdivisions)) != float(layer.depth_subdivisions) or float(layer.depth_subdivisions) < 1.0 or float(layer.depth_subdivisions) > 128.0):
			errors.append("%s.depth_subdivisions must be an integer between 1 and 128." % label)
		if maps.has("depth"):
			var encoding: Variant = layer.get("depth_encoding", {})
			if not encoding is Dictionary:
				errors.append("%s.depth_encoding must be an object." % label)
			elif encoding.get("mode") != "linear_offset" or not finite_number(encoding.get("min_m")) or not finite_number(encoding.get("max_m")):
				errors.append("%s depth requires mode linear_offset and finite min_m/max_m calibration." % label)
			elif maxf(absf(float(encoding.min_m)), absf(float(encoding.max_m))) > 1000.0:
				errors.append("%s calibrated depth offsets must be within +/-1000 m." % label)
			elif float(encoding.max_m) <= float(encoding.min_m):
				errors.append("%s depth max_m must be greater than min_m." % label)
			elif not encoding.get("reference") in ["authored_geometry", "estimated"]:
				errors.append("%s depth reference must identify authored_geometry or estimated." % label)
			elif encoding.reference == "estimated":
				warnings.append("%s depth is estimated; it is a visual approximation, not metric physical geometry." % label)
			if maps.depth is String and maps.depth.get_extension().to_lower() == "png":
				warnings.append("%s PNG depth is imported at at most 8 bits per channel by Godot 4.7, even for a 16-bit source. Preserve finer calibrated samples with a qualified linear EXR import." % label)
		if layer.get("alpha_mode") == "blend":
			warnings.append("%s is blended: intersecting transparent geometry is not order-independent." % label)
	if declared_bytes > MAX_DECLARED_TEXTURE_BYTES:
		errors.append("Declared uncompressed texture payload exceeds the 1536 MiB staging budget.")
	var camera: Variant = manifest.get("camera", {})
	if not camera is Dictionary:
		errors.append("camera must be an object.")
	else:
		for key in ["position_m", "target_m", "up_xyz"]:
			if camera.has(key) and not finite_array(camera[key], 3):
				errors.append("camera.%s must contain three finite numbers with magnitude at most 100000." % key)
		for key in ["vertical_size_m", "near_m", "far_m", "fov_degrees"]:
			if camera.has(key) and (not finite_number(camera[key]) or float(camera[key]) <= 0.0):
				errors.append("camera.%s must be finite and positive." % key)
		if finite_number(camera.get("fov_degrees")) and float(camera.fov_degrees) >= 170.0:
			errors.append("camera.fov_degrees must be less than 170.")
		if finite_number(camera.get("near_m")) and finite_number(camera.get("far_m")) and float(camera.near_m) >= float(camera.far_m):
			errors.append("camera near_m must be less than far_m.")
		var position_values: Variant = camera.get("position_m", [0.0, 0.0, 32.0])
		var target_values: Variant = camera.get("target_m", [0.0, 0.0, 0.0])
		var up_values: Variant = camera.get("up_xyz", [0.0, 1.0, 0.0])
		if finite_array(position_values, 3) and finite_array(target_values, 3) and finite_array(up_values, 3):
			var camera_position := Vector3(position_values[0], position_values[1], position_values[2])
			var camera_target := Vector3(target_values[0], target_values[1], target_values[2])
			var up := Vector3(up_values[0], up_values[1], up_values[2])
			var direction := camera_target - camera_position
			if direction.length() < 0.01:
				errors.append("camera position and target must differ by at least 0.01 m.")
			elif up.length() < 0.01 or direction.normalized().cross(up.normalized()).length() < 0.01:
				errors.append("camera.up_xyz must be nonzero and not parallel to its viewing direction.")
			elif is_finite(smallest_depth) and finite_number(camera.get("near_m", 0.1)) and direction.length() + smallest_depth <= float(camera.get("near_m", 0.1)):
				errors.append("A layer is at or behind the reference camera near plane.")
			if is_finite(largest_depth) and finite_number(camera.get("far_m", 200.0)) and direction.length() + largest_depth >= float(camera.get("far_m", 200.0)):
				warnings.append("A layer lies at/beyond camera far_m; increase the declared far plane if it must be visible.")
			for layer in layers:
				if not layer is Dictionary or not finite_number(layer.get("depth_m")):
					continue
				var depth_encoding: Variant = layer.get("depth_encoding", {})
				if depth_encoding is Dictionary and finite_number(depth_encoding.get("min_m")) and finite_number(camera.get("near_m", 0.1)):
					if direction.length() + float(layer.depth_m) + float(depth_encoding.min_m) <= float(camera.get("near_m", 0.1)):
						errors.append("Layer %s calibrated depth reconstruction crosses the camera near plane." % layer.get("id", "?"))
	return {"ok": errors.is_empty(), "errors": errors, "warnings": warnings}

static func texture_paths(manifest: Dictionary) -> Array[String]:
	var unique: Dictionary = {}
	for layer in manifest.get("layers", []):
		unique[str(layer.albedo)] = true
		for path in layer.get("maps", {}).values():
			unique[str(path)] = true
	var paths: Array[String] = []
	for path in unique:
		paths.append(path)
	paths.sort()
	return paths
