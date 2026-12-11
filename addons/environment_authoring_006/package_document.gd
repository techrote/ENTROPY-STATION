@tool
extends RefCounted
## Validated working copy for the ES006 package workbench. Never owns live game state.
const Importer = preload("res://addons/entropy_authoring/manifest_importer.gd")
const Spatial = preload("res://presentation/spatial_006/layout_guard.gd")
const Machinery = preload("res://presentation/machinery_006/machinery_presenter.gd")
const Fixture = preload("res://presentation/machinery_006/lab_fixture_authority.gd")
var entry: Dictionary = {}
var environment: Dictionary = {}
var machinery: Dictionary = {}
var spatial: Dictionary = {}
var hashes: Dictionary = {}
var dirty: bool = false
var _saved_machinery: Dictionary = {}
var _history: Array[Dictionary] = []
var _future: Array[Dictionary] = []

func load_entry(value: Dictionary) -> Dictionary:
	var next: Dictionary = {}
	var next_hashes: Dictionary = {}
	for key in ["manifest", "machinery", "spatial"]:
		var path := str(value.get(key, ""))
		var read := read_json(path)
		if not read.ok: return read
		next[key] = read.document
		next_hashes[key] = FileAccess.get_sha256(path)
	var checked := inspect(next.manifest, next.machinery, next.spatial, true)
	if not checked.ok: return checked
	if value.has("environment_id") and value.environment_id != next.manifest.environment_id:
		return rejected("Catalogue identity and imported environment disagree.")
	entry = value.duplicate(true)
	environment = next.manifest.duplicate(true)
	machinery = next.machinery.duplicate(true)
	_saved_machinery = machinery.duplicate(true)
	spatial = next.spatial.duplicate(true)
	hashes = next_hashes
	dirty = false
	_history.clear()
	_future.clear()
	return {"ok":true, "warnings":checked.warnings, "environment_id":environment.environment_id, "hashes":hashes.duplicate()}

func apply_machinery(value: Dictionary) -> Dictionary:
	var checked := inspect(environment, value, spatial, false)
	if not checked.ok: return checked
	if value == machinery: return {"ok":true, "warnings":checked.warnings}
	_history.append(machinery.duplicate(true))
	if _history.size() > 32: _history.pop_front()
	_future.clear()
	machinery = value.duplicate(true)
	dirty = machinery != _saved_machinery
	return {"ok":true, "warnings":checked.warnings}

func set_pivot(machine_id: String, component_id: String, pixel: Vector2) -> Dictionary:
	var next := machinery.duplicate(true)
	for machine in next.get("mechanisms", []):
		if machine.id != machine_id: continue
		for component in machine.components:
			if component.id != component_id: continue
			if not is_finite(pixel.x) or not is_finite(pixel.y) or pixel.x < 0 or pixel.y < 0 or pixel.x > float(component.dimensions_px[0]) or pixel.y > float(component.dimensions_px[1]):
				return rejected("Pivot must lie within this component's native image frame.")
			component.pivot_px = [pixel.x, pixel.y]
			# Source-pixel witnesses remain source evidence; altered rig metadata needs new pose qualification.
			component["authoring_note"] = "Pivot edited in ES006 workbench; moving pose registration must be requalified. Source pixels unchanged."
			return apply_machinery(next)
	return rejected("Unknown machine or component.")

func undo() -> bool:
	if _history.is_empty(): return false
	_future.append(machinery.duplicate(true))
	machinery = _history.pop_back()
	dirty = machinery != _saved_machinery
	return true

func redo() -> bool:
	if _future.is_empty(): return false
	_history.append(machinery.duplicate(true))
	machinery = _future.pop_back()
	dirty = machinery != _saved_machinery
	return true

