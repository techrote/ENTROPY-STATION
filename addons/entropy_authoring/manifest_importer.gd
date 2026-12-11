@tool
extends RefCounted
## ES authoring package reader. This validates presentation data, never builds physics.
## Full CI validation (including symlink containment and asset digests) is in validate_environment.py.

const MAX_JSON_BYTES := 2 * 1024 * 1024
const MAX_ASSET_BYTES := 128 * 1024 * 1024
const MAX_LAYERS := 96
const MAP_NAMES := ["normal", "depth", "emissive", "roughness", "material", "ao"]
const FX_KINDS := ["sparks", "arc", "steam", "smoke", "thruster", "plasma", "debris", "hologram", "distortion", "dust", "light_pulse"]
const ROOT_FIELDS := ["schema_version","environment_id","projection","extent_m","layers","colliders","anchors","title","description","camera","lights","fx_regions","connections","traversal","provenance"]
const LAYER_FIELDS := ["id","depth_m","order","albedo","alpha_mode","parallax","maps","dimensions_px","color_space","surface_kind","normal_space","alpha_cutoff","offset_m","extent_m","normal_strength","emission_strength","roughness","lit","depth_encoding","depth_subdivisions","map_color_spaces","baked_preserve","relight_strength"]

static func inspect_file(path: String, verify_assets := true) -> Dictionary:
	var errors: Array[String] = []
	if not safe_path(path):
		return _result({}, ["manifest path must be a safe project-relative res:// path"], [], {})
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _result({}, ["manifest cannot be opened: " + path], [], {})
	if file.get_length() > MAX_JSON_BYTES:
		return _result({}, ["manifest exceeds 2 MiB"], [], {})
	var parser := JSON.new()
	var code := parser.parse(file.get_as_text())
	if code != OK:
		errors.append("JSON line %d: %s" % [parser.get_error_line(), parser.get_error_message()])
		return _result({}, errors, [], {})
	if not parser.data is Dictionary:
		return _result({}, ["manifest root must be an object"], [], {})
	var report := inspect_dictionary(parser.data, verify_assets)
	report["manifest_path"] = path
	return report

