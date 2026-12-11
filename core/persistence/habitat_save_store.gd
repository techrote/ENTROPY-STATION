extends RefCounted
## Versioned JSON save envelope, verified staging, atomic rename publication.
## Single writer per slot. No engine objects or runtime paths are authoritative.
const JSON_CONTRACT = preload("res://core/persistence/json_contract.gd")
const GENERATOR = preload("res://core/world/orbital_generator.gd")
const REGISTRY = preload("res://core/entities/entity_registry.gd")
const STREAM = preload("res://core/streaming/sector_streamer.gd")
const FORMAT: String = "entropy.habitat"
const SAVE_VERSION: int = 1
const MAX_BYTES: int = 16777216

static func validate_payload(payload: Variant, available_content_ids: Array = []) -> Dictionary:
	if not payload is Dictionary:
		return {"ok": false, "reason": "invalid_payload", "errors": ["save payload must be an object"]}
	var checked: Dictionary = JSON_CONTRACT.validate(payload)
	if not checked.ok:
		return checked
	var errors: Array = []
	for key in ["schema_version", "world", "simulation", "gameplay", "elapsed_s"]:
		if not payload.has(key):
			errors.append("missing payload field " + key)
	if not errors.is_empty():
		return {"ok": false, "reason": _payload_reason(errors), "errors": errors}
	if payload.schema_version != 1:
		errors.append("unsupported payload schema")
	if not payload.simulation is Dictionary or not payload.gameplay is Dictionary:
		errors.append("simulation and gameplay snapshots must be objects")
	if not JSON_CONTRACT.is_number(payload.elapsed_s) or float(payload.elapsed_s) < 0.0:
		errors.append("invalid elapsed simulation time")
	var world_check: Dictionary = GENERATOR.validate(payload.world)
	if not world_check.ok:
		errors.append_array(world_check.errors)
	if not errors.is_empty():
		return {"ok": false, "reason": _payload_reason(errors), "errors": errors}
	for model_name in ["simulation", "gameplay"]:
		var model_state: Dictionary = payload[model_name]
		if model_state.has("schema_version") and (not JSON_CONTRACT.is_integer(model_state.schema_version) or model_state.schema_version != 1):
			errors.append("unsupported model schema: " + model_name)
		if model_state.has("time_s"):
			if not JSON_CONTRACT.is_number(model_state.time_s) or float(model_state.time_s) < 0.0:
				errors.append("invalid " + model_name + " clock")
			elif abs(float(model_state.time_s) - float(payload.elapsed_s)) > 0.000001:
				errors.append("completed simulation clocks disagree: " + model_name)
	if payload.has("integration"):
		_validate_integration(payload.integration, errors)
	var sector_ids: Array = []
	for sector in payload.world.sectors:
		sector_ids.append(sector.id)
	var identities: Dictionary = {}
	var entities: Variant = payload.get("entities", [])
	if not entities is Array:
		errors.append("entities must be an array")
	else:
		for entity in entities:
			_validate_entity(entity, sector_ids, identities, errors)
	if payload.has("player_entity"):
		_validate_entity(payload.player_entity, sector_ids, identities, errors)
	if payload.has("streaming"):
		if not payload.streaming is Dictionary:
			errors.append("streaming state must be an object")
		else:
			var staged_stream = STREAM.new()
			var stream_check: Dictionary = staged_stream.restore(payload.streaming, payload.world)
			if not stream_check.ok:
				errors.append("invalid streaming state: " + str(stream_check.get("reason", stream_check.get("errors", []))))
	if payload.has("events") and not payload.events is Array:
		errors.append("events must be an array")
	if not available_content_ids.is_empty():
		for content in payload.world.content_catalog:
			if not content.content_id in available_content_ids:
				errors.append("unavailable content identity: " + str(content.content_id))
	return {"ok": errors.is_empty(), "reason": "" if errors.is_empty() else _payload_reason(errors), "errors": errors}

static func _payload_reason(errors: Array) -> String:
	for message in errors:
		var text: String = str(message)
		if text.begins_with("unavailable content") or text.begins_with("unavailable layer:"):
			return "unavailable_content"
		if text.begins_with("unsupported "):
			return "unsupported_payload_version"
	return "invalid_payload"

static func _validate_integration(integration: Variant, errors: Array) -> void:
	if not integration is Dictionary:
		errors.append("integration state must be an object")
		return
	for field in ["pending_s", "paused", "time_scale", "command_sequence", "event_sequence"]:
		if not integration.has(field):
			errors.append("missing integration field " + field)
	if not JSON_CONTRACT.is_number(integration.get("pending_s")) or float(integration.get("pending_s", -1.0)) < 0.0:
		errors.append("invalid unprocessed time debt")
	if typeof(integration.get("paused")) != TYPE_BOOL:
		errors.append("invalid pause state")
	if not JSON_CONTRACT.is_number(integration.get("time_scale")) or not float(integration.get("time_scale", 0.0)) in [1.0, 2.0, 5.0, 20.0]:
		errors.append("invalid time scale")
	for field in ["command_sequence", "event_sequence"]:
		if not JSON_CONTRACT.is_integer(integration.get(field)) or float(integration.get(field, -1.0)) < 0.0:
			errors.append("invalid integration " + field)

