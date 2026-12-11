extends RefCounted
## Read-only machinery presentation boundary. This object owns no physical or habitat state.
## Accepted completed snapshots, never input requests or receipts, change display values.

const MAX_COUNTER: int = 9007199254740991
const MAX_PENDING: int = 16
const SOURCE_KINDS := ["external_authority", "laboratory_fixture"]
const NUMERIC_FIELDS := {
	"position_fraction": [0.0, 1.0], "angle_rad": [-1000000.0, 1000000.0],
	"power_fraction": [0.0, 1.0], "damage_fraction": [0.0, 1.0],
	"pressure_delta_pa": [0.0, 1000000000.0], "frost_fraction": [0.0, 1.0],
	"illumination_fraction": [0.0, 1.0], "atmosphere_fraction": [0.0, 1.0]
}
const ENUM_FIELDS := {
	"pressure_boundary": ["unknown", "sealed", "open", "breached"],
	"insert_state": ["clear", "smoked", "opaque", "absent"],
	"condition": ["unknown", "idle", "operating", "damaged", "repairing", "removed"]
}
const BOOL_FIELDS := ["installed", "operating", "sensor_accessible", "passable"]

static var _next_lifetime_serial: int = 0
var _lifetime_serial: int = 0
var _bindings: Dictionary = {}
var _snapshots: Dictionary = {}
var _pending: Dictionary = {}
var _request_serial: int = 0
var _accepted: int = 0
var _rejected: int = 0
var _receipts: int = 0
var _binding_serial: int = 0

func _init() -> void:
	# A valid package swap creates a new gate. Retired requests must not collide
	# with its first request even when entity/generation happen to be identical.
	_next_lifetime_serial += 1
	_lifetime_serial = _next_lifetime_serial

func bind_source(machine_id: String, entity_id: String, sector_id: String, source_kind: String, commands: Array, minimum_generation: int = 0) -> Dictionary:
	if not valid_id(machine_id) or not valid_id(entity_id) or not valid_id(sector_id):
		return _reject("Binding requires bounded nonempty machine, entity and sector IDs.")
	if source_kind not in SOURCE_KINDS or minimum_generation < 0 or minimum_generation > MAX_COUNTER or _lifetime_serial > MAX_COUNTER or _binding_serial >= MAX_COUNTER:
		return _reject("Binding requires an explicit source kind and valid generation floor.")
	if commands.size() > 32:
		return _reject("At most 32 command names may be bound per mechanism.")
	var names: Array[String] = []
	for command: Variant in commands:
		if not command is String or not valid_id(command) or command in names:
			return _reject("Commands must have unique bounded names.")
		names.append(command)
	_binding_serial += 1
	_bindings[machine_id] = {"entity_id": entity_id, "sector_id": sector_id,
		"source_kind": source_kind, "minimum_generation": minimum_generation,
		"commands": names, "binding_serial": _binding_serial}
	_snapshots.erase(machine_id)
	_pending.erase(machine_id)
	return {"ok": true, "machine_id": machine_id, "binding_serial": _binding_serial}

func apply_snapshot(machine_id: String, envelope: Dictionary) -> Dictionary:
	if not _bindings.has(machine_id):
		return _reject("Mechanism has no explicit source binding.")
	var binding: Dictionary = _bindings[machine_id]
	var error: String = validate_snapshot(envelope)
	if not error.is_empty():
		return _reject(error)
	if envelope.entity_id != binding.entity_id or envelope.sector_id != binding.sector_id:
		return _reject("Snapshot entity/sector does not match the explicit binding.")
	if int(envelope.generation) < int(binding.minimum_generation):
		return _reject("Snapshot is below the bound generation floor.")
	var generation: int = int(envelope.generation)
	var discontinuity: bool = true
	if _snapshots.has(machine_id):
		var current: Dictionary = _snapshots[machine_id]
		if generation < int(current.generation):
			return _reject("Stale machinery generation.")
		discontinuity = generation != int(current.generation)
		if not discontinuity and (int(envelope.tick) < int(current.tick) or int(envelope.sequence) <= int(current.sequence)):
			return _reject("Stale completed tick or duplicate/reordered sequence.")
	# Project only the bounded presentation values; discard solver, inventory and arbitrary data.
	var stored: Dictionary = {"schema_version": 1, "entity_id": str(envelope.entity_id),
		"sector_id": str(envelope.sector_id), "generation": generation,
		"tick": int(envelope.tick), "sequence": int(envelope.sequence),
		"state": envelope.state.duplicate(true), "source_kind": binding.source_kind,
		"presentation_only": true}
	_snapshots[machine_id] = stored
	if discontinuity:
		_pending.erase(machine_id)
	_accepted += 1
	return {"ok": true, "machine_id": machine_id, "discontinuity": discontinuity,
		"generation": generation, "tick": stored.tick, "sequence": stored.sequence}

