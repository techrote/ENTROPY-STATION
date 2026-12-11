extends RefCounted
## Versioned laboratory session only. This never writes a mission-003 world save.

const VERSION: int = 1
const MAX_BYTES: int = 4 * 1024 * 1024
const MAX_LOCATIONS: int = 64

static func validate(value: Variant, catalogue_sha256: String) -> Dictionary:
	if not value is Dictionary:
		return _reject("Session must be an object")
	if value.get("schema_version") != VERSION or value.get("kind") != "es006_laboratory_session":
		return _reject("Unsupported laboratory session version or kind")
	if catalogue_sha256.length() != 64 or value.get("catalogue_sha256") != catalogue_sha256:
		return _reject("Session belongs to a different authored catalogue")
	if not value.get("selected_environment_id") is String or value.selected_environment_id.is_empty():
		return _reject("Session has no selected location")
	if not value.get("locations") is Dictionary or value.locations.is_empty() or value.locations.size() > MAX_LOCATIONS:
		return _reject("Session locations are missing or exceed the bounded collection")
	if not value.locations.has(value.selected_environment_id):
		return _reject("Selected location has no saved state")
	for id in value.locations:
		if not id is String or id.is_empty() or not value.locations[id] is Dictionary:
			return _reject("Every saved location requires a stable id and state object")
		var location: Dictionary = value.locations[id]
		if not location.get("machinery") is Dictionary or not location.get("actor") is Dictionary:
			return _reject("Location state requires machinery and actor records")
	if not _finite_tree(value, 0):
		return _reject("Session contains an invalid value or excessively nested data")
	return {"ok": true, "session": value.duplicate(true), "scope": "laboratory_fixture_only"}

static func read_session(path: String, catalogue_sha256: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _reject("No laboratory session has been saved here")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return _reject("Session cannot be read or exceeds 4 MiB")
	var text_value: String = file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(text_value) != OK:
		return _reject("Session JSON is corrupt; the current scene was retained")
	return validate(parser.data, catalogue_sha256)

static func write_session(path: String, catalogue_sha256: String, selected_id: String, locations: Dictionary) -> Dictionary:
	var value := {"schema_version": VERSION, "kind": "es006_laboratory_session",
		"catalogue_sha256": catalogue_sha256, "selected_environment_id": selected_id,
		"locations": locations.duplicate(true), "saved_utc": Time.get_datetime_string_from_system(true),
		"authority": "explicit laboratory fixtures; not a persistent gameplay world"}
	var checked := validate(value, catalogue_sha256)
	if not checked.ok:
		return checked
	# Preserve accepted completed actuator fractions and capsule coordinates bit
	# for bit; decimal rounding must not move a saved pose across its clearance.
	var serialized: String = JSON.stringify(value, "\t", true, true) + "\n"
	if serialized.to_utf8_buffer().size() > MAX_BYTES:
		return _reject("Encoded session exceeds 4 MiB")
	var absolute: String = ProjectSettings.globalize_path(path)
	var directory: String = absolute.get_base_dir()
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return _reject("Session directory is not writable")
	var temporary: String = absolute + ".tmp-" + str(Time.get_ticks_usec())
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return _reject("Cannot create the temporary laboratory session")
	file.store_string(serialized)
	file.flush()
	var write_error: int = file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(temporary)
		return _reject("Session write failed before replacing the previous save")
	var backup: String = absolute + ".previous"
	var had_previous: bool = FileAccess.file_exists(absolute)
	if had_previous:
		if FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup) != OK:
			DirAccess.remove_absolute(temporary)
			return _reject("Could not rotate the prior session backup")
		if DirAccess.rename_absolute(absolute, backup) != OK:
			DirAccess.remove_absolute(temporary)
			return _reject("Could not preserve the prior session")
	if DirAccess.rename_absolute(temporary, absolute) != OK:
		if had_previous:
			DirAccess.rename_absolute(backup, absolute)
		DirAccess.remove_absolute(temporary)
		return _reject("Atomic session replacement failed; prior save retained")
	return {"ok": true, "path": absolute, "bytes": serialized.to_utf8_buffer().size(),
		"scope": "laboratory_fixture_only"}

static func _finite_tree(value: Variant, depth: int) -> bool:
	if depth > 24:
		return false
	match typeof(value):
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_INT, TYPE_BOOL, TYPE_NIL:
			return true
		TYPE_STRING:
			return value.length() <= 4096
		TYPE_ARRAY:
			if value.size() > 4096:
				return false
			for item in value:
				if not _finite_tree(item, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			if value.size() > 4096:
				return false
			for key in value:
				if not key is String or not _finite_tree(key, depth + 1) or not _finite_tree(value[key], depth + 1):
					return false
			return true
	return false

static func _reject(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "scope": "laboratory_fixture_only"}
