extends RefCounted
## Validate every field consumed by the exhibition before any live scene is replaced.
const ArtworkGuard = preload("res://presentation/layered/manifest_guard.gd")
const SpatialFX = preload("res://presentation/fx/spatial_fx.gd")

static func inspect_catalogue(value: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not value is Dictionary or not value.get("environments") is Array:
		return {"ok":false,"errors":["Catalogue must contain an environments array."]}
	var entries: Array = value.environments
	if entries.is_empty() or entries.size() > 256:
		errors.append("Catalogue must contain between 1 and 256 environments.")
	var ids: Dictionary = {}
	for index in entries.size():
		var entry: Variant = entries[index]
		if not entry is Dictionary:
			errors.append("Catalogue environments[%d] must be an object." % index)
			continue
		if not entry.get("id") is String or str(entry.get("id", "")).is_empty() or ids.has(entry.get("id")):
			errors.append("Catalogue environments[%d].id must be a unique nonempty string." % index)
		else:
			ids[entry.id] = true
		if not ArtworkGuard.safe_resource_path(entry.get("manifest")) or str(entry.get("manifest", "")).get_extension() != "json":
			errors.append("Catalogue environments[%d].manifest must be a safe res:// JSON path." % index)
		if entry.has("title") and not entry.title is String:
			errors.append("Catalogue environments[%d].title must be a string." % index)
	return {"ok":errors.is_empty(),"errors":errors}

static func inspect(source: Variant) -> Dictionary:
	var report: Dictionary = ArtworkGuard.parse_source(source)
	if not report.ok:
		return report
	var manifest: Dictionary = report.manifest
	var errors: Array = report.errors
	for key in ["title", "description"]:
		if manifest.has(key) and (not manifest[key] is String or str(manifest[key]).length() > 8192):
			errors.append(key + " must be a string of at most 8192 characters.")
	var lights: Variant = manifest.get("lights", [])
	if not lights is Array or lights.size() > 64:
		errors.append("lights must contain at most 64 authored light objects.")
	else:
		var ids: Dictionary = {}
		for index in lights.size():
			var entry: Variant = lights[index]
			var label := "lights[%d]" % index
			if not entry is Dictionary:
				errors.append(label + " must be an object.")
				continue
			if entry.has("id"):
				if not entry.id is String or str(entry.id).is_empty() or ids.has(entry.id):
					errors.append(label + ".id must be a unique nonempty string.")
				else:
					ids[entry.id] = true
			if not ArtworkGuard.finite_array(entry.get("position_m", [0,3,4]), 3):
				errors.append(label + ".position_m must have three finite coordinates.")
			var colour: Variant = entry.get("color", [1,.65,.35])
			if not ArtworkGuard.finite_array(colour, 3):
				errors.append(label + ".color must have three finite components.")
			else:
				for component in colour:
					if float(component) < 0.0 or float(component) > 64.0:
						errors.append(label + ".color components must be in [0,64].")
			for field in ["energy", "range_m"]:
				var value: Variant = entry.get(field, 1.2 if field == "energy" else 12.0)
				var low := 0.0 if field == "energy" else 0.01
				var high := 128.0 if field == "energy" else 10000.0
				if not ArtworkGuard.finite_number(value) or float(value) < low or float(value) > high:
					errors.append(label + "." + field + " is outside its finite supported range.")
	var traversal: Variant = manifest.get("traversal", {})
	if not traversal is Dictionary:
		errors.append("traversal must be an object.")
	else:
		var bounds: Variant = traversal.get("bounds_m", [-14,14,-5.5,6.5])
		if not ArtworkGuard.finite_array(bounds, 4):
			errors.append("traversal.bounds_m must contain four finite coordinates.")
		elif float(bounds[0]) >= float(bounds[1]) or float(bounds[2]) >= float(bounds[3]):
			errors.append("traversal.bounds_m requires increasing X and Y intervals.")
		else:
			var floor_y: Variant = traversal.get("floor_y_m", -5.5)
			if not ArtworkGuard.finite_number(floor_y) or float(floor_y) < float(bounds[2]) or float(floor_y) > float(bounds[3]):
				errors.append("traversal.floor_y_m must lie within the declared Y interval.")
	var regions: Variant = manifest.get("fx_regions", [])
	if not regions is Array or regions.size() > SpatialFX.MAX_REGIONS:
		errors.append("fx_regions must be an array within the spatial effect capacity.")
	else:
		var ids: Dictionary = {}
		for index in regions.size():
			if not regions[index] is Dictionary:
				errors.append("fx_regions[%d] must be an object." % index)
				continue
			var problem: String = SpatialFX.validate_region(regions[index])
			if not problem.is_empty():
				errors.append("fx_regions[%d]: %s" % [index,problem])
				continue
			var id: String = str(regions[index].id)
			if ids.has(id):
				errors.append("Duplicate FX region id: " + id)
			ids[id] = true
	report.ok = errors.is_empty()
	if not report.ok:
		report.manifest = {}
	return report