func request_command(machine_id: String, command: String, value: Variant = null) -> Dictionary:
	if not _bindings.has(machine_id) or not _snapshots.has(machine_id):
		return _reject("A current bound snapshot is required before requesting a command.")
	var binding: Dictionary = _bindings[machine_id]
	if command not in binding.commands:
		return _reject("Command is not declared by this mechanism.")
	var value_error: String = validate_command_value(command, value)
	if not value_error.is_empty():
		return _reject(value_error)
	var waiting: Dictionary = _pending.get(machine_id, {})
	if waiting.size() >= MAX_PENDING or _request_serial >= MAX_COUNTER:
		return _reject("Command request queue is full or its serial is exhausted.")
	_request_serial += 1
	var snapshot: Dictionary = _snapshots[machine_id]
	var request: Dictionary = {"schema_version": 1, "command_id": "%s/%d/%d/%d" % [machine_id, _lifetime_serial, binding.binding_serial, _request_serial],
		"machine_id": machine_id, "entity_id": binding.entity_id, "sector_id": binding.sector_id,
		"expected_generation": snapshot.generation, "expected_sequence": snapshot.sequence,
		"command": command, "value": value, "source_kind": binding.source_kind}
	waiting[request.command_id] = request.duplicate(true)
	_pending[machine_id] = waiting
	return {"ok": true, "request": request, "display_state_changed": false}

func apply_receipt(machine_id: String, receipt: Dictionary) -> Dictionary:
	if not _bindings.has(machine_id):
		return _reject("Receipt has no bound mechanism.")
	var waiting: Dictionary = _pending.get(machine_id, {})
	var command_id: Variant = receipt.get("command_id", null)
	if not command_id is String or not waiting.has(command_id):
		return _reject("Receipt is unknown, duplicate, cancelled or from an earlier binding.")
	var request: Dictionary = waiting[command_id]
	if not receipt.get("accepted", null) is bool or not counter(receipt.get("schema_version", null)) or receipt.get("schema_version", null) != 1:
		return _reject("Receipt requires schema_version 1 and an explicit accepted boolean.")
	for key in ["entity_id", "sector_id"]:
		if receipt.get(key, null) != request[key]:
			return _reject("Receipt identity does not match the pending request.")
	if not counter(receipt.get("generation", null)) or int(receipt.generation) != int(request.expected_generation):
		return _reject("Receipt generation does not match the pending request.")
	if not receipt.get("reason", null) is String or str(receipt.reason).length() > 512:
		return _reject("Receipt requires a bounded textual reason.")
	waiting.erase(command_id)
	_pending[machine_id] = waiting
	_receipts += 1
	return {"ok": true, "accepted": receipt.accepted, "reason": receipt.reason,
		"command_id": command_id, "display_state_changed": false}

func get_snapshot(machine_id: String) -> Dictionary:
	return _snapshots.get(machine_id, {}).duplicate(true)

func get_binding(machine_id: String) -> Dictionary:
	return _bindings.get(machine_id, {}).duplicate(true)

func get_statistics() -> Dictionary:
	var pending_count: int = 0
	for entry: Dictionary in _pending.values():
		pending_count += entry.size()
	return {"mechanisms": _bindings.size(), "completed_snapshots": _snapshots.size(),
		"accepted_snapshots": _accepted, "rejections": _rejected, "receipts": _receipts,
		"pending_commands": pending_count, "simulation_authority": false,
		"prediction": false, "persistent_state_owner": "external source or explicit laboratory fixture"}

static func validate_snapshot(envelope: Dictionary) -> String:
	if not counter(envelope.get("schema_version", null)) or envelope.get("schema_version", null) != 1:
		return "Machinery snapshot requires schema_version 1."
	for key in ["entity_id", "sector_id"]:
		if not envelope.get(key, null) is String or not valid_id(envelope[key]):
			return "Machinery snapshot requires bounded nonempty " + key + "."
	for key in ["generation", "tick", "sequence"]:
		if not counter(envelope.get(key, null)):
			return "Machinery snapshot requires a nonnegative exact " + key + "."
	var state: Variant = envelope.get("state", null)
	if not state is Dictionary or state.is_empty() or state.size() > 20:
		return "Machinery snapshot state must contain 1..20 documented display fields."
	for key: Variant in state:
		if not key is String:
			return "Machinery state keys must be strings."
		var value: Variant = state[key]
		if NUMERIC_FIELDS.has(key):
			var bounds: Array = NUMERIC_FIELDS[key]
			if not number(value) or float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
				return "Invalid or nonfinite machinery display value: " + key + "."
		elif ENUM_FIELDS.has(key):
			if not value is String or value not in ENUM_FIELDS[key]:
				return "Invalid machinery enum: " + key + "."
		elif key in BOOL_FIELDS:
			if not value is bool:
				return "Machinery boolean required: " + key + "."
		elif key == "pose":
			if not value is String or not valid_id(value):
				return "Machinery pose requires a bounded named endpoint."
		else:
			return "Unknown machinery display field: " + key + ". Units must be explicit."
	return ""

static func validate_command_value(command: String, value: Variant) -> String:
	if command in ["set_position", "set_frost", "set_power"]:
		if not number(value) or float(value) < 0.0 or float(value) > 1.0:
			return "Command requires a finite fraction in [0, 1]."
	elif command == "set_angle":
		if not number(value) or absf(float(value)) > TAU * 16.0:
			return "Command angle requires finite radians within +/-16 turns."
	elif command == "set_pressure_boundary":
		if not value is String or value not in ENUM_FIELDS.pressure_boundary:
			return "Command requires an explicit pressure boundary state."
	elif value != null:
		return "This command does not accept a payload."
	return ""

static func number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

static func counter(value: Variant) -> bool:
	return number(value) and float(value) >= 0.0 and float(value) <= float(MAX_COUNTER) and floor(float(value)) == float(value)

static func valid_id(value: String) -> bool:
	return not value.strip_edges().is_empty() and value.length() <= 128 and not value.contains("\n") and not value.contains("\r")

func _reject(reason: String) -> Dictionary:
	_rejected += 1
	return {"ok": false, "reason": reason, "display_state_changed": false}