static func inspect_dictionary(manifest: Dictionary, verify_assets := true) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var assets: Dictionary = {}
	_check_finite(manifest, "root", errors, 0)
	for key in ["schema_version","environment_id","projection","extent_m","layers","colliders","anchors"]:
		if not manifest.has(key):
			errors.append(key + ": required field is missing")
	for key in manifest:
		if key not in ROOT_FIELDS:
			errors.append("root.%s: unknown field" % str(key))
	var raw_version = manifest.get("schema_version")
	var version := int(raw_version) if _number(raw_version) else -1
	if version not in [1, 2] or not _number(raw_version) or float(raw_version) != float(version):
		errors.append("schema_version: supported versions are 1 and 2")
	if not _id(manifest.get("environment_id")):
		errors.append("environment_id: nonempty stable string required")
	for key in ["title", "description"]:
		if manifest.has(key) and (not manifest[key] is String or manifest[key].length() > 8192):
			errors.append(key + ": text up to 8192 characters required")
	if manifest.get("projection") not in ["side", "oblique", "perspective"]:
		errors.append("projection: use side, oblique or perspective")
	if not _vector(manifest.get("extent_m"), 2, true):
		errors.append("extent_m: two positive finite metre values required")
	if version == 2:
		var provenance = manifest.get("provenance")
		if not provenance is Dictionary:
			errors.append("provenance: version 2 requires source metadata")
		elif provenance.get("alpha") != "straight" or not _id(provenance.get("type")) or not _id(provenance.get("rights")):
			errors.append("provenance: type, rights and straight alpha declaration required")
	var layers = manifest.get("layers", [])
	if not layers is Array or layers.size() < 1 or layers.size() > MAX_LAYERS:
		errors.append("layers: array of 1..96 layers required")
		layers = []
	var ids: Dictionary = {}
	for index in range(layers.size()):
		var layer = layers[index]
		var at := "layers[%d]" % index
		if not layer is Dictionary:
			errors.append(at + ": expected object")
			continue
		for key in ["id","depth_m","order","albedo","alpha_mode","parallax"]:
			if not layer.has(key):
				errors.append(at + "." + key + ": required field is missing")
		for key in layer:
			if key not in LAYER_FIELDS:
				errors.append(at + "." + str(key) + ": unknown field")
		var layer_id = layer.get("id")
		if not _id(layer_id):
			errors.append(at + ".id: nonempty string required")
		elif ids.has(layer_id):
			errors.append(at + ".id: duplicate ID")
		else:
			ids[layer_id] = true
		_range(layer.get("depth_m"), -100000.0, 100000.0, at + ".depth_m", errors)
		_range(layer.get("order"), -100000.0, 100000.0, at + ".order", errors, true)
		_range(layer.get("parallax"), 0.0, 8.0, at + ".parallax", errors)
		for key in ["alpha_cutoff","roughness","baked_preserve"]:
			if layer.has(key):
				_range(layer[key], 0.0, 1.0, at + "." + key, errors)
		if layer.has("normal_strength"):
			_range(layer["normal_strength"], 0.0, 4.0, at + ".normal_strength", errors)
		if layer.has("relight_strength"):
			_range(layer["relight_strength"], 0.0, 4.0, at + ".relight_strength", errors)
		if layer.has("emission_strength"):
			_range(layer["emission_strength"], 0.0, 64.0, at + ".emission_strength", errors)
		if layer.has("depth_subdivisions"):
			_range(layer["depth_subdivisions"], 1.0, 256.0, at + ".depth_subdivisions", errors, true)
		if layer.get("alpha_mode") not in ["opaque","cutout","blend"]:
			errors.append(at + ".alpha_mode: invalid alpha policy")
		if layer.get("color_space", "srgb") != "srgb":
			errors.append(at + ".color_space: source colour must be sRGB")
		if layer.get("normal_space", "camera_opengl") not in ["camera_opengl","tangent_opengl"]:
			errors.append(at + ".normal_space: unsupported normal axes")
		if layer.get("surface_kind", "albedo") not in ["albedo","baked_lit_color"]:
			errors.append(at + ".surface_kind: declare albedo or baked_lit_color")
		if layer.get("surface_kind") == "baked_lit_color":
			warnings.append(at + ": baked illumination remains in RGB; relighting is approximate")
		var declared = layer.get("dimensions_px")
		if version == 2 and not _vector(declared, 2, true):
			errors.append(at + ".dimensions_px: version 2 requires positive pixel dimensions")
		elif declared is Array:
			for dimension in declared:
				if not _number(dimension) or dimension > 8192 or floor(float(dimension)) != float(dimension):
					errors.append(at + ".dimensions_px: integer dimensions within 1..8192 required")
		var colour := _asset(layer.get("albedo"), at + ".albedo", errors, assets, verify_assets, true)
		if colour.has("dimensions_px") and _vector(declared, 2, true):
			if float(declared[0]) != colour["dimensions_px"][0] or float(declared[1]) != colour["dimensions_px"][1]:
				errors.append(at + ".dimensions_px: declared dimensions differ from decoded image")
		if layer.get("alpha_mode") in ["cutout", "blend"] and colour.has("has_alpha") and not colour["has_alpha"]:
			errors.append(at + ".albedo: transparent modes require a source alpha channel")
		var maps = layer.get("maps", {})
		if not maps is Dictionary:
			errors.append(at + ".maps: expected object")
			maps = {}
		for key in maps:
			if key not in MAP_NAMES:
				errors.append(at + ".maps." + str(key) + ": unknown channel")
				continue
			var info := _asset(maps[key], at + ".maps." + str(key), errors, assets, verify_assets, true)
			if colour.has("dimensions_px") and info.has("dimensions_px") and colour["dimensions_px"] != info["dimensions_px"]:
				errors.append(at + ".maps." + str(key) + ": map dimensions differ from colour")
		var spaces = layer.get("map_color_spaces", {})
		if not spaces is Dictionary:
			errors.append(at + ".map_color_spaces: expected object")
		else:
			for key in spaces:
				var expected := "srgb" if key == "emissive" else "linear"
				if not maps.has(key) or spaces[key] != expected:
					errors.append(at + ".map_color_spaces." + str(key) + ": unsupported or unmatched colour space")
		if maps.has("depth") and version == 2:
			var encoding = layer.get("depth_encoding")
			if not encoding is Dictionary:
				errors.append(at + ".depth_encoding: calibrated encoding is required")
			else:
				if encoding.get("mode") != "linear_offset":
					errors.append(at + ".depth_encoding.mode: use linear_offset")
				if not _number(encoding.get("min_m")) or not _number(encoding.get("max_m")):
					errors.append(at + ".depth_encoding: finite bounds required")
				elif float(encoding["min_m"]) >= float(encoding["max_m"]):
					errors.append(at + ".depth_encoding: max_m must exceed min_m")
				if encoding.get("reference") not in ["authored_geometry","estimated"]:
					errors.append(at + ".depth_encoding.reference: declare actual geometry or estimated")
				elif encoding["reference"] == "estimated":
					warnings.append(at + ": estimated artistic depth is not measured geometry")
	var anchor_ids: Dictionary = {}
	var anchors = manifest.get("anchors", [])
	if not anchors is Array:
		errors.append("anchors: expected array")
		anchors = []
	for anchor in anchors:
		if not anchor is Dictionary or not _id(anchor.get("id")) or not _vector(anchor.get("position_m"), 3):
			errors.append("anchors: unique ID and finite position_m required")
		elif anchor_ids.has(anchor["id"]):
			errors.append("anchors: duplicate ID " + str(anchor["id"]))
		else:
			anchor_ids[anchor["id"]] = true
	var colliders = manifest.get("colliders", [])
	if not colliders is Array:
		errors.append("colliders: expected array")
		colliders = []
	for collider in colliders:
		if not collider is Dictionary or not _id(collider.get("id")):
			errors.append("colliders: ID and geometry reference required")
		else:
			_asset(collider.get("geometry_ref"), "colliders.geometry_ref", errors, assets, verify_assets, false)
	var connections = manifest.get("connections", [])
	if connections is Array:
		for connection in connections:
			if not connection is Dictionary or not anchor_ids.has(connection.get("anchor_id", "")):
				errors.append("connections: source anchor does not exist")
	else:
		errors.append("connections: expected array")
	var camera = manifest.get("camera", {})
	if camera is Dictionary:
		for key in ["position_m","target_m","up_xyz"]:
			if camera.has(key) and not _vector(camera[key], 3):
				errors.append("camera." + key + ": finite vector required")
		if camera.has("position_m") and camera.get("position_m") == camera.get("target_m"):
			errors.append("camera: position and target must differ")
		if camera.has("near_m") and camera.has("far_m") and _number(camera["near_m"]) and _number(camera["far_m"]):
			if camera["near_m"] <= 0 or camera["far_m"] <= camera["near_m"]:
				errors.append("camera: clip range must be positive and increasing")
	else:
		errors.append("camera: expected object")
	_check_presentation_metadata(manifest, errors)
	return _result(manifest, errors, warnings, assets)