func save_machinery(path: String = "") -> Dictionary:
	if entry.is_empty(): return rejected("Load a package before saving machinery metadata.")
	var target := str(entry.machinery) if path.is_empty() else path
	if not Spatial.safe_path(target): return rejected("Metadata must use a project-relative JSON path without traversal.")
	var checked := inspect(environment, machinery, spatial, true)
	if not checked.ok: return checked
	var expected := str(hashes.get("machinery", "")) if target == entry.machinery else ""
	if FileAccess.file_exists(target) and (expected.is_empty() or FileAccess.get_sha256(target) != expected):
		return rejected("The destination changed externally or was not loaded. Reload it before replacing existing metadata.")
	var temporary := target + ".workbench006-%s.tmp" % Time.get_ticks_usec()
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null: return rejected("The selected output directory is not writable.")
	file.store_string(JSON.stringify(machinery, "\t", true, true) + "\n")
	file.close()
	# Recheck the optimistic version fence after preparation, before replacement.
	if FileAccess.file_exists(target) and (expected.is_empty() or FileAccess.get_sha256(target) != expected):
		DirAccess.remove_absolute(temporary)
		return rejected("Metadata changed while preparing the save; the newer file was retained.")
	if DirAccess.rename_absolute(temporary, target) != OK:
		DirAccess.remove_absolute(temporary)
		return rejected("Atomic metadata save failed; original bytes retained.")
	entry.machinery = target
	hashes.machinery = FileAccess.get_sha256(target)
	dirty = false
	_saved_machinery = machinery.duplicate(true)
	return {"ok":true, "path":target, "sha256":hashes.machinery, "source_pixels_modified":false}

static func inspect(env: Dictionary, machines: Dictionary, layout: Dictionary, verify_assets: bool = true) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var art := Importer.inspect_dictionary(env, verify_assets)
	errors.append_array(art.get("errors", []))
	warnings.append_array(art.get("warnings", []))
	var routes := Spatial.inspect(layout)
	errors.append_array(routes.errors)
	warnings.append_array(routes.warnings)
	if not errors.is_empty(): return {"ok":false, "errors":errors, "warnings":warnings}
	if env.environment_id != layout.environment_id or env.extent_m != layout.extent_m:
		errors.append("Spatial and graphical package identities/extents must match exactly.")
	errors.append_array(Machinery.validate_package(machines, env))
	if not errors.is_empty(): return {"ok":false, "errors":errors, "warnings":warnings}
	var by_id: Dictionary = {}
	for mechanism in machines.mechanisms:
		by_id[mechanism.id] = mechanism
		for component in mechanism.components:
			if component.has("pivot_px"):
				var pivot: Array = component.pivot_px
				if float(pivot[0]) < 0 or float(pivot[1]) < 0 or float(pivot[0]) > float(component.dimensions_px[0]) or float(pivot[1]) > float(component.dimensions_px[1]):
					errors.append("Pivot outside native source frame: " + str(component.id))
	for section in ["surfaces", "obstacles", "anchors", "connections", "navigation"]:
		for record in layout.get(section, []):
			for field in ["machinery_id", "required_machine_id"]:
				if record.has(field) and not by_id.has(record[field]):
					errors.append("Spatial record references an unknown machine: " + str(record[field]))
			if section == "anchors" and record.get("kind") == "interaction" and by_id.has(record.get("machinery_id", "")) and record.get("command") not in by_id[record.machinery_id].commands:
				errors.append("Spatial interaction command is not declared by its machine: " + str(record.id))
	for path in Machinery.texture_paths(machines):
		if not Importer.safe_path(path) or path.get_extension().to_lower() not in ["png", "webp", "svg", "exr"]:
			errors.append("Unsafe machinery texture path: " + path)
		elif verify_assets and not FileAccess.file_exists(path):
			errors.append("Missing machinery texture: " + path)
	if not errors.is_empty(): return {"ok":false, "errors":errors, "warnings":warnings}
	var fixture := Fixture.new()
	var configured: Dictionary = fixture.configure(machines)
	if not configured.ok: errors.append("Laboratory preview binding rejected: " + str(configured.get("reason", "")))
	return {"ok":errors.is_empty(), "errors":errors, "warnings":warnings}

static func read_json(path: String) -> Dictionary:
	if not Spatial.safe_path(path) or not FileAccess.file_exists(path): return rejected("Expected an existing project-relative JSON file: " + path)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 2 * 1024 * 1024: return rejected("Unreadable or oversized JSON metadata.")
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary: return rejected("JSON object required: " + parser.get_error_message())
	return {"ok":true, "document":parser.data}

static func rejected(reason: String) -> Dictionary:
	return {"ok":false, "errors":[reason], "reason":reason}