static func _validate_entity(entity: Variant, sectors: Array, ids: Dictionary, errors: Array) -> void:
	var check: Dictionary = REGISTRY.validate_record(entity, sectors)
	if not check.ok:
		errors.append_array(check.errors)
		return
	if ids.has(entity.entity_id):
		errors.append("duplicate persistent entity: " + str(entity.entity_id))
	else:
		ids[entity.entity_id] = true

static func _checksum(version: int, revision: int, payload_json: String) -> String:
	return (FORMAT + "\n" + str(version) + "\n" + str(revision) + "\n" + payload_json).sha256_text()

static func encode(payload: Dictionary, revision: int) -> Dictionary:
	var validation: Dictionary = validate_payload(payload)
	if not validation.ok:
		return validation
	if revision < 1:
		return {"ok": false, "reason": "invalid_revision"}
	var body: String = JSON_CONTRACT.canonical(payload)
	var envelope: Dictionary = {
		"format": FORMAT, "schema_version": SAVE_VERSION, "revision": revision,
		"payload_json": body, "checksum_sha256": _checksum(SAVE_VERSION, revision, body)
	}
	var text: String = JSON_CONTRACT.canonical(envelope)
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return {"ok": false, "reason": "save_too_large"}
	return {"ok": true, "text": text, "revision": revision, "checksum_sha256": envelope.checksum_sha256}

static func decode(text: String, available_content_ids: Array = []) -> Dictionary:
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return {"ok": false, "reason": "save_too_large"}
	var parser := JSON.new()
	var error: Error = parser.parse(text)
	if error != OK or not parser.data is Dictionary:
		return {"ok": false, "reason": "corrupt_envelope"}
	var envelope: Dictionary = parser.data
	var json_check: Dictionary = JSON_CONTRACT.validate(envelope)
	if not json_check.ok:
		return {"ok": false, "reason": "corrupt_envelope", "errors": json_check.errors}
	if envelope.get("format") != FORMAT:
		return {"ok": false, "reason": "unknown_save_format"}
	if not JSON_CONTRACT.is_integer(envelope.get("schema_version")):
		return {"ok": false, "reason": "invalid_save_version"}
	var version: int = int(envelope.schema_version)
	if not JSON_CONTRACT.is_integer(envelope.get("revision")) or int(envelope.get("revision", 0)) < 1:
		return {"ok": false, "reason": "invalid_revision"}
	if not envelope.get("payload_json") is String or not envelope.get("checksum_sha256") is String:
		return {"ok": false, "reason": "corrupt_envelope"}
	var body: String = str(envelope.payload_json)
	var expected: String = _checksum(version, int(envelope.revision), body)
	if expected != envelope.checksum_sha256:
		return {"ok": false, "reason": "checksum_mismatch"}
	if version != SAVE_VERSION:
		return {"ok": false, "reason": "unsupported_save_version", "version": version, "revision": int(envelope.revision)}
	var body_parser := JSON.new()
	if body_parser.parse(body) != OK or not body_parser.data is Dictionary:
		return {"ok": false, "reason": "corrupt_payload"}
	var payload: Dictionary = body_parser.data
	var validated: Dictionary = validate_payload(payload, available_content_ids)
	if not validated.ok:
		validated["reason"] = validated.get("reason", "invalid_payload")
		return validated
	return {"ok": true, "payload": payload, "revision": int(envelope.revision), "checksum_sha256": expected, "migration": "none"}

static func _read(path: String, available_content_ids: Array = []) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "reason": "missing_save", "source_path": path}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "reason": "read_failed", "source_path": path, "error": FileAccess.get_open_error()}
	if file.get_length() > MAX_BYTES:
		file.close()
		return {"ok": false, "reason": "save_too_large", "source_path": path}
	var text: String = file.get_as_text()
	var read_error: Error = file.get_error()
	file.close()
	if read_error != OK and read_error != ERR_FILE_EOF:
		return {"ok": false, "reason": "read_failed", "source_path": path, "error": read_error}
	var result: Dictionary = decode(text, available_content_ids)
	result["source_path"] = path
	return result