static func safe_path(value: Variant) -> bool:
	if not value is String or not value.begins_with("res://"):
		return false
	var tail: String = value.substr(6)
	if tail.is_empty():
		return false
	for bad in ["\\", "%", "?", "#", ":"]:
		if tail.contains(bad):
			return false
	for index in range(tail.length()):
		if tail.unicode_at(index) < 32:
			return false
	for part in tail.split("/"):
		if part.is_empty() or part.begins_with("."):
			return false
	return true

static func _asset(value: Variant, label: String, errors: Array[String], assets: Dictionary, verify: bool, image_asset: bool) -> Dictionary:
	if not safe_path(value):
		errors.append(label + ": unsafe asset path")
		return {}
	var path: String = value
	if assets.has(path):
		return assets[path]
	var info: Dictionary = {"path":path,"bytes":0}
	if not verify:
		return info
	if not FileAccess.file_exists(path) and not ResourceLoader.exists(path):
		errors.append(label + ": asset not found: " + path)
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file != null:
		info["bytes"] = file.get_length()
		if file.get_length() > MAX_ASSET_BYTES:
			errors.append(label + ": asset exceeds 128 MiB")
			return {}
		if image_asset and path.get_extension().to_lower() == "png":
			if file.get_length() < 33:
				errors.append(label + ": truncated PNG header")
				return {}
			var signature := file.get_buffer(8)
			if signature != PackedByteArray([137,80,78,71,13,10,26,10]):
				errors.append(label + ": invalid PNG signature")
				return {}
			file.big_endian = true
			file.seek(16)
			var header_width := file.get_32()
			var header_height := file.get_32()
			if header_width < 1 or header_height < 1 or header_width > 8192 or header_height > 8192:
				errors.append(label + ": PNG dimensions exceed bounds before decode")
				return {}
			file.seek(25)
			info["has_alpha"] = file.get_8() in [4, 6]
		elif image_asset and path.get_extension().to_lower() == "exr":
			file.seek(0)
			var exr_error := _exr_header_error(file.get_buffer(mini(file.get_length(), 65536)))
			if not exr_error.is_empty():
				errors.append(label + ": " + exr_error)
				return {}
	if image_asset:
		var image: Image
		if ResourceLoader.exists(path):
			var texture = load(path)
			if texture is Texture2D:
				image = texture.get_image()
		if image == null and FileAccess.file_exists(path):
			image = Image.load_from_file(path)
		if image == null or image.is_empty():
			errors.append(label + ": image decode failed")
			return {}
		if image.get_width() > 8192 or image.get_height() > 8192:
			errors.append(label + ": image dimension exceeds 8192")
		info["dimensions_px"] = [image.get_width(), image.get_height()]
		info["estimated_rgba_mip_bytes"] = int(ceil(image.get_width() * image.get_height() * 16.0 / 3.0))
	assets[path] = info
	return info

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

static func _id(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()

static func _vector(value: Variant, count: int, positive := false) -> bool:
	if not value is Array or value.size() != count:
		return false
	for item in value:
		if not _number(item) or (positive and item <= 0):
			return false
	return true

static func _range(value: Variant, low: float, high: float, label: String, errors: Array[String], integer := false) -> void:
	if not _number(value):
		errors.append(label + ": finite numeric value required")
	elif float(value) < low or float(value) > high or (integer and floor(float(value)) != float(value)):
		errors.append(label + ": out of range or non-integer value")

static func _check_finite(value: Variant, path: String, errors: Array[String], depth: int) -> void:
	if depth > 32:
		errors.append(path + ": nesting exceeds 32 levels")
		return
	if value is float and not is_finite(value):
		errors.append(path + ": nonfinite number")
	elif value is Array:
		for index in range(value.size()):
			_check_finite(value[index], path + "[%d]" % index, errors, depth + 1)
	elif value is Dictionary:
		for key in value:
			_check_finite(value[key], path + "." + str(key), errors, depth + 1)

static func _result(manifest: Dictionary, errors: Array, warnings: Array, assets: Dictionary) -> Dictionary:
	var bytes := 0
	var residency := 0
	for asset in assets.values():
		bytes += int(asset.get("bytes", 0))
		residency += int(asset.get("estimated_rgba_mip_bytes", 0))
	return {"ok":errors.is_empty(),"manifest":manifest,"errors":errors,"warnings":warnings,"assets":assets,
		"texture_stats":{"unique_assets":assets.size(),"source_bytes":bytes,"estimated_rgba_mip_bytes":residency}}


static func _check_presentation_metadata(manifest: Dictionary, errors: Array[String]) -> void:
	for group in ["lights", "fx_regions"]:
		var entries = manifest.get(group, [])
		if not entries is Array or entries.size() > 32:
			errors.append(group + ": array of at most 32 descriptors required")
			continue
		var ids: Dictionary = {}
		for index in range(entries.size()):
			var item = entries[index]
			var label := "%s[%d]" % [group, index]
			if not item is Dictionary:
				errors.append(label + ": expected object")
				continue
			if not _id(item.get("id")) or ids.has(item.get("id", "")):
				errors.append(label + ".id: unique nonempty ID required")
			else:
				ids[item["id"]] = true
			if not _vector(item.get("position_m"), 3):
				errors.append(label + ".position_m: three finite coordinates required")
			if group == "lights":
				if not _vector(item.get("color"), 3):
					errors.append(label + ".color: three finite RGB values required")
				else:
					for value in item["color"]:
						_range(value, 0.0, 16.0, label + ".color", errors)
				_range(item.get("energy", 1.0), 0.0, 128.0, label + ".energy", errors)
				_range(item.get("range_m", 10.0), 0.01, 10000.0, label + ".range_m", errors)
			else:
				if item.get("kind") not in FX_KINDS:
					errors.append(label + ".kind: unsupported effect family")
				_range(item.get("intensity", 1.0), 0.0, 1.0, label + ".intensity", errors)
				for key in ["direction_xyz", "extent_m", "colour"]:
					if not item.has(key):
						continue
					if not _vector(item[key], 3, key == "extent_m"):
						errors.append(label + "." + key + ": three finite values required")
					elif key in ["extent_m", "colour"]:
						for value in item[key]:
							_range(value, 0.0, 128.0 if key == "extent_m" else 16.0, label + "." + key, errors)
				if item.has("enabled") and not item["enabled"] is bool:
					errors.append(label + ".enabled: boolean required")
	var traversal = manifest.get("traversal", {})
	if not traversal is Dictionary:
		errors.append("traversal: expected object")
	else:
		if traversal.has("floor_y_m"):
			_range(traversal["floor_y_m"], -100000.0, 100000.0, "traversal.floor_y_m", errors)
		if traversal.has("bounds_m"):
			var bounds = traversal["bounds_m"]
			if not _vector(bounds, 4):
				errors.append("traversal.bounds_m: four finite coordinates required")
			elif bounds[0] >= bounds[1] or bounds[2] >= bounds[3]:
				errors.append("traversal.bounds_m: increasing X/Y intervals required")
		for key in ["spawn_m", "bounds_min_m", "bounds_max_m"]:
			if traversal.has(key) and not _vector(traversal[key], 3):
				errors.append("traversal." + key + ": three finite coordinates required")

static func _exr_header_error(data: PackedByteArray) -> String:
	if data.size() < 8 or data.decode_u32(0) != 20000630:
		return "invalid OpenEXR signature"
	if (data.decode_u32(4) & ~0x400) != 2:
		return "ordinary single-part scanline EXR required"
	var offset := 8
	var found_window := false
	while offset < data.size():
		var name_end := data.find(0, offset)
		if name_end < 0 or name_end - offset > 255:
			return "EXR header name exceeds bounds"
		if name_end == offset:
			return "" if found_window else "EXR dataWindow missing"
		var name := data.slice(offset, name_end).get_string_from_ascii()
		offset = name_end + 1
		var type_end := data.find(0, offset)
		if type_end < 0 or type_end - offset > 255:
			return "EXR header type exceeds bounds"
		var kind := data.slice(offset, type_end).get_string_from_ascii()
		offset = type_end + 1
		if offset + 4 > data.size():
			return "truncated EXR attribute length"
		var length := data.decode_u32(offset)
		offset += 4
		if length > 65536 or offset + length > data.size():
			return "EXR header exceeds 64 KiB inspection limit"
		if name == "dataWindow":
			if kind != "box2i" or length != 16 or found_window:
				return "invalid or repeated EXR dataWindow"
			var width := data.decode_s32(offset + 8) - data.decode_s32(offset) + 1
			var height := data.decode_s32(offset + 12) - data.decode_s32(offset + 4) + 1
			if width < 1 or height < 1 or width > 8192 or height > 8192:
				return "EXR dimensions outside bounds before decode"
			found_window = true
		offset += length
	return "unterminated EXR header"