static func load_save(path: String, available_content_ids: Array = []) -> Dictionary:
	if not _safe_slot(path):
		return {"ok": false, "reason": "unsafe_save_path"}
	var primary: Dictionary = _read(path, available_content_ids)
	if primary.ok:
		primary["recovered"] = false
		primary["pending_ignored"] = FileAccess.file_exists(path + ".pending")
		return primary
	# A valid newer-format/content-dependent save is not corruption. Rolling back
	# and then publishing over it would discard newer progress during migration.
	if primary.get("reason") in ["unsupported_save_version", "unsupported_payload_version", "unknown_save_format", "unavailable_content"]:
		return {"ok": false, "reason": "incompatible_committed_save", "primary_failure": primary, "previous_preserved": FileAccess.file_exists(path + ".previous"), "revision": 0}
	var previous: Dictionary = _read(path + ".previous", available_content_ids)
	if previous.ok:
		previous["recovered"] = true
		previous["primary_failure"] = primary.get("reason", "unknown")
		previous["pending_ignored"] = FileAccess.file_exists(path + ".pending")
		return previous
	return {"ok": false, "reason": "missing_save" if primary.reason == "missing_save" and previous.reason == "missing_save" else "no_valid_committed_save", "primary_failure": primary, "previous_failure": previous, "pending_ignored": FileAccess.file_exists(path + ".pending"), "revision": 0}

static func save(path: String, payload: Dictionary, expected_revision: int = -1, options: Dictionary = {}) -> Dictionary:
	if not _safe_slot(path):
		return {"ok": false, "reason": "unsafe_save_path"}
	var payload_check: Dictionary = validate_payload(payload)
	if not payload_check.ok:
		return payload_check
	var existing: Dictionary = load_save(path)
	if not existing.ok and existing.reason != "missing_save":
		return {"ok": false, "reason": "refuse_overwrite_incompatible_slot" if existing.reason == "incompatible_committed_save" else "refuse_overwrite_corrupt_slot", "details": existing}
	var previous_revision: int = int(existing.get("revision", 0))
	if expected_revision >= 0 and expected_revision != previous_revision:
		return {"ok": false, "reason": "stale_revision", "expected_revision": expected_revision, "actual_revision": previous_revision}
	var revision: int = previous_revision + 1
	var encoded: Dictionary = encode(payload, revision)
	if not encoded.ok:
		return encoded
	var directory: String = path.get_base_dir()
	var directory_error: Error = DirAccess.make_dir_recursive_absolute(directory)
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		return {"ok": false, "reason": "directory_failed", "error": directory_error}
	var pending: String = path + ".pending"
	var written: Dictionary = _write_verified(pending, str(encoded.text), revision)
	if not written.ok:
		return written
	if options.get("interrupt_after", "") == "stage":
		return {"ok": false, "reason": "injected_interruption", "phase": "stage", "revision": previous_revision}
	# Keep the last committed good bytes. A recovered backup is never overwritten
	# by a corrupt primary. Staging a backup cannot make the primary disappear.
	if existing.ok and not bool(existing.get("recovered", false)):
		var source := FileAccess.open(path, FileAccess.READ)
		if source == null:
			return {"ok": false, "reason": "backup_read_failed"}
		var old_text: String = source.get_as_text()
		source.close()
		var backup_pending: String = path + ".previous.pending"
		var backup_write: Dictionary = _write_verified(backup_pending, old_text, previous_revision)
		if not backup_write.ok:
			return backup_write
		var backup_error: Error = DirAccess.rename_absolute(backup_pending, path + ".previous")
		if backup_error != OK:
			return {"ok": false, "reason": "backup_publish_failed", "error": backup_error}
	if options.get("interrupt_after", "") == "backup":
		return {"ok": false, "reason": "injected_interruption", "phase": "backup", "revision": previous_revision}
	# Synchronous caller is the single writer. Fence again before publication.
	var rechecked: Dictionary = load_save(path)
	if int(rechecked.get("revision", 0)) != previous_revision:
		return {"ok": false, "reason": "revision_changed_during_save"}
	var publication_error: Error = DirAccess.rename_absolute(pending, path)
	if publication_error != OK:
		return {"ok": false, "reason": "publish_failed", "error": publication_error}
	var committed: Dictionary = _read(path)
	if not committed.ok or int(committed.get("revision", -1)) != revision:
		return {"ok": false, "reason": "published_readback_failed", "details": committed}
	return {"ok": true, "revision": revision, "checksum_sha256": encoded.checksum_sha256, "path": path, "previous_revision": previous_revision, "publication": "verified_stage_then_rename", "recovered_before_save": bool(existing.get("recovered", false))}

static func _write_verified(path: String, text: String, revision: int) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "reason": "write_failed", "path": path, "error": FileAccess.get_open_error()}
	file.store_string(text)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		return {"ok": false, "reason": "write_failed", "path": path, "error": write_error}
	var verify: Dictionary = _read(path)
	if not verify.ok or int(verify.get("revision", -1)) != revision:
		return {"ok": false, "reason": "staging_readback_failed", "details": verify}
	return {"ok": true}

static func _safe_slot(path: String) -> bool:
	# Slots live under user storage. No writes into res:// or arbitrary local paths.
	return path.begins_with("user://") and path.length() > 7 and not ".." in path and not "\\" in path and not path.ends_with("/")

static func migration_status(version: int) -> Dictionary:
	# There is no older released habitat save format. Never guess at a migration.
	return {"supported": version == SAVE_VERSION, "from_version": version, "to_version": SAVE_VERSION, "policy": "identity" if version == SAVE_VERSION else "explicit_migration_required"}
